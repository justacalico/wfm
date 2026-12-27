import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart' as fp;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show Clipboard, ClipboardData, MethodChannel, MissingPluginException;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:window_manager/window_manager.dart';

import 'api.dart';
import 'craft/embedded.dart';
import 'craft/log.dart';
import 'prefs.dart';
import 'craft/client_render.dart';
import 'craft/runner.dart';
import 'craft/sync.dart';
import 'hash.dart';
import 'main.dart';
import 'theme.dart';
import 'native_media_player.dart';
import 'youtube_embed.dart';
import 'youtube_embed_native.dart';
import 'updater.dart';
import 'util.dart';

class PickedFile {
  final String name;
  final Uint8List bytes;
  final String? path;
  final int size;
  PickedFile(this.name, this.bytes, {this.path, int? size})
      : size = size ?? bytes.length;
}

bool get isNativeApp => isNativeAppForTesting ?? (isDesktop || isMobile);
bool get isDesktop =>
    isDesktopForTesting ??
    (!isMobile &&
        (isNativeAppForTesting ??
            Platform.isLinux || Platform.isMacOS || Platform.isWindows));
bool get isMobile => isMobileForTesting ?? Platform.isAndroid || Platform.isIOS;
bool? isNativeAppForTesting;
bool? isDesktopForTesting;
bool? isMobileForTesting;
bool? isIosForTesting;
bool get isIos => isIosForTesting ?? Platform.isIOS;
bool? isIpadForTesting;
bool? _isIpadNative;

bool isIpad(BuildContext context) {
  final test = isIpadForTesting;
  if (test != null) return test;
  final native = _isIpadNative;
  if (native != null) return native;
  return MediaQuery.sizeOf(context).shortestSide >= 600;
}

Future<void> detectIosDeviceType() async {
  if (!isIos) return;
  try {
    final pad = await const MethodChannel(
      'wfm/device',
    ).invokeMethod<bool>('isPad');
    if (pad != null) _isIpadNative = pad;
  } catch (_) {}
}

void resetIosDeviceTypeForTesting() {
  _isIpadNative = null;
}

Future<void> Function()? initNativeWindowForTesting;
Future<bool> Function()? windowIsMaximizedForTesting;
Future<void> Function()? windowMinimizeForTesting;
Future<bool> Function()? windowToggleMaximizeForTesting;
Future<void> Function()? windowCloseForTesting;
Future<bool> Function()? windowIsFullScreenForTesting;

Future<void> initNativeWindow() =>
    initNativeWindowForTesting?.call() ?? _initNativeWindow();
Future<bool> windowIsMaximized() =>
    windowIsMaximizedForTesting?.call() ?? windowManager.isMaximized();
Future<void> windowMinimize() =>
    windowMinimizeForTesting?.call() ?? windowManager.minimize();
Future<bool> windowToggleMaximize() =>
    windowToggleMaximizeForTesting?.call() ?? _toggleMaximize();
Future<void> windowClose() =>
    windowCloseForTesting?.call() ?? windowManager.close();
Future<bool> windowIsFullScreen() =>
    windowIsFullScreenForTesting?.call() ?? windowManager.isFullScreen();

// coverage:ignore-start
Future<void> _showWindow() async {
  await windowManager.show();
  await windowManager.focus();
}

Future<void> _initNativeWindow() async {
  try {
    WidgetsFlutterBinding.ensureInitialized();
    await windowManager.ensureInitialized();
    await windowManager.waitUntilReadyToShow(
        const WindowOptions(title: 'WFM', titleBarStyle: TitleBarStyle.hidden),
        _showWindow);
  } on MissingPluginException {
    return;
  }
}

Future<bool> _toggleMaximize() async => await windowManager.isMaximized()
    ? windowManager.unmaximize().then((_) => false)
    : windowManager.maximize().then((_) => true);
// coverage:ignore-end

Widget nativeTitleBar() => const NativeTitleBar();

class NativeTitleBar extends StatefulWidget {
  const NativeTitleBar({super.key});
  @override
  State<NativeTitleBar> createState() => _NativeTitleBarState();
}

