import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;

import '../api.dart';
import 'log.dart';
import 'sync.dart';

class CraftOpenException implements Exception {
  CraftOpenException(this.kind);
  final String kind; // alreadyOpen | declined | locked | missing | exited
}

String newRunId() => List.generate(16,
        (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'))
    .join();

String newControlToken() {
  const hex = '0123456789abcdef';
  final r = Random.secure();
  return List.generate(64, (_) => hex[r.nextInt(16)]).join();
}

/// The part of a spawned craft process the runner needs; real builds hand
/// back a [Process], tests a fake.
abstract class CraftProcess {
  int get pid;
  Future<int> get exit;
  Stream<List<int>> get stdout;
  Stream<List<int>> get stderr;
  void kill();
  bool get alive;
}

class _SpawnedProcess implements CraftProcess {
  _SpawnedProcess(this.p);
  final Process p;
  @override
  int get pid => p.pid;
  @override
  Future<int> get exit => p.exitCode;
  @override
  Stream<List<int>> get stdout => p.stdout;
  @override
  Stream<List<int>> get stderr => p.stderr;
  @override
  void kill() => p.kill();
  @override
  bool get alive => processAlive(p.pid);
}

bool processAlive(int pid) {
  if (pid <= 0) return false;
  if (Platform.isWindows) {
    // coverage:ignore-start
    final r = Process.runSync('tasklist', ['/FI', 'PID eq $pid', '/NH']);
    return r.exitCode == 0 && '${r.stdout}'.contains('$pid');
    // coverage:ignore-end
  }
  final r = Process.runSync('kill', ['-0', '$pid']);
  return r.exitCode == 0;
}

typedef CraftSpawn = Future<CraftProcess> Function(
    String exe, List<String> args,
    {String? workingDirectory, Map<String, String>? env});

Future<CraftProcess> _start(String exe, List<String> args,
        {String? workingDirectory, Map<String, String>? env}) async =>
    _SpawnedProcess(await Process.start(exe, args,
        workingDirectory: workingDirectory,
        environment: env,
        mode: ProcessStartMode.normal));

/// One open native craft window: a spawned upstream binary pointed at a
/// local checkout, a heartbeat on its write lock, and a periodic diff-push
/// back to the server. The process never talks to the server itself.
class CraftRun {
  CraftRun(this.craft, this.projectId, this.runId, this.proc, this.engine,
      this.checkout, this.log);

  final String craft, projectId, runId;
  final CraftProcess proc;
  final SyncEngine engine;
  final Checkout checkout;
  final CraftLog log;
  final done = Completer<void>();
  Timer? heartbeat, scanner;
  StreamSubscription<FileSystemEvent>? pushWatcher;
  bool lockLost = false, released = false;
  Object? lastError;

  /// Last reported sync state, mirrored to `<checkout>/.wfm/sync.json` so a
  /// craft editor window can show what the shell is uploading.
  Map<String, Object?> syncInfo = {'state': 'idle'};

  File get _syncFile => File(p.join(checkout.dir.path, '.wfm', 'sync.json'));

  Future<void> _flushSync() => _writeSyncJson(_syncFile, syncInfo);

  /// A push that reports itself to the status file while it runs.
  Future<SyncResult> pushTracked() async {
    if (engine.closed) return SyncResult();
    syncInfo['state'] = 'syncing';
    syncInfo['phase'] = 'push';
    unawaited(_flushSync());
    try {
      final r = await engine.push();
      syncInfo['state'] = 'idle';
      syncInfo.remove('error');
      if (r.pushed > 0 || r.conflicts.isNotEmpty) {
        log.add('push: ${r.pushed} file(s) up'
            '${r.conflicts.isEmpty ? '' : ', conflicts: ${r.conflicts.join(', ')}'}');
      }
      return r;
    } catch (e) {
      syncInfo['state'] = 'error';
      syncInfo['error'] = '$e';
      log.add('push failed: $e');
      rethrow;
    } finally {
      unawaited(_flushSync());
    }
  }

  String get lockKind => CraftRunner.lockKindOf(craft);

  String get clientId => '$craft:$runId';
}

typedef LockLost = void Function(CraftRun run);
typedef SyncStatus = void Function(String phase, int done, int total);

/// Writes the editor-facing sync record atomically (tmp + rename): readers in
/// the craft window can never see a torn file from two in-flight writes.
Future<void> _writeSyncJson(File f, Map<String, Object?> info) async {
  try {
    // A torn-down checkout must not be resurrected by a late status write.
    if (!f.parent.parent.existsSync()) return;
    f.parent.createSync(recursive: true);
    final tmp = File('${f.path}.tmp');
    tmp.writeAsStringSync(jsonEncode({
      ...info,
      'updated': DateTime.now().millisecondsSinceEpoch,
    }));
    tmp.renameSync(f.path);
  } catch (_) {}
}

/// The subset of a user's WFM key map that belongs to `craft`: scriptcraft
/// and deckcraft bindings are stored prefixed (`sc.`/`dc.`); filmcraft owns
/// the unprefixed keys.
Map<String, String> craftBindings(String craft, Map<String, String> all) {
  const prefixes = {'scriptcraft': 'sc.', 'deckcraft': 'dc.'};
  final mine = prefixes[craft];
  final out = <String, String>{};
  for (final e in all.entries) {
    if (mine != null) {
      if (e.key.startsWith(mine)) out[e.key.substring(mine.length)] = e.value;
    } else if (!prefixes.values.any((x) => e.key.startsWith(x))) {
      out[e.key] = e.value;
    }
  }
  return out;
}

/// The extensions the web host treats as importable media; the remote index
/// lists the same set so the bundled FilmCraft restores the same clips.
final _mediaName = RegExp(
    r'\.(mp4|mov|mkv|webm|avi|mts|m2ts|mxf|mp3|wav|aac|flac|ogg|oga|m4a|opus|png|jpe?g|webp|gif|tiff?|bmp|srt|vtt|dng|exr|hdr)$',
    caseSensitive: false);

/// Owns all live native craft sessions. One run per (craft, project); a
/// second open of the same pair is refused, everything else runs side by
/// side.
class CraftRunner {
  CraftRunner(this.api,
      {CraftSpawn? spawn,
      this.pushInterval = const Duration(seconds: 5),
      this.beatInterval = const Duration(seconds: 20),
      this.readyTimeout = const Duration(seconds: 120)})
      : _spawn = spawn ?? _start;

  final Api api;
  final CraftSpawn _spawn;
  final Duration pushInterval, beatInterval, readyTimeout;
  final runs = <String, CraftRun>{};

  static String lockKindOf(String craft) =>
      const {
        'scriptcraft': 'script',
        'deckcraft': 'deck',
      }[craft] ??
      'edit';

  /// Keys mid-open: a second click during the pull/spawn wait must not start
  /// a parallel open that would trip over the first one's lock.
  final _pending = <String>{};

  bool hasProject(String projectId) =>
      _pending.any((k) => k.endsWith(':$projectId')) ||
      runs.keys.any((k) => k.endsWith(':$projectId'));

  /// Acquiring the lock, pulling the doc eagerly, spawning the binary and
  /// arming sync. [takeOver] decides whether a held lock is forced; it gets
  /// the conflict detail from the server. Every step lands in [log] (and
  /// `<checkout>/.wfm/run.log`) so a stuck or refused open can be diagnosed.
  Future<CraftRun> open(
    String craft,
    String projectId,
    Directory checkoutDir,
    String exe, {
    required Future<bool> Function(String detail) takeOver,
    required LockLost lockLost,
    SyncStatus? status,
    String? dataDir,
    String? projectName,
    bool pullMedia = true,
    CraftLog? log,
    CraftSpawn? spawn,
    bool exeRequired = true,
  }) async {
    final key = '$craft:$projectId';
    final log0 = log ?? CraftLog(key);
    if (runs.containsKey(key)) {
      log0.add('refused: $key is already open');
      throw CraftOpenException('alreadyOpen');
    }
    if (!_pending.add(key)) {
      log0.add('refused: $key is mid-open');
      throw CraftOpenException('alreadyOpen');
    }
    try {
      return await _open(craft, projectId, checkoutDir, exe, key, log0,
          takeOver: takeOver,
          lockLost: lockLost,
          status: status,
          dataDir: dataDir,
          projectName: projectName,
          pullMedia: pullMedia,
          spawn: spawn,
          exeRequired: exeRequired);
    } finally {
      _pending.remove(key);
    }
  }

  Future<CraftRun> _open(
    String craft,
    String projectId,
    Directory checkoutDir,
    String exe,
    String key,
    CraftLog log, {
    required Future<bool> Function(String detail) takeOver,
    required LockLost lockLost,
    SyncStatus? status,
    String? dataDir,
    String? projectName,
    bool pullMedia = true,
    CraftSpawn? spawn,
    bool exeRequired = true,
  }) async {
    if (exeRequired && !File(exe).existsSync()) {
      log.add('editor binary missing: $exe');
      throw CraftOpenException('missing');
    }
    final runId = newRunId();
    final clientId = '$craft:$runId';
    final kind = lockKindOf(craft);
    log.add('open $key run=$runId kind=$kind');
    status?.call('lock', 0, 0);
    var (ok, detail) = await api.lockAcquire(projectId, kind, clientId);
    log.add(ok ? 'lock acquired' : 'lock held by "$detail"');
    if (!ok) {
      if (!await takeOver(detail)) {
        log.add('take-over declined');
        throw CraftOpenException('declined');
      }
      (ok, detail) =
          await api.lockAcquire(projectId, kind, clientId, force: true);
      log.add(ok ? 'lock force-acquired' : 'force acquire refused');
      if (!ok) throw CraftOpenException('locked');
    }
    final checkout = Checkout(checkoutDir);
    await checkoutDir.create(recursive: true);
    await log.attach(File(p.join(checkoutDir.path, '.wfm', 'run.log')));
    final syncFile = File(p.join(checkoutDir.path, '.wfm', 'sync.json'));
    final syncInfo = <String, Object?>{'state': 'idle'};
    Future<void> flushSync() => _writeSyncJson(syncFile, syncInfo);
    final engine = SyncEngine(api, projectId, clientId, checkout);
    engine.onProgress = (rel, done, total) {
      status?.call(engine.phase, done, total);
      syncInfo.addAll({
        'state': 'syncing',
        'phase': engine.phase,
        'file': rel,
        'done': done,
        'total': total,
      });
      unawaited(flushSync());
    };
    engine.onFileProgress = (rel, sent, total) {
      syncInfo.addAll({
        'state': 'syncing',
        'phase': engine.phase,
        'file': rel,
        'sent': sent,
        'bytes': total,
      });
      unawaited(flushSync());
    };
    CraftProcess proc;
    late CraftRun run;
    try {
      var sw = Stopwatch()..start();
      final pulled = await engine.pull(docOnly: !pullMedia);
      log.add(
          'pull done in ${sw.elapsedMilliseconds}ms: ${pulled.pulled} file(s)'
          '${pulled.conflicts.isEmpty ? '' : ', conflicts: ${pulled.conflicts.join(', ')}'}');
      if (!pullMedia) {
        status?.call('index', 0, 0);
        sw = Stopwatch()..start();
        final idx = await writeRemoteIndex(projectId, checkout);
        log.add('remote index in ${sw.elapsedMilliseconds}ms: '
            '${idx.folders} folder(s), ${idx.media} media');
      }
      syncInfo['state'] = 'idle';
      await flushSync();
      // The editor's own shortcut store is upstream's and per-data-dir; the
      // shell hands the WFM key map over as a file instead (`WFM_SHORTCUTS`),
      // in the same `{"b": {…}}` shape the web host messages carry.
      String? shortcutsPath;
      try {
        final b = craftBindings(craft, await api.shortcuts());
        final f = File(p.join(checkoutDir.path, '.wfm', 'shortcuts.json'));
        await f.parent.create(recursive: true);
        await f.writeAsString(jsonEncode({'b': b}));
        shortcutsPath = f.path;
      } catch (e) {
        log.add('shortcuts fetch failed: $e');
      }
      final doc = File(p.join(checkoutDir.path, 'project.fcproj'));
      if (!doc.existsSync()) {
        // The server has no doc for this project: the patched editor opens
        // the missing path as a new project named by WFM_PROJECT_NAME and
        // saves over it, so the run can push a usable project back.
        log.add('no project doc on the server; starting ${doc.path}');
      }
      status?.call('spawn', 0, 0);
      log.add(
          'spawn $exe "${doc.path}"${dataDir == null ? '' : ' dataDir=$dataDir'}');
      final readyFile = File(p.join(checkoutDir.path, '.wfm', 'editor-ready'));
      final embeddedError =
          File(p.join(checkoutDir.path, '.wfm', 'editor-error'));
      final embeddedState =
          File(p.join(checkoutDir.path, '.wfm', 'editor-state'));
      for (final f in [readyFile, embeddedError, embeddedState]) {
        if (f.existsSync()) await f.delete();
      }
      var controlPort = 0;
      var controlToken = '';
      var aiControlFile = '';
      if (craft == 'filmcraft') {
        final ls = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        controlPort = ls.port;
        await ls.close();
        controlToken = newControlToken();
        aiControlFile =
            p.join(dataDir ?? p.join(checkoutDir.path, '.wfm'), 'ai-control');
      }
      final remoteToken = pullMedia ? '' : await api.mediaToken(projectId);
      final spawn0 = spawn ?? _spawn;
      proc = await spawn0(
          exe,
          [
            doc.path,
            if (craft == 'filmcraft') ...['--control', '$controlPort'],
          ],
          workingDirectory: checkoutDir.path,
          env: {
            if (dataDir != null) 'FILMCRAFT_DATA_DIR': dataDir,
            'WFM_SYNC_STATUS': syncFile.path,
            'WFM_READY_FILE': readyFile.path,
            'WFM_PROJECT_NAME': projectName ?? 'Untitled',
            if (shortcutsPath != null) 'WFM_SHORTCUTS': shortcutsPath,
            if (craft == 'filmcraft') ...{
              'WFM_FILMCRAFT_CONTROL_PORT': '$controlPort',
              'WFM_FILMCRAFT_CONTROL_TOKEN': controlToken,
              'WFM_AI_CONTROL_FILE': aiControlFile,
            },
            if (!pullMedia) ...{
              'FILMCRAFT_REMOTE_URL': api.baseUrl,
              'FILMCRAFT_REMOTE_TOKEN': remoteToken,
              'FILMCRAFT_REMOTE_PROJECT': projectId,
              'FILMCRAFT_REMOTE_ROOT': checkoutDir.path,
            },
          });
      log.add('editor running as pid ${proc.pid}');
      // Attach before the ready wait so output from an editor that dies at
      // startup still lands in the log.
      log.attachOutput(proc.stdout, 'out');
      log.attachOutput(proc.stderr, 'err');
      // The editor writes editor-ready once its first frames are up; until
      // then the open is not done and the lock must not be held. The wait is
      // wall-clock: a fake-async zone must not freeze it.
      var up = 'ready';
      if (!readyFile.existsSync()) {
        final gate = Completer<String>();
        void tick() {
          if (gate.isCompleted) return;
          if (readyFile.existsSync()) {
            gate.complete('ready');
          } else if (embeddedError.existsSync()) {
            gate.complete('embedded-error');
          } else if (!proc.alive) {
            gate.complete('dead');
          }
        }

        tick();
        final poll = Zone.root.createPeriodicTimer(
            const Duration(milliseconds: 250), (_) => tick());
        final timer = Zone.root.createTimer(readyTimeout, () {
          if (!gate.isCompleted) gate.complete('timeout');
        });
        up = await Future.any<String>(
            [proc.exit.then<String>((c) => 'code $c'), gate.future]);
        poll.cancel();
        timer.cancel();
      }
      if (up != 'ready') {
        log.add(up == 'timeout'
            ? 'editor did not open in ${readyTimeout.inSeconds}s'
            : 'editor exited during startup ($up)');
        for (final diagnostic in [
          (embeddedError, 'embedded error'),
          (embeddedState, 'embedded state'),
        ]) {
          final file = diagnostic.$1;
          if (!file.existsSync()) continue;
          final text = (await file.readAsString()).trim();
          if (text.isNotEmpty) log.add('${diagnostic.$2}: $text');
        }
        if (up == 'timeout' || up == 'embedded-error') {
          proc.kill();
          throw StateError(up == 'timeout'
              ? 'editor did not open in ${readyTimeout.inSeconds}s'
              : 'embedded editor failed during startup');
        }
        throw CraftOpenException('exited');
      }
      log.add('editor window up');
      if (!pullMedia) {
        // Media still lives on the server after a lazy pull; stage it into
        // the checkout in the background so reads resolve locally.
        unawaited(engine.prefetchMedia().then((n) {
          if (n > 0) log.add('prefetch: staged $n file(s)');
        }, onError: (Object e) => log.add('prefetch stopped: $e')));
      }
    } catch (e) {
      log.add('open failed: $e');
      try {
        await api.lockRelease(projectId, kind, clientId);
        log.add('lock released after failed open');
      } catch (_) {}
      rethrow;
    }
    run = CraftRun(craft, projectId, runId, proc, engine, checkout, log)
      ..syncInfo = syncInfo;
    run.heartbeat = Timer.periodic(beatInterval, (_) async {
      try {
        if (!await api.lockHeartbeat(projectId, kind, clientId)) {
          run.lockLost = true;
          log.add('heartbeat: lock lost');
          lockLost(run);
        }
      } catch (e) {
        log.add('heartbeat failed: $e');
      }
    });
    run.scanner = Timer.periodic(pushInterval, (_) {
      if (engine.busy) return;
      unawaited(run.pushTracked().onError((e, _) {
        run.lastError = e;
        return SyncResult();
      }));
    });
    // The editor drops `.wfm/push-requested` after a save or an import: the
    // push starts on that marker instead of waiting for the next scan.
    final mark = p.join(checkoutDir.path, '.wfm', 'push-requested');
    await Directory(p.dirname(mark)).create(recursive: true);
    run.pushWatcher = Directory(p.dirname(mark)).watch().listen((e) {
      if (e.path != mark || engine.closed) return;
      unawaited(File(mark).delete().catchError((_) => File(mark)));
      unawaited(run.pushTracked().onError((e, _) {
        run.lastError = e;
        return SyncResult();
      }));
    });
    runs[key] = run;
    unawaited(proc.exit.then((code) async {
      log.add('editor exited code=$code');
      run.heartbeat?.cancel();
      run.scanner?.cancel();
      run.pushWatcher?.cancel();
      try {
        // The last push links into the ops chain before `closed` stops new
        // work, so awaiting it drains every sync the run still owes the
        // server.
        final last = run.pushTracked();
        engine.closed = true;
        try {
          await last;
        } catch (e) {
          run.lastError = e;
        }
        try {
          await api.lockRelease(projectId, kind, clientId);
          run.released = true;
          log.add('lock released');
        } catch (e) {
          log.add('lock release failed: $e');
        }
      } finally {
        // A throw above must not strand the run in `runs` or hang shutdown.
        runs.remove(key);
        log.add('run closed');
        if (!run.done.isCompleted) run.done.complete();
        unawaited(log.close());
      }
    }));
    return run;
  }

  /// The index the bundled FilmCraft reads for a lazy open
  /// (`<checkout>/.wfm/remote.json`): every folder and media path on the
  /// server, so the editor can rebuild the bins and reference media that was
  /// never downloaded. Mirrors the folder/media-ref messages the web host
  /// sends — same folder set, same media filter. Media staged in the checkout
  /// that the shell has not pushed yet is listed too: an index holding only
  /// the server's files would mark it missing on the next open. Returns the
  /// counts written for the run log.
  Future<({int folders, int media})> writeRemoteIndex(
      String projectId, Checkout checkout) async {
    final folders = <String>{};
    final media = <String>{};
    for (final e in await api.manifest(projectId)) {
      if (e.path == 'Exports' || e.path.startsWith('Exports/')) continue;
      if (e.isDir) {
        folders.add(e.path);
      } else if (!e.name.endsWith('.fcproj') && _mediaName.hasMatch(e.name)) {
        media.add(e.path);
      }
    }
    final root = checkout.dir.path;
    for (final e in checkout.dir.listSync(recursive: true)) {
      final rel = p.relative(e.path, from: root).replaceAll('\\', '/');
      if (rel == '.wfm' ||
          rel.startsWith('.wfm/') ||
          rel == 'Exports' ||
          rel.startsWith('Exports/') ||
          rel == 'out' ||
          rel.startsWith('out/')) {
        continue;
      }
      if (e is Directory) {
        folders.add(rel);
      } else if (e is File &&
          !rel.endsWith('.fcproj') &&
          _mediaName.hasMatch(p.basename(rel))) {
        media.add(rel);
      }
    }
    // A media file's parent folders exist implicitly; list them so every bin
    // the media belongs to is rebuilt even when the manifest skips directories.
    for (final m in media) {
      var d = p.dirname(m);
      while (d != '.' && d.isNotEmpty) {
        folders.add(d);
        d = p.dirname(d);
      }
    }
    final counts = (folders: folders.length, media: media.length);
    final f = File(p.join(checkout.dir.path, '.wfm', 'remote.json'));
    if (!checkout.dir.existsSync()) return counts;
    await f.parent.create(recursive: true);
    await f.writeAsString(jsonEncode({
      'folders': folders.toList()..sort(),
      'media': media.toList()..sort(),
    }));
    return counts;
  }

  /// Best-effort shutdown for app exit: kill children, push, release.
  Future<void> shutdown() async {
    for (final run in runs.values.toList()) {
      run.log.add('shutdown: killing editor pid ${run.proc.pid}');
      run.heartbeat?.cancel();
      run.scanner?.cancel();
      run.pushWatcher?.cancel();
      final last = run.pushTracked();
      run.engine.closed = true;
      run.proc.kill();
      try {
        await last;
      } catch (_) {}
      try {
        await api.lockRelease(run.projectId, run.lockKind, run.clientId);
      } catch (_) {}
      runs.remove('${run.craft}:${run.projectId}');
      // The exit handler finishes the run once its final push lands; waiting
      // for it keeps no writer alive past shutdown.
      await run.done.future;
    }
  }
}
