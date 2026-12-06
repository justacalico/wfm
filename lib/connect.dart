import 'dart:async';

import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'main.dart';
import 'platform.dart';
import 'updater.dart';
import 'version_check.dart';

String? appVersionForTesting;
Future<String> appVersion() async {
  final test = appVersionForTesting;
  if (test != null) return test;
  // coverage:ignore-start
  return (await PackageInfo.fromPlatform()).version;
  // coverage:ignore-end
}

/// Where updates live: the GitLab releases, tagged v{server}.
String releaseUrl(String version) =>
    'https://gitlab.com/HttpAnimations/wfm/-/releases/v$version';

String normalizeServerUrl(String raw) {
  var u = raw.trim();
  if (u.isEmpty) return u;
  if (!u.contains('://')) u = 'https://$u';
  while (u.endsWith('/')) {
    u = u.substring(0, u.length - 1);
  }
  return u;
}

/// (allowed, server version). The client may only run the same release
/// as the server it talks to, unless the owner opted to let outdated
/// clients in.
Future<(bool, String)> serverMatches(Api api) async {
  final info = await api.serverInfo();
  final mine = await appVersion();
  final allowOutdated = isMobile
      ? info.allowOutdatedMobileClients
      : isDesktop
          ? info.allowOutdatedDesktopClients
          : info.allowOutdatedWebClients;
  final comparison = compareVersions(mine, info.version);
  return (
    comparison == VersionComparison.same ||
        (comparison == VersionComparison.older && allowOutdated),
    info.version,
  );
}

/// The native-only part of the gate: resolves the saved server and session,
/// then enforces the version match. Returns a page when the normal gate
/// should not run.
Future<Widget?> nativeGate(Api api) async {
  final prefs = await SharedPreferences.getInstance();
  final server = prefs.getString('server');
  if (server == null || server.isEmpty) return const ConnectPage();
  api.baseUrl = server;
  api.sessionToken = prefs.getString('session') ?? '';
  final (ok, ver) = await serverMatches(api);
  if (!ok) return UpdatePage(serverVersion: ver);
  return null;
}

Future<void> changeServer(BuildContext context) async {
  (await SharedPreferences.getInstance()).remove('server');
  if (context.mounted) {
    Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const ConnectPage()), (_) => false);
  }
}

class ConnectPage extends StatefulWidget {
  const ConnectPage({super.key});
  @override
  State<ConnectPage> createState() => _ConnectPageState();
}

class _ConnectPageState extends State<ConnectPage> {
  final _url = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    final url = normalizeServerUrl(_url.text);
    if (url.isEmpty) return;
    setState(() => _busy = true);
    try {
      Api.i.baseUrl = url;
      final (ok, ver) = await serverMatches(Api.i);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('server', url);
      if (!mounted) return;
      if (!ok) {
        Navigator.of(context).pushReplacement(
            MaterialPageRoute(builder: (_) => UpdatePage(serverVersion: ver)));
        return;
      }
      if (mounted) {
        Navigator.of(context)
            .pushReplacement(MaterialPageRoute(builder: (_) => const Gate()));
      }
    } catch (e) {
      if (mounted) snack(context, context.l10n.notAWfmServer);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(backgroundColor: Colors.transparent, actions: const [
        Padding(padding: EdgeInsets.only(right: 8), child: AuthPickers()),
      ]),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(24),
              children: [
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Image.asset('assets/icon.png', width: 36, height: 36),
                  const SizedBox(width: 10),
                  Text(l10n.appTitle,
                      style: Theme.of(context).textTheme.headlineMedium),
                ]),
                const SizedBox(height: 24),
                Text(l10n.connectSubtitle, textAlign: TextAlign.center),
                const SizedBox(height: 20),
                TextField(
                    controller: _url,
                    decoration:
                        dec(l10n.serverAddress, 'https://wfm.school.example'),
                    autofocus: true,
                    keyboardType: TextInputType.url,
                    onSubmitted: (_) => _go()),
                const SizedBox(height: 20),
                FilledButton(
                    onPressed: _busy ? null : _go,
                    child: Text(_busy ? l10n.connecting : l10n.connect)),
              ]),
        ),
      ),
    );
  }
}

/// Blocks the app when the server runs a different release; the only ways
/// out are updating the app or pointing it at another server.
class UpdatePage extends StatefulWidget {
  final String serverVersion;
  const UpdatePage({super.key, required this.serverVersion});
  @override
  State<UpdatePage> createState() => _UpdatePageState();
}