class _NativeTitleBarState extends State<NativeTitleBar> with WindowListener {
  bool _max = false, _full = false, _lightsHover = false;

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    windowIsMaximized()
        .then((v) => mounted ? setState(() => _max = v) : null)
        .catchError((_) {});
    windowIsFullScreen()
        .then((v) => mounted ? setState(() => _full = v) : null)
        .catchError((_) {});
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    super.dispose();
  }

  @override
  void onWindowEnterFullScreen() => setState(() => _full = true);

  @override
  void onWindowLeaveFullScreen() => setState(() => _full = false);

  @override
  Widget build(BuildContext context) {
    if (_full) return const SizedBox.shrink();
    final c = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    return Material(
      color: c.surfaceContainerHighest,
      shape: Border(
        bottom: surfaceBorderSide(context),
      ),
      child: SizedBox(
        height: 40,
        child: Row(children: [
          const SizedBox(width: 8),
          MouseRegion(
            onEnter: (_) => setState(() => _lightsHover = true),
            onExit: (_) => setState(() => _lightsHover = false),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              _light(
                  const Color(0xFFFF5F57),
                  Icons.close,
                  l10n.close,
                  const Key('titlebar-close'),
                  () => windowClose().catchError((_) {})),
              _light(
                  const Color(0xFFFEBC2E),
                  Icons.remove,
                  l10n.windowMinimize,
                  const Key('titlebar-min'),
                  () => windowMinimize().catchError((_) {})),
              _light(
                  const Color(0xFF28C840),
                  _max ? Icons.filter_none : Icons.add,
                  l10n.windowZoom,
                  const Key('titlebar-zoom'),
                  () => windowToggleMaximize()
                      .then((v) => mounted ? setState(() => _max = v) : null)
                      .catchError((_) {})),
            ]),
          ),
          Expanded(
              child: DragToMoveArea(
                  child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Row(children: [
                        Image.asset('assets/icon.png', width: 18, height: 18),
                        const SizedBox(width: 8),
                        Text(l10n.appTitle,
                            style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: c.onSurface.withValues(alpha: 0.7))),
                      ])))),
        ]),
      ),
    );
  }

  Widget _light(Color color, IconData icon, String label, Key key,
          VoidCallback onTap) =>
      Semantics(
          button: true,
          label: label,
          child: GestureDetector(
              key: key,
              onTap: onTap,
              behavior: HitTestBehavior.opaque,
              child: SizedBox(
                  width: 20,
                  height: 40,
                  child: Center(
                      child: Container(
                          width: 12,
                          height: 12,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                              color: color, shape: BoxShape.circle),
                          child: _lightsHover
                              ? Icon(icon,
                                  size: 8,
                                  color: Colors.black.withValues(alpha: 0.7))
                              : null)))));
}

void Function(String url)? openExternalForTesting;
void Function(String url)? openEditorForTesting;
Future<List<PickedFile>> Function()? pickFilesForTesting;
bool? picksFromPhotoLibraryForTesting;
bool? lastPickPhotosForTesting;
bool get picksFromPhotoLibrary =>
    picksFromPhotoLibraryForTesting ?? Platform.isIOS;

bool nativeFilmcraftEnabled(BuildContext context) {
  if (!isIos) return false;
  final key = isIpad(context) ? 'nativeFilmcraftIpadOS' : 'nativeFilmcraftIOS';
  return Prefs.i.getBool(key) ?? false;
}

Future<void> openExternal(String url) async {
  final f = openExternalForTesting;
  if (f != null) {
    f(url);
    return;
  }
  var u = url;
  final api = Api.i;
  if (u.startsWith('${api.baseUrl}/api/')) {
    u = await api.handoffUrl(u.substring(api.baseUrl.length));
  }
  unawaited(launchUrl(Uri.parse(u), mode: LaunchMode.externalApplication)
      .onError((_, __) => false));
}

CraftRunner? craftRunnerForTesting;
CraftRunner? _runner;
CraftRunner runnerFor(Api api) {
  final test = craftRunnerForTesting;
  if (test != null) return test;
  return _runner ??= CraftRunner(api);
}

/// Where bundled helper binaries live: the packaged app's `craft/` folder
/// first, then the repo's `desktop/craft/` staging dir for dev runs.
String? craftDirForTesting;
Future<Directory?> craftDir() async {
  final test = craftDirForTesting;
  if (test != null) return test.isEmpty ? null : Directory(test);
  final env = Platform.environment['WFM_CRAFT_DIR'];
  // coverage:ignore-start
  if (env != null && env.isNotEmpty) return Directory(env);
  // coverage:ignore-end
  final beside =
      Directory(p.join(p.dirname(Platform.resolvedExecutable), 'craft'));
  if (await beside.exists()) return beside;
  final dev = Directory(p.join(Directory.current.path, 'desktop', 'craft'));
  return await dev.exists() ? dev : null;
}

Future<String> craftBinary(String name) async {
  final exe = Platform.isWindows ? '$name.exe' : name;
  final dir = await craftDir();
  return dir == null ? '' : p.join(dir.path, exe);
}

String? appSupportForTesting;
Future<Directory> appSupport() async {
  final test = appSupportForTesting;
  if (test != null) return Directory(test);
  // coverage:ignore-start
  return getApplicationSupportDirectory();
  // coverage:ignore-end
}

/// A stable per-server folder name without any crypto dependency.
String serverKey(String baseUrl) =>
    baseUrl.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');

Future<Directory> checkoutDirFor(Api api, String pid) async => Directory(p.join(
    (await appSupport()).path, 'checkouts', serverKey(api.baseUrl), pid));

Future<Directory> craftDataDirFor(Api api, String pid) async => Directory(p
    .join((await appSupport()).path, 'craftdata', serverKey(api.baseUrl), pid));

class LocalUsage {
  LocalUsage(this.projectId, this.bytes);
  final String projectId;
  final int bytes;
}

Future<void> Function(Api api, String projectId)? deleteLocalProjectForTesting;
Future<void> Function(Api api)? clearLocalUsageForTesting;

Future<List<LocalUsage>> localUsage(Api api) async {
  final root = (await appSupport()).path;
  final key = serverKey(api.baseUrl);
  final totals = <String, int>{};
  for (final kind in ['checkouts', 'craftdata']) {
    final dir = Directory(p.join(root, kind, key));
    if (!dir.existsSync()) continue;
    for (final ent in dir.listSync(followLinks: false)) {
      if (ent is! Directory) continue;
      var n = 0;
      for (final f in Directory(ent.path)
          .listSync(recursive: true, followLinks: false)) {
        if (f is! File) continue;
        n += f.lengthSync();
      }
      final id = p.basename(ent.path);
      totals[id] = (totals[id] ?? 0) + n;
    }
  }
  final rows = [for (final e in totals.entries) LocalUsage(e.key, e.value)];
  rows.sort((a, b) {
    final bySize = b.bytes.compareTo(a.bytes);
    return bySize != 0 ? bySize : a.projectId.compareTo(b.projectId);
  });
  return rows;
}

Future<void> deleteLocalProject(Api api, String projectId) async {
  final hook = deleteLocalProjectForTesting;
  if (hook != null) {
    await hook(api, projectId);
    return;
  }
  final root = (await appSupport()).path;
  final key = serverKey(api.baseUrl);
  for (final kind in ['checkouts', 'craftdata']) {
    final dir = Directory(p.join(root, kind, key, projectId));
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  }
}

File _localUseFile(Directory root) => File(p.join(root.path, 'local-use.json'));

Future<Map<String, int>> _readLocalUse(Directory root) async {
  try {
    final body = await _localUseFile(root).readAsString();
    final decoded = jsonDecode(body);
    if (decoded is! Map) return {};
    return {
      for (final e in decoded.entries)
        if (e.value is num) '${e.key}': (e.value as num).toInt(),
    };
  } catch (_) {
    return {};
  }
}

Future<void> _writeLocalUse(Directory root, Map<String, int> use) async {
  final f = _localUseFile(root);
  await f.parent.create(recursive: true);
  await f.writeAsString(jsonEncode(use));
}

Future<void> markLocalProjectUsed(Api api, String projectId) async {
  if (!isDesktop) return;
  try {
    final root = await appSupport();
    final use = await _readLocalUse(root);
    use['${serverKey(api.baseUrl)}/$projectId'] =
        DateTime.now().millisecondsSinceEpoch;
    await _writeLocalUse(root, use);
  } catch (_) {}
}