class _UpdatePageState extends State<UpdatePage> {
  bool _busy = false;
  bool _autoStarted = false;
  bool _autoUnavailable = false;
  bool _quitting = false;
  String _mine = '';
  String _updateError = '';
  DesktopUpdateStatus? _updateStatus;
  StreamSubscription<DesktopUpdateStatus>? _updateSub;

  @override
  void initState() {
    super.initState();
    appVersion().then((v) {
      if (!mounted) return;
      setState(() => _mine = v);
      _startAutoUpdate();
    });
  }

  @override
  void dispose() {
    _updateSub?.cancel();
    super.dispose();
  }

  void _startAutoUpdate() {
    if (_autoStarted ||
        !isDesktop ||
        compareVersions(_mine, widget.serverVersion) !=
            VersionComparison.older) {
      return;
    }
    _autoStarted = true;
    unawaited(_runAutoUpdate());
  }

  Future<void> _runAutoUpdate() async {
    try {
      final failure = await desktopUpdateFailure(widget.serverVersion);
      if (!mounted) return;
      if (failure != null) {
        setState(() {
          _autoUnavailable = true;
          _updateError = failure;
        });
        return;
      }
      final session = await startDesktopUpdater(widget.serverVersion);
      if (!mounted) return;
      if (session == null) {
        setState(() => _autoUnavailable = true);
        return;
      }
      _updateSub = session.statuses.listen((status) {
        if (!mounted) return;
        setState(() {
          _updateStatus = status;
          if (status.state == DesktopUpdateState.error) {
            _updateError = status.message;
          }
        });
        if (status.state == DesktopUpdateState.ready && !_quitting) {
          _quitting = true;
          unawaited(quitForDesktopUpdate());
        }
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _autoUnavailable = true;
          _updateError = '$e';
        });
      }
    }
  }

  Future<void> _check() async {
    setState(() => _busy = true);
    try {
      final (ok, _) = await serverMatches(Api.i);
      if (!mounted) return;
      if (ok) {
        Navigator.of(context)
            .pushReplacement(MaterialPageRoute(builder: (_) => const Gate()));
      } else {
        snack(context, context.l10n.updateStillRequired);
      }
    } catch (e) {
      if (mounted) snack(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final server = widget.serverVersion.isEmpty ? '?' : widget.serverVersion;
    final mine = _mine.isEmpty ? '?' : _mine;
    final comparison = compareVersions(_mine, widget.serverVersion);
    final newer = comparison == VersionComparison.newer;
    final auto = isDesktop &&
        !_autoUnavailable &&
        _updateError.isEmpty &&
        comparison == VersionComparison.older;
    final ready = switch (_updateStatus?.state) {
      DesktopUpdateState.ready ||
      DesktopUpdateState.installing ||
      DesktopUpdateState.relaunching =>
        true,
      _ => false,
    };
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.system_update_alt, size: 40),
                const SizedBox(height: 12),
                Text(
                  l10n.updateRequired,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(
                  newer
                      ? l10n.updateNewerClientBody(server, mine)
                      : auto
                          ? l10n.updateAutomatic(server)
                          : l10n.updateRequiredBody(server, mine),
                  textAlign: TextAlign.center,
                ),
                if (auto) ...[
                  const SizedBox(height: 20),
                  LinearProgressIndicator(
                    value: ready
                        ? 1
                        : _updateStatus?.state == DesktopUpdateState.downloading
                            ? _updateStatus?.progress
                            : null,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    ready ? l10n.updateReadyRestart : l10n.updateWorking,
                    textAlign: TextAlign.center,
                  ),
                ],
                if (_updateError.isNotEmpty || _autoUnavailable) ...[
                  const SizedBox(height: 12),
                  Text(
                    _updateError.isEmpty
                        ? l10n.updateAutomaticUnavailable
                        : l10n.updateAutomaticFailed,
                    textAlign: TextAlign.center,
                  ),
                ],
                const SizedBox(height: 20),
                if (!auto)
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (!newer)
                        FilledButton(
                          onPressed: _busy
                              ? null
                              : () => openExternal(
                                    releaseUrl(widget.serverVersion),
                                  ),
                          child: Text(l10n.downloadUpdate),
                        ),
                      OutlinedButton(
                        onPressed: _busy ? null : _check,
                        child: Text(_busy ? l10n.checking : l10n.checkAgain),
                      ),
                      TextButton(
                        onPressed: _busy ? null : () => changeServer(context),
                        child: Text(l10n.changeServer),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