Future<int> autoClearLocalStorage(Api api) async {
  if (!isDesktop || (Prefs.i.getBool('localAutoClear') ?? false) != true) {
    return 0;
  }
  final days = Prefs.i.getInt('localAutoClearDays') ?? 30;
  final cutoff = DateTime.now().millisecondsSinceEpoch - days * 86400000;
  final root = await appSupport();
  final key = serverKey(api.baseUrl);
  final use = await _readLocalUse(root);
  final active = runnerFor(api).runs.keys.toSet();
  var changed = false;
  var cleared = 0;
  for (final row in await localUsage(api)) {
    final useKey = '$key/${row.projectId}';
    final last = use[useKey];
    if (last == null) {
      use[useKey] = DateTime.now().millisecondsSinceEpoch;
      changed = true;
      continue;
    }
    if (last > cutoff || active.any((k) => k.endsWith(':${row.projectId}'))) {
      continue;
    }
    final checkout = await checkoutDirFor(api, row.projectId);
    try {
      if (checkout.existsSync()) {
        final copy = Checkout(checkout);
        await copy.load();
        if ((await copy.scan()).isNotEmpty) continue;
      }
      await deleteLocalProject(api, row.projectId);
      use.remove(useKey);
      changed = true;
      cleared++;
    } catch (_) {}
  }
  if (changed) await _writeLocalUse(root, use);
  return cleared;
}

Future<void> clearLocalUsage(Api api) async {
  final hook = clearLocalUsageForTesting;
  if (hook != null) {
    await hook(api);
    return;
  }
  final root = (await appSupport()).path;
  final key = serverKey(api.baseUrl);
  for (final kind in ['checkouts', 'craftdata']) {
    final dir = Directory(p.join(root, kind, key));
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  }
}

class PreloadBusyException implements Exception {}

final _preloads = <String, Future<void>>{};

String _preloadKey(Api api, String projectId) =>
    '${serverKey(api.baseUrl)}:$projectId';

Future<void>? preloadInProgress(Api api, String projectId) =>
    _preloads[_preloadKey(api, projectId)];

void resetPreloadsForTesting() => _preloads.clear();

void installPreloadForTesting(Api api, String projectId, Future<void> preload) {
  _preloads[_preloadKey(api, projectId)] = preload;
}

Future<void> preloadProject(Api api, String projectId,
    {void Function(int done, int total)? onProgress}) {
  if (runnerFor(api).hasProject(projectId) ||
      preloadInProgress(api, projectId) != null) {
    throw PreloadBusyException();
  }
  final key = _preloadKey(api, projectId);
  final work = () async {
    unawaited(markLocalProjectUsed(api, projectId));
    final dir = await checkoutDirFor(api, projectId);
    await dir.create(recursive: true);
    final checkout = Checkout(dir);
    final engine = SyncEngine(api, projectId, 'preload', checkout);
    engine.onProgress = (_, done, total) => onProgress?.call(done, total);
    await engine.preload();
  }()
      .whenComplete(() {
    _preloads.remove(key);
  });
  _preloads[key] = work;
  return work;
}

class SpawnedUpdater {
  final Object process;
  const SpawnedUpdater(this.process);
}

Future<SpawnedUpdater> Function(String exe, List<String> args)?
    spawnDesktopUpdaterForTesting;
Future<DesktopUpdateSession?> Function(String version)?
    startDesktopUpdaterForTesting;
Future<String?> Function(String version)? desktopUpdateFailureForTesting;
Future<void> Function()? quitForDesktopUpdateForTesting;
Duration desktopUpdatePollIntervalForTesting = Duration.zero;
String? desktopUpdateApiForTesting;

Future<SpawnedUpdater> _spawnDesktopUpdater(
  String exe,
  List<String> args,
) async {
  final process = await Process.start(
    exe,
    args,
    workingDirectory: p.dirname(exe),
  );
  return SpawnedUpdater(process);
}

File _desktopUpdateStatusFile(Directory support) =>
    File(p.join(support.path, 'updater', 'status.json'));

DesktopUpdateStatus? _parseDesktopUpdateStatus(String body) {
  try {
    final j = jsonDecode(body);
    return j is Map<String, dynamic> ? DesktopUpdateStatus.fromJson(j) : null;
  } catch (_) {
    return null;
  }
}

Future<String?> desktopUpdateFailure(String version) async {
  final hook = desktopUpdateFailureForTesting;
  if (hook != null) return hook(version);
  try {
    final file = _desktopUpdateStatusFile(await appSupport());
    if (!await file.exists()) return null;
    final status = _parseDesktopUpdateStatus(await file.readAsString());
    if (status?.state == DesktopUpdateState.error &&
        status?.version == version) {
      return status!.message.isEmpty ? 'unknown' : status.message;
    }
  } catch (_) {}
  return null;
}

Stream<DesktopUpdateStatus> _desktopUpdateStatuses(File file) async* {
  var last = '';
  while (true) {
    await Future.delayed(
      desktopUpdatePollIntervalForTesting == Duration.zero
          ? const Duration(milliseconds: 100)
          : desktopUpdatePollIntervalForTesting,
    );
    String body;
    try {
      body = await file.readAsString();
    } catch (_) {
      continue;
    }
    if (body == last) continue;
    last = body;
    final status = _parseDesktopUpdateStatus(body);
    if (status == null) continue;
    yield status;
    if (status.state == DesktopUpdateState.error ||
        status.state == DesktopUpdateState.done) {
      return;
    }
  }
}

Future<DesktopUpdateSession?> startDesktopUpdater(String version) async {
  final hook = startDesktopUpdaterForTesting;
  if (hook != null) return hook(version);
  if (!isDesktop || isMobile) return null;
  final helper = await craftBinary('wfm-updater');
  if (helper.isEmpty || !await File(helper).exists()) return null;
  final support = await appSupport();
  final work = Directory(p.join(support.path, 'updater'));
  await work.create(recursive: true);
  final copied = p.join(
    work.path,
    Platform.isWindows ? 'wfm-updater.exe' : 'wfm-updater',
  );
  await File(helper).copy(copied);
  if (!Platform.isWindows) {
    await Process.run('chmod', ['+x', copied]);
  }
  final status = _desktopUpdateStatusFile(support);
  if (await status.exists()) await status.delete();
  final apiOverride = desktopUpdateApiForTesting ??
      Platform.environment['WFM_UPDATER_API'] ??
      '';
  final args = [
    '--version',
    version,
    '--exe',
    Platform.resolvedExecutable,
    '--status-file',
    status.path,
    if (apiOverride.isNotEmpty) ...['--api-url', apiOverride],
  ];
  final spawn = spawnDesktopUpdaterForTesting ?? _spawnDesktopUpdater;
  final spawned = await spawn(copied, args);
  return DesktopUpdateSession(_desktopUpdateStatuses(status), spawned.process);
}

Future<void> quitForDesktopUpdate() {
  final hook = quitForDesktopUpdateForTesting;
  if (hook != null) return hook();
  // coverage:ignore-start
  exit(0);
  // coverage:ignore-end
}

Future<void> Function(Api api, String pid, RenderJob job)?
    launchClientRenderForTesting;

Future<void> launchClientRender(Api api, String pid, RenderJob job) async {
  final hook = launchClientRenderForTesting;
  if (hook != null) return hook(api, pid, job);
  unawaited(markLocalProjectUsed(api, pid));
  final exe = await craftBinary('wfm-filmcraft');
  final dir = await checkoutDirFor(api, pid);
  await runClientRender(api, pid, job, runnerFor(api), dir, exe,
      dataDir: (await craftDataDirFor(api, pid)).path);
}

Future<bool> editorsInBrowser() async {
  final t = editorsInBrowserForTesting;
  if (t != null) return t;
  final cached = Prefs.i.getBool('editorsExternal');
  if (cached != null) return cached;
  return (await SharedPreferences.getInstance()).getBool('editorsExternal') ??
      false;
}

bool? editorsInBrowserForTesting;

Future<void> spawnHelper(
        String exe, List<String> args, Map<String, String> env) =>
    Process.start(exe, args, environment: env, mode: ProcessStartMode.detached)
        .then((_) {});

Future<void> Function(String exe, List<String> args, Map<String, String> env)?
    spawnHelperForTesting;

/// FilmCraft runs as a real binary against a synced local checkout; the
/// other crafts open in the embedded webview helper (or the browser when
/// that is enabled or the helper is missing).
Future<void> openEditor(BuildContext context, Api api, String url,
    {String? projectName}) async {
  final t = openEditorForTesting;
  if (t != null) {
    t(url);
    return;
  }
  final uri = Uri.parse(url);
  final seg = uri.pathSegments.isEmpty ? '' : uri.pathSegments.first;
  final pid = uri.queryParameters['project'] ?? '';
  if (isMobile &&
      (!isIos ||
          seg != 'filmcraft' ||
          pid.isEmpty ||
          uri.queryParameters.containsKey('render') ||
          !nativeFilmcraftEnabled(context))) {
    return;
  }
  unawaited(appSupport().then(CraftLog.initGlobal));
  final log = CraftLog('$seg:$pid');
  log.add('openEditor url=$url');
  if (seg == 'filmcraft' &&
      pid.isNotEmpty &&
      !uri.queryParameters.containsKey('render')) {
    return _openFilmcraft(context, api, pid, projectName, log);
  }
  var to = url;
  if (to.startsWith(api.baseUrl)) to = to.substring(api.baseUrl.length);
  return _openHosted(api, to, projectName, log);
}

/// The hosted craft page, in the embedded webview helper or the system
/// browser per the user's setting.
Future<void> _openHosted(
    Api api, String to, String? projectName, CraftLog log) async {
  if (await editorsInBrowser()) {
    log.add('editorsInBrowser set, opening $to in the browser');
    unawaited(launchUrl(Uri.parse(await api.handoffUrl(to)),
            mode: LaunchMode.externalApplication)
        .onError((_, __) => false));
    return;
  }
  final exe = await craftBinary('wfm-webview');
  log.add('webview helper: ${exe.isEmpty ? 'none' : exe}');
  if (exe.isNotEmpty && await File(exe).exists()) {
    final spawn = spawnHelperForTesting ?? spawnHelper;
    log.add('spawning helper for $to');
    await spawn(exe, [
      await api.handoffUrl(to),
      if (projectName != null) ...['--title', projectName],
    ], {});
    return;
  }
  log.add('helper missing, opening $to in the browser');
  unawaited(launchUrl(Uri.parse(await api.handoffUrl(to)),
          mode: LaunchMode.externalApplication)
      .onError((_, __) => false));
}

Future<void> _openFilmcraft(BuildContext context, Api api, String pid,
    String? projectName, CraftLog log) async {
  unawaited(markLocalProjectUsed(api, pid));
  final l10n = context.l10n;
  final embedded = isIos && nativeFilmcraftEnabled(context);
  final exe =
      embedded ? 'embedded-filmcraft' : await craftBinary('wfm-filmcraft');
  log.add('editor binary: ${exe.isEmpty ? 'none' : exe}');
  if (!embedded && (exe.isEmpty || !await File(exe).exists())) {
    // No bundled editor: fall back to the hosted one.
    log.add('no bundled editor, hosted fallback');
    var to = api.projectUrl(pid);
    if (to.startsWith(api.baseUrl)) to = to.substring(api.baseUrl.length);
    return _openHosted(api, to, null, log);
  }
  if (!context.mounted) return log.add('context unmounted, aborting');
  final status = ValueNotifier<String>(l10n.editPreparing);
  final failed = ValueNotifier<String?>(null);
  var popped = false;
  void pop() {
    if (!popped && context.mounted) {
      popped = true;
      Navigator.of(context, rootNavigator: true).pop();
    }
  }

  unawaited(showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => ValueListenableBuilder<String?>(
          valueListenable: failed,
          builder: (ctx, f, _) => AlertDialog(
                content: SizedBox(
                  width: 520,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Row(children: [
                      f == null
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : Icon(Icons.error_outline,
                              size: 22, color: Theme.of(ctx).colorScheme.error),
                      const SizedBox(width: 14),
                      Expanded(
                          child: ValueListenableBuilder<String>(
                              valueListenable: status,
                              builder: (_, v, __) => Text(v))),
                    ]),
                    const SizedBox(height: 12),
                    ValueListenableBuilder<int>(
                        valueListenable: log.changed,
                        builder: (ctx, _, __) =>
                            Column(mainAxisSize: MainAxisSize.min, children: [
                              Container(
                                height: 150,
                                width: double.infinity,
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                    color: Theme.of(ctx)
                                        .colorScheme
                                        .surfaceContainerHighest
                                        .withValues(alpha: 0.5),
                                    border: Border.fromBorderSide(
                                        surfaceBorderSide(ctx)),
                                    borderRadius: BorderRadius.circular(8)),
                                child: ListView(reverse: true, children: [
                                  for (final l in log.lines.reversed)
                                    Text(l,
                                        style: const TextStyle(
                                            fontSize: 11,
                                            fontFamily: 'monospace')),
                                ]),
                              ),
                              if (log.path != null) ...[
                                const SizedBox(height: 6),
                                Align(
                                    alignment: Alignment.centerLeft,
                                    child: Text(log.path!,
                                        style: TextStyle(
                                            fontSize: 11,
                                            color: Theme.of(ctx)
                                                .colorScheme
                                                .onSurface
                                                .withValues(alpha: 0.5)))),
                              ],
                            ])),
                  ]),
                ),
                actions: f == null
                    ? null
                    : [
                        TextButton(
                            onPressed: () => unawaited(Clipboard.setData(
                                ClipboardData(text: log.lines.join('\n')))),
                            child: Text(l10n.copy)),
                        FilledButton(onPressed: pop, child: Text(l10n.close)),
                      ],
              ))));

  final navCtx = Navigator.of(context, rootNavigator: true).context;
  final dir = await checkoutDirFor(api, pid);
  final dataDir = (await craftDataDirFor(api, pid)).path;
  log.add('checkout: ${dir.path}');
  final preloading = preloadInProgress(api, pid);
  if (preloading != null) {
    log.add('waiting for preload');
    try {
      await preloading;
      log.add('preload done');
    } catch (e) {
      log.add('preload failed: $e');
    }
  }
  try {
    await runnerFor(api).open('filmcraft', pid, dir, exe,
        dataDir: dataDir,
        projectName: projectName,
        pullMedia: false,
        log: log,
        spawn: embedded ? embeddedFilmcraftSpawn : null,
        exeRequired: !embedded,
        takeOver: (detail) async =>
            context.mounted &&
            await confirm(
                context, l10n.editLockTitle, l10n.editLockHeld(detail)),
        lockLost: (run) =>
            snack(context.mounted ? context : navCtx, l10n.editLockLost),
        status: (phase, done, total) => status.value = switch (phase) {
              'pull' => l10n.editPulling(done, total),
              'index' || 'spawn' => l10n.editLaunching,
              _ => l10n.editPreparing,
            });
  } on CraftOpenException catch (e) {
    log.add('failed: ${e.kind}');
    if (e.kind == 'exited') {
      pop();
      return;
    }
    failed.value = status.value = switch (e.kind) {
      'alreadyOpen' => l10n.editAlreadyOpen,
      'declined' || 'locked' => l10n.editDeclined,
      _ => l10n.editMissing,
    };
    return;
  } catch (e) {
    log.add('failed: $e');
    failed.value = status.value = '$e';
    return;
  }
  pop();
}

Future<List<PickedFile>> pickFiles(
    {List<String>? exts, bool photos = false}) async {
  lastPickPhotosForTesting = photos;
  final test = pickFilesForTesting;
  if (test != null) return test();
  // coverage:ignore-start
  final r = await fp.FilePicker.pickFiles(
      type: photos
          ? fp.FileType.media
          : (exts == null ? fp.FileType.any : fp.FileType.custom),
      allowedExtensions: photos ? null : exts,
      darwinOptions: const fp.DarwinOptions(
          assetRepresentationMode: fp.DarwinAssetRepresentationMode.current));
  final out = <PickedFile>[];
  for (final f in r) {
    final p = f.path;
    if (p != null) {
      var name = f.name;
      if (extOf(name).isEmpty) {
        final fromPath = p.split(Platform.pathSeparator).last;
        if (extOf(fromPath).isNotEmpty) name = fromPath;
      }
      out.add(PickedFile(uploadName(name), Uint8List(0),
          path: p, size: await f.length() ?? 0));
    }
  }
  return out;
  // coverage:ignore-end
}

Future<Uint8List> pickedFileBytes(PickedFile f) async {
  final disk = f.path;
  if (disk == null) return f.bytes;
  return File(disk).readAsBytes();
}

/// Upload a picked file. Disk files are read in short pieces so a chunk is
/// never copied onto the UI isolate in one buffer.
Future<void> uploadPicked(Api api, String pid, String path, PickedFile f,
    [void Function(int sent, int total)? onProgress]) async {
  final disk = f.path;
  if (disk == null) {
    onProgress?.call(0, f.bytes.length);
    try {
      final hash = await sha256Bytes(f.bytes);
      if (await api.instantUpload(pid, path, hash, f.bytes.length)) {
        onProgress?.call(f.bytes.length, f.bytes.length);
        return;
      }
    } catch (_) {}
    await api.upload(pid, path, f.bytes);
    onProgress?.call(f.bytes.length, f.bytes.length);
    return;
  }
  try {
    final hash = await sha256Stream(File(disk).openRead());
    if (await api.instantUpload(pid, path, hash, f.size)) {
      onProgress?.call(f.size, f.size);
      return;
    }
  } catch (_) {}
  await api.uploadChunkedStream(
      pid, path, f.size, (a, b) => File(disk).openRead(a, b), onProgress);
}

Future<void> uploadAvatarPicked(Api api, PickedFile f) async {
  final disk = f.path;
  if (disk == null) return api.uploadAvatar(f.bytes);
  await api.uploadAvatar(await File(disk).readAsBytes());
}

void installDropHandler(void Function(List<PickedFile>) onDrop) {}

Widget? Function(String videoId)? youTubeInlinePlayerForTesting;
Future<void> Function(String videoId, String title)?
    openYouTubeEmbedWindowForTesting;
bool? youTubeInlineSupportedForTesting;

// coverage:ignore-start
Widget _nativeYouTubeEmbed(String videoId) =>
    NativeYouTubeEmbed(videoId: videoId);
// coverage:ignore-end

Widget? youTubeInlinePlayer(String videoId) {
  final test = youTubeInlinePlayerForTesting;
  if (test != null) return test(videoId);
  final supported = youTubeInlineSupportedForTesting ??
      (Platform.isAndroid || Platform.isIOS || Platform.isMacOS);
  if (!supported) return null;
  return _nativeYouTubeEmbed(videoId);
}

Future<void> openYouTubeEmbedWindow(String videoId, String title) async {
  final test = openYouTubeEmbedWindowForTesting;
  if (test != null) return test(videoId, title);
  // coverage:ignore-start
  final embed = youTubeEmbedUrl(videoId);
  if (!isDesktop) return openExternal('https://youtu.be/$videoId');
  final exe = await craftBinary('wfm-webview');
  if (exe.isNotEmpty && await File(exe).exists()) {
    final spawn = spawnHelperForTesting ?? spawnHelper;
    await spawn(
        exe, [embed, '--title', title, '--referer', youTubeEmbedReferer], {});
    return;
  }
  return openExternal('https://youtu.be/$videoId');
  // coverage:ignore-end
}

Widget Function(String url, bool audio,
    {void Function(double aspectRatio)? onAspectRatio})? mediaPlayerForTesting;

Widget mediaPlayer(String url,
    {required bool audio,
    required String openLabel,
    void Function(double aspectRatio)? onAspectRatio}) {
  final t = mediaPlayerForTesting;
  if (t != null) return t(url, audio, onAspectRatio: onAspectRatio);
  return NativeMediaPlayer(
    url: url,
    audio: audio,
    openLabel: openLabel,
    headers: Api.i.imageHeaders,
    openExternally: () => openExternal(url),
    onAspectRatio: onAspectRatio,
  );
}
