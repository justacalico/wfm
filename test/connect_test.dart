import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wfm/api.dart';
import 'package:wfm/connect.dart';
import 'package:wfm/craft/embedded.dart';
import 'package:wfm/craft/log.dart';
import 'package:wfm/craft/runner.dart';
import 'package:wfm/craft/sync.dart';
import 'package:wfm/l10n/app_localizations_en.dart';
import 'package:wfm/main.dart';
import 'package:wfm/native_media_player.dart';
import 'package:wfm/platform_io.dart';
import 'package:wfm/prefs.dart';
import 'package:wfm/updater.dart';
import 'package:wfm/youtube_embed.dart';
import 'package:window_manager/window_manager.dart';

import 'helpers.dart';

class _Proc implements CraftProcess {
  final done = Completer<int>();
  bool killed = false;
  bool running = true;
  @override
  int get pid => 4242;
  @override
  Future<int> get exit => done.future;
  @override
  Stream<List<int>> get stdout => const Stream.empty();
  @override
  Stream<List<int>> get stderr => const Stream.empty();
  @override
  void kill() {
    killed = true;
    running = false;
    if (!done.isCompleted) done.complete(0);
  }

  @override
  bool get alive => running;
}

void main() {
  final l10n = AppLocalizationsEn();
  late Directory tmp;

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('connect_test');
    await CraftLog.closeGlobal();
    SharedPreferences.setMockInitialValues({'server': 'http://test'});
    appVersionForTesting = '1.2.3';
    openExternalForTesting = null;
    openEditorForTesting = null;
    craftRunnerForTesting = null;
    craftDirForTesting = '';
    appSupportForTesting = tmp.path;
    editorsInBrowserForTesting = null;
    spawnHelperForTesting = null;
    spawnDesktopUpdaterForTesting = null;
    startDesktopUpdaterForTesting = null;
    desktopUpdateFailureForTesting = (_) async => null;
    quitForDesktopUpdateForTesting = null;
    desktopUpdatePollIntervalForTesting = Duration.zero;
    desktopUpdateApiForTesting = null;
    isNativeAppForTesting = null;
    isDesktopForTesting = null;
    isMobileForTesting = null;
    isIosForTesting = null;
    embeddedFilmcraftSpawnForTesting = null;
    Prefs.i.resetForTesting();
    resetPreloadsForTesting();
  });

  tearDown(() async {
    appVersionForTesting = null;
    appSupportForTesting = null;
    desktopUpdateFailureForTesting = null;
    spawnDesktopUpdaterForTesting = null;
    startDesktopUpdaterForTesting = null;
    quitForDesktopUpdateForTesting = null;
    desktopUpdateApiForTesting = null;
    await tmp.delete(recursive: true);
  });

  test('normalizeServerUrl fixes user input', () {
    expect(normalizeServerUrl('  '), '');
    expect(normalizeServerUrl('wfm.school'), 'https://wfm.school');
    expect(normalizeServerUrl('http://a/b//'), 'http://a/b');
    expect(normalizeServerUrl('https://x/'), 'https://x');
  });

  test('releaseUrl points at the GitLab tag', () {
    expect(releaseUrl('1.2.3'),
        'https://gitlab.com/HttpAnimations/wfm/-/releases/v1.2.3');
  });

  test('serverMatches compares exact versions', () async {
    final api = installApi();
    expect(await serverMatches(api), (true, '1.2.3'));
    final bad = Api(FakeClient({
      'GET /api/version': (_) => {'version': '9.9'}
    }))
      ..baseUrl = 'http://x';
    expect(await serverMatches(bad), (false, '9.9'));
  });

  test('serverMatches applies the allowance for each client class', () async {
    Future<bool> allows(Map<String, dynamic> body) async {
      final api = Api(FakeClient({'GET /api/version': (_) => body}))
        ..baseUrl = 'http://x';
      return (await serverMatches(api)).$1;
    }

    isMobileForTesting = false;
    isDesktopForTesting = false;
    expect(await allows({'version': '9.9', 'allowOutdatedWebClients': true}),
        isTrue);
    expect(
        await allows({
          'version': '9.9',
          'allowOutdatedDesktopClients': true,
          'allowOutdatedMobileClients': true,
        }),
        isFalse);

    isDesktopForTesting = true;
    expect(
        await allows({'version': '9.9', 'allowOutdatedDesktopClients': true}),
        isTrue);
    expect(
        await allows({
          'version': '9.9',
          'allowOutdatedWebClients': true,
          'allowOutdatedMobileClients': true,
        }),
        isFalse);

    isDesktopForTesting = null;
    isMobileForTesting = true;
    expect(await allows({'version': '9.9', 'allowOutdatedMobileClients': true}),
        isTrue);
    expect(
        await allows({
          'version': '9.9',
          'allowOutdatedWebClients': true,
          'allowOutdatedDesktopClients': true,
        }),
        isFalse);
  });

  test('serverMatches never allows a newer client on an older server',
      () async {
    isDesktopForTesting = true;
    isMobileForTesting = false;
    for (final allow in [false, true]) {
      final api = Api(FakeClient({
        'GET /api/version': (_) => {
              'version': '1.2.2',
              'allowOutdatedDesktopClients': allow,
            }
      }))
        ..baseUrl = 'http://x';
      expect(await serverMatches(api), (false, '1.2.2'));
    }
  });

  test('serverMatches only applies the allowance to older clients', () async {
    isDesktopForTesting = true;
    isMobileForTesting = false;
    final api = Api(FakeClient({
      'GET /api/version': (_) =>
          {'version': '1.2.4', 'allowOutdatedDesktopClients': true}
    }))
      ..baseUrl = 'http://x';
    expect(await serverMatches(api), (true, '1.2.4'));
  });

  test('nativeGate sends unset servers to connect', () async {
    SharedPreferences.setMockInitialValues({});
    installApi();
    expect(await nativeGate(Api.i), isA<ConnectPage>());
  });

  test('nativeGate gates on version mismatch', () async {
    final api = Api(FakeClient({
      'GET /api/version': (_) => {'version': '9.9'}
    }))
      ..baseUrl = 'http://x';
    final w = await nativeGate(api);
    expect(w, isA<UpdatePage>());
    expect((w as UpdatePage).serverVersion, '9.9');
  });

  test('nativeGate passes on a mismatch when outdated clients are allowed',
      () async {
    final api = Api(FakeClient({
      'GET /api/version': (_) =>
          {'version': '9.9', 'allowOutdatedDesktopClients': true}
    }))
      ..baseUrl = 'http://x';
    expect(await nativeGate(api), isNull);
  });

  test('nativeGate restores base url and session token', () async {
    SharedPreferences.setMockInitialValues(
        {'server': 'http://test', 'session': 'tok'});
    installApi();
    expect(await nativeGate(Api.i), isNull);
    expect(Api.i.baseUrl, 'http://test');
    expect(Api.i.sessionToken, 'tok');
  });

  testWidgets('connect page connects to a matching server', (t) async {
    SharedPreferences.setMockInitialValues({});
    installApi();
    await t.pumpWidget(const WfmApp());
    await settle(t);
    expect(find.byType(ConnectPage), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, l10n.connect));
    await settle(t);
    expect(find.byType(ConnectPage), findsOneWidget);
    await t.enterText(find.byType(TextField), 'wfm.school');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await settle(t, 20);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('server'), 'https://wfm.school');
  });

  testWidgets('connect page jumps to update on mismatch', (t) async {
    SharedPreferences.setMockInitialValues({});
    Api.i = Api(FakeClient({
      'GET /api/version': (_) => {'version': '9.9'}
    }));
    await t.pumpWidget(const WfmApp());
    await settle(t);
    await t.enterText(find.byType(TextField), 'a.b');
    await t.tap(find.widgetWithText(FilledButton, l10n.connect));
    await settle(t);
    expect(find.byType(UpdatePage), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getString('server'),
        'https://a.b');
  });

  testWidgets('connect page reports a non-wfm server', (t) async {
    SharedPreferences.setMockInitialValues({});
    Api.i = Api(
        FakeClient({'GET /api/version': (_) => http.Response('nope', 404)}));
    await t.pumpWidget(const WfmApp());
    await settle(t);
    await t.enterText(find.byType(TextField), 'a.b');
    await t.tap(find.widgetWithText(FilledButton, l10n.connect));
    await settle(t);
    expect(find.text(l10n.notAWfmServer), findsOneWidget);
  });

  testWidgets('update page offers download, recheck and change server',
      (t) async {
    String? opened;
    openExternalForTesting = (u) => opened = u;
    Api.i = Api(FakeClient({
      'GET /api/version': (_) => {'version': '9.9'}
    }));
    await t.pumpWidget(const WfmApp());
    await settle(t);
    expect(find.byType(UpdatePage), findsOneWidget);
    expect(find.text(l10n.updateRequiredBody('9.9', '1.2.3')), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, l10n.downloadUpdate));
    expect(opened, releaseUrl('9.9'));
    await t.tap(find.widgetWithText(OutlinedButton, l10n.checkAgain));
    await settle(t);
    expect(find.text(l10n.updateStillRequired), findsOneWidget);
    await t.tap(find.widgetWithText(TextButton, l10n.changeServer));
    await settle(t);
    expect(find.byType(ConnectPage), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getString('server'), isNull);
  });

  testWidgets('update page automatically hands off to the desktop updater',
      (t) async {
    isDesktopForTesting = true;
    isMobileForTesting = false;
    final statuses = StreamController<DesktopUpdateStatus>();
    var started = '';
    var quit = false;
    startDesktopUpdaterForTesting = (version) async {
      started = version;
      return DesktopUpdateSession(statuses.stream, Object());
    };
    quitForDesktopUpdateForTesting = () async => quit = true;
    Api.i = Api(FakeClient({
      'GET /api/version': (_) => {'version': '9.9'}
    }));
    await t.pumpWidget(const WfmApp());
    await settle(t);
    expect(started, '9.9');
    expect(find.text(l10n.updateAutomatic('9.9')), findsOneWidget);
    expect(find.text(l10n.downloadUpdate), findsNothing);
    statuses.add(const DesktopUpdateStatus(DesktopUpdateState.downloading,
        progress: 0.4, version: '9.9'));
    await settle(t, 2);
    expect(
        t
            .widget<LinearProgressIndicator>(
                find.byType(LinearProgressIndicator))
            .value,
        0.4);
    statuses.add(
        const DesktopUpdateStatus(DesktopUpdateState.ready, version: '9.9'));
    await settle(t, 2);
    expect(find.text(l10n.updateReadyRestart), findsOneWidget);
    expect(quit, isTrue);
    await statuses.close();
  });

  testWidgets('updater errors fall back to the manual download', (t) async {
    isDesktopForTesting = true;
    isMobileForTesting = false;
    final statuses = StreamController<DesktopUpdateStatus>();
    startDesktopUpdaterForTesting =
        (version) async => DesktopUpdateSession(statuses.stream, Object());
    Api.i = Api(FakeClient({
      'GET /api/version': (_) => {'version': '9.9'}
    }));
    await t.pumpWidget(const WfmApp());
    await settle(t);
    statuses.add(const DesktopUpdateStatus(DesktopUpdateState.error,
        message: 'missing asset', version: '9.9'));
    await settle(t, 2);
    expect(find.text(l10n.updateAutomaticFailed), findsOneWidget);
    expect(find.text(l10n.downloadUpdate), findsOneWidget);
    await statuses.close();
  });

  testWidgets('updater launch failures fall back to the manual download',
      (t) async {
    isDesktopForTesting = true;
    isMobileForTesting = false;
    desktopUpdateFailureForTesting =
        (version) async => throw StateError('cannot read updater state');
    Api.i = Api(FakeClient({
      'GET /api/version': (_) => {'version': '9.9'}
    }));
    await t.pumpWidget(const WfmApp());
    await settle(t);
    expect(find.text(l10n.updateAutomaticFailed), findsOneWidget);
    expect(find.text(l10n.downloadUpdate), findsOneWidget);
  });

  testWidgets('a remembered updater failure does not retry in a loop',
      (t) async {
    isDesktopForTesting = true;
    isMobileForTesting = false;
    var started = false;
    desktopUpdateFailureForTesting = (version) async => 'missing asset';
    startDesktopUpdaterForTesting = (version) async {
      started = true;
      return null;
    };
    Api.i = Api(FakeClient({
      'GET /api/version': (_) => {'version': '9.9'}
    }));
    await t.pumpWidget(const WfmApp());
    await settle(t);
    expect(started, isFalse);
    expect(find.text(l10n.updateAutomaticFailed), findsOneWidget);
    expect(find.text(l10n.downloadUpdate), findsOneWidget);
  });

  testWidgets('missing updater helper falls back to the manual download',
      (t) async {
    isDesktopForTesting = true;
    isMobileForTesting = false;
    craftDirForTesting = '';
    Api.i = Api(FakeClient({
      'GET /api/version': (_) => {'version': '9.9'}
    }));
    await t.pumpWidget(const WfmApp());
    await settle(t);
    expect(find.text(l10n.updateAutomaticUnavailable), findsOneWidget);
    expect(find.text(l10n.downloadUpdate), findsOneWidget);
  });

  testWidgets('a newer desktop client is blocked without a downgrade',
      (t) async {
    isDesktopForTesting = true;
    isMobileForTesting = false;
    var started = false;
    startDesktopUpdaterForTesting = (version) async {
      started = true;
      return null;
    };
    Api.i = Api(FakeClient({
      'GET /api/version': (_) =>
          {'version': '1.2.2', 'allowOutdatedDesktopClients': true}
    }));
    await t.pumpWidget(const WfmApp());
    await settle(t);
    expect(started, isFalse);
    expect(find.text(l10n.updateNewerClientBody('1.2.2', '1.2.3')),
        findsOneWidget);
    expect(find.text(l10n.downloadUpdate), findsNothing);
    expect(find.text(l10n.checkAgain), findsOneWidget);
  });

  testWidgets('update page rechecks into the gate', (t) async {
    var ver = '9.9';
    installApi(extra: {
      'GET /api/version': (_) => {'version': ver}
    });
    await t.pumpWidget(const WfmApp());
    await settle(t);
    expect(find.byType(UpdatePage), findsOneWidget);
    expect(find.text(l10n.updateRequiredBody('9.9', '1.2.3')), findsOneWidget);
    ver = '1.2.3';
    await t.tap(find.widgetWithText(OutlinedButton, l10n.checkAgain));
    await settle(t, 20);
    expect(find.byType(UpdatePage), findsNothing);
  });

  testWidgets('update page surfaces recheck errors', (t) async {
    var boom = false;
    Api.i = Api(FakeClient({
      'GET /api/version': (_) =>
          boom ? http.Response('down', 500) : {'version': '9.9'}
    }));
    await t.pumpWidget(const WfmApp());
    await settle(t);
    expect(find.byType(UpdatePage), findsOneWidget);
    boom = true;
    await t.tap(find.widgetWithText(OutlinedButton, l10n.checkAgain));
    await settle(t);
    expect(find.byType(Notice), findsOneWidget);
  });

  testWidgets('the app boots into connect without a server', (t) async {
    SharedPreferences.setMockInitialValues({});
    installApi();
    await t.pumpWidget(const WfmApp());
    await settle(t);
    expect(find.byType(ConnectPage), findsOneWidget);
  });

  testWidgets('the app blocks on a version mismatch', (t) async {
    Api.i = Api(FakeClient({
      'GET /api/version': (_) => {'version': '9.9'}
    }))
      ..baseUrl = 'x';
    await t.pumpWidget(const WfmApp());
    await settle(t);
    expect(find.byType(UpdatePage), findsOneWidget);
  });

  testWidgets('web clients use the web allowance in the version gate',
      (t) async {
    isNativeAppForTesting = false;
    isDesktopForTesting = false;
    isMobileForTesting = false;
    Api.i = Api(FakeClient({
      'GET /api/version': (_) => {
            'version': '9.9',
            'allowOutdatedWebClients': false,
            'allowOutdatedDesktopClients': true,
            'allowOutdatedMobileClients': true,
          }
    }))
      ..baseUrl = 'http://test';
    await t.pumpWidget(const WfmApp());
    await settle(t);
    expect(find.byType(UpdatePage), findsOneWidget);

    installApi(extra: {
      'GET /api/version': (_) => {
            'version': '9.9',
            'allowOutdatedWebClients': true,
            'allowOutdatedDesktopClients': false,
            'allowOutdatedMobileClients': false,
          }
    })
      ..baseUrl = 'http://test';
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(const WfmApp());
    await settle(t, 20);
    expect(find.byType(UpdatePage), findsNothing);
  });

  testWidgets('the app boots past a mismatch when outdated clients are allowed',
      (t) async {
    installApi(extra: {
      'GET /api/version': (_) =>
          {'version': '9.9', 'allowOutdatedDesktopClients': true}
    });
    await t.pumpWidget(const WfmApp());
    await settle(t, 20);
    expect(find.byType(UpdatePage), findsNothing);
    expect(find.byType(ConnectPage), findsNothing);
  });

  test('serverKey and checkout paths derive from the server', () async {
    expect(serverKey('https://a.b:8443/x'), 'https_a_b_8443_x');
    final api = installApi()..baseUrl = 'https://a.b';
    expect((await checkoutDirFor(api, 'p9')).path,
        '${tmp.path}/checkouts/https_a_b/p9');
    expect((await craftDataDirFor(api, 'p9')).path,
        '${tmp.path}/craftdata/https_a_b/p9');
  });

  test('preloadProject fills the project checkout', () async {
    final api = installApi(extra: {
      'GET /api/projects/p1/manifest': (_) => [
            {
              'name': 'clip.mp4',
              'path': 'Raw/clip.mp4',
              'type': 'file',
              'rev': 'r1',
              'size': 4,
              'modified': 0,
            },
          ],
      'GET /api/projects/p1/download': (_) =>
          http.Response.bytes(utf8.encode('clip'), 200),
    })
      ..baseUrl = 'http://test';
    final progress = <String>[];
    await preloadProject(api, 'p1',
        onProgress: (done, total) => progress.add('$done/$total'));
    final f = File('${tmp.path}/checkouts/http_test/p1/Raw/clip.mp4');
    expect(f.readAsStringSync(), 'clip');
    expect(progress, ['1/1']);
    expect(preloadInProgress(api, 'p1'), isNull);
  });

  test('preloadProject refuses a locally open project', () async {
    final api = installApi()..baseUrl = 'http://test';
    final runner = CraftRunner(api);
    craftRunnerForTesting = runner;
    final checkout = Checkout(tmp);
    final engine = SyncEngine(api, 'p1', 'c1', checkout);
    runner.runs['filmcraft:p1'] = CraftRun(
        'filmcraft', 'p1', 'r1', _Proc(), engine, checkout, CraftLog('test'));
    expect(
        () => preloadProject(api, 'p1'), throwsA(isA<PreloadBusyException>()));
  });

  test('craftDir honors the seam, env and dev staging dir', () async {
    Directory('desktop/craft').createSync(recursive: true);
    craftDirForTesting = null;
    final dev = await craftDir();
    expect(dev!.path, endsWith('desktop/craft'));
    craftDirForTesting = '';
    expect(await craftDir(), isNull);
    craftDirForTesting = tmp.path;
    expect((await craftDir())!.path, tmp.path);
    expect(await craftBinary('wfm-webview'), '${tmp.path}/wfm-webview');
  });

  test('editorsInBrowser reads the preference', () async {
    expect(await editorsInBrowser(), isFalse);
    SharedPreferences.setMockInitialValues({'editorsExternal': true});
    expect(await editorsInBrowser(), isTrue);
    editorsInBrowserForTesting = false;
    expect(await editorsInBrowser(), isFalse);
  });

  test('openExternal hands api urls through handoff', () async {
    final api = installApi(extra: {
      'POST /api/handoff': (_) => {'t': 'tt'}
    })
      ..baseUrl = 'http://test';
    await openExternal('${api.baseUrl}/api/projects/p1/download?path=a');
    expect(lastRequest!.url.path, '/api/handoff');
    String? got;
    openExternalForTesting = (u) => got = u;
    await openExternal('https://elsewhere.example/x');
    expect(got, 'https://elsewhere.example/x');
  });

  Widget launcher(Future<void> Function(BuildContext) f) => testApp(Scaffold(
      body: Builder(
          builder: (ctx) => FilledButton(
              onPressed: () => unawaited(f(ctx)), child: const Text('go')))));

  Future<void> drainIo(WidgetTester t, [int n = 30]) async {
    for (var i = 0; i < n; i++) {
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 10)));
      await t.pump();
    }
  }

  Future<void> tapGo(WidgetTester t) async {
    await t.tap(find.text('go'));
    await drainIo(t);
    await settle(t);
  }

  testWidgets('openEditor routes scriptcraft to the webview helper', (t) async {
    final api = installApi(extra: {
      'POST /api/handoff': (_) => {'t': 'tt'}
    });
    File('${tmp.path}/wfm-webview').createSync();
    craftDirForTesting = tmp.path;
    String? exe;
    List<String>? args;
    spawnHelperForTesting = (e, a, env) async {
      exe = e;
      args = a;
    };
    await t.pumpWidget(launcher((ctx) => openEditor(
        ctx, api, '${api.baseUrl}/scriptcraft/wfm.html?project=p1',
        projectName: 'Short Film')));
    await tapGo(t);
    expect(exe, '${tmp.path}/wfm-webview');
    expect(args!.first, contains('/api/handoff?t=tt'));
    expect(args, containsAll(['--title', 'Short Film']));
  });

  test('openYouTubeEmbedWindow sends the app referer to the helper', () async {
    File('${tmp.path}/wfm-webview').createSync();
    craftDirForTesting = tmp.path;
    String? exe;
    List<String>? args;
    spawnHelperForTesting = (e, a, env) async {
      exe = e;
      args = a;
    };
    await openYouTubeEmbedWindow('videoabc', 'Robot film');
    expect(exe, '${tmp.path}/wfm-webview');
    expect(args, [
      youTubeEmbedUrl('videoabc'),
      '--title',
      'Robot film',
      '--referer',
      youTubeEmbedReferer,
    ]);
  });

  test('openYouTubeEmbedWindow falls back to the watch page', () async {
    craftDirForTesting = '';
    String? opened;
    openExternalForTesting = (url) => opened = url;
    await openYouTubeEmbedWindow('videoabc', 'Robot film');
    expect(opened, 'https://youtu.be/videoabc');
  });

  testWidgets('openEditor honors the browser preference', (t) async {
    final api = installApi(extra: {
      'POST /api/handoff': (_) => {'t': 'tt'}
    });
    File('${tmp.path}/wfm-webview').createSync();
    craftDirForTesting = tmp.path;
    editorsInBrowserForTesting = true;
    var spawned = false;
    spawnHelperForTesting = (e, a, env) async => spawned = true;
    await t.pumpWidget(launcher((ctx) =>
        openEditor(ctx, api, '${api.baseUrl}/deckcraft/wfm.html?project=p1')));
    await tapGo(t);
    expect(spawned, isFalse);
  });

  testWidgets('openEditor falls back to browser without the helper', (t) async {
    final api = installApi(extra: {
      'POST /api/handoff': (_) => {'t': 'tt'}
    });
    craftDirForTesting = tmp.path;
    var spawned = false;
    spawnHelperForTesting = (e, a, env) async => spawned = true;
    await t.pumpWidget(launcher((ctx) => openEditor(
        ctx, api, 'https://other.example/deckcraft/wfm.html?project=p1')));
    await tapGo(t);
    expect(spawned, isFalse);
  });

  testWidgets('filmcraft without a bundled binary falls back to hosted',
      (t) async {
    final api = installApi(extra: {
      'POST /api/handoff': (_) => {'t': 'tt'}
    });
    craftDirForTesting = '';
    var spawned = false;
    spawnHelperForTesting = (e, a, env) async => spawned = true;
    await t.pumpWidget(launcher((ctx) =>
        openEditor(ctx, api, '${api.baseUrl}/filmcraft/wfm.html?project=p1')));
    await tapGo(t);
    expect(spawned, isFalse);
  });

  testWidgets('filmcraft opens the native editor against a checkout',
      (t) async {
    final proc = _Proc();
    final api = installApi(extra: {
      'POST /api/projects/p1/locks': (_) => {'acquired': true},
      'GET /api/projects/p1/manifest': (_) => [
            {
              'name': 'project.fcproj',
              'path': 'project.fcproj',
              'type': 'file',
              'rev': 'r1',
              'size': 2,
              'modified': 0
            }
          ],
      'GET /api/projects/p1/download': (_) =>
          http.Response.bytes('{}'.codeUnits, 200),
    });
    File('${tmp.path}/wfm-filmcraft').createSync();
    craftDirForTesting = tmp.path;
    List<String>? spawned;
    craftRunnerForTesting =
        CraftRunner(api, spawn: (e, a, {workingDirectory, env}) async {
      spawned = [e, ...a];
      File(env!['WFM_READY_FILE']!).createSync(recursive: true);
      return proc;
    }, readyTimeout: const Duration(milliseconds: 20));
    await t.pumpWidget(launcher((ctx) =>
        openEditor(ctx, api, '${api.baseUrl}/filmcraft/wfm.html?project=p1')));
    await tapGo(t);
    for (var i = 0; i < 50 && spawned == null; i++) {
      await drainIo(t, 1);
    }
    expect(spawned, isNotNull);
    expect(spawned!.first, '${tmp.path}/wfm-filmcraft');
    expect(spawned![1], endsWith('project.fcproj'));
    expect(find.byType(AlertDialog), findsNothing);
    proc.done.complete(0);
    for (var i = 0;
        i < 50 && (craftRunnerForTesting?.runs.isNotEmpty ?? false);
        i++) {
      await drainIo(t, 1);
    }
    expect(craftRunnerForTesting!.runs, isEmpty);
  });

  testWidgets('filmcraft on iOS opens the embedded native editor', (t) async {
    final proc = _Proc();
    final api = installApi(extra: {
      'POST /api/projects/p1/locks': (_) => {'acquired': true},
      'POST /api/projects/p1/media-token': (_) => {'token': 'scoped'},
      'GET /api/projects/p1/manifest': (_) => [
            {
              'name': 'project.fcproj',
              'path': 'project.fcproj',
              'type': 'file',
              'rev': 'r1',
              'size': 2,
              'modified': 0
            }
          ],
      'GET /api/projects/p1/download': (_) =>
          http.Response.bytes('{}'.codeUnits, 200),
    });
    isMobileForTesting = true;
    isIosForTesting = true;
    Prefs.i.set('nativeFilmcraftIpadOS', true);
    String? exe;
    List<String>? args;
    Map<String, String>? seenEnv;
    embeddedFilmcraftSpawnForTesting = (e, a, {workingDirectory, env}) async {
      exe = e;
      args = a;
      seenEnv = env;
      File(env!['WFM_READY_FILE']!).createSync(recursive: true);
      return proc;
    };
    craftRunnerForTesting = CraftRunner(api,
        spawn: (e, a, {workingDirectory, env}) async =>
            throw StateError('embedded spawn must win'),
        readyTimeout: const Duration(milliseconds: 20));
    await t.pumpWidget(launcher((ctx) =>
        openEditor(ctx, api, '${api.baseUrl}/filmcraft/wfm.html?project=p1')));
    await tapGo(t);
    for (var i = 0; i < 50 && exe == null; i++) {
      await drainIo(t, 1);
    }
    expect(exe, 'embedded-filmcraft');
    expect(args![1], '--control');
    expect(seenEnv!['FILMCRAFT_REMOTE_URL'], api.baseUrl);
    expect(seenEnv!['FILMCRAFT_REMOTE_TOKEN'], 'scoped');
    expect(seenEnv!['FILMCRAFT_REMOTE_PROJECT'], 'p1');
    expect(find.byType(AlertDialog), findsNothing);
    proc.done.complete(0);
    for (var i = 0;
        i < 50 && (craftRunnerForTesting?.runs.isNotEmpty ?? false);
        i++) {
      await drainIo(t, 1);
    }
    expect(craftRunnerForTesting!.runs, isEmpty);
  });

  testWidgets('filmcraft open waits for a running preload', (t) async {
    final preload = Completer<void>();
    final proc = _Proc();
    final api = installApi(extra: {
      'POST /api/projects/p1/locks': (_) => {'acquired': true},
      'GET /api/projects/p1/manifest': (_) => [
            {
              'name': 'project.fcproj',
              'path': 'project.fcproj',
              'type': 'file',
              'rev': 'r1',
              'size': 2,
              'modified': 0,
            },
          ],
      'GET /api/projects/p1/download': (_) =>
          http.Response.bytes('{}'.codeUnits, 200),
    })
      ..baseUrl = 'http://test';
    installPreloadForTesting(api, 'p1', preload.future);
    File('${tmp.path}/wfm-filmcraft').createSync();
    craftDirForTesting = tmp.path;
    List<String>? spawned;
    craftRunnerForTesting =
        CraftRunner(api, spawn: (e, a, {workingDirectory, env}) async {
      spawned = [e, ...a];
      File(env!['WFM_READY_FILE']!).createSync(recursive: true);
      return proc;
    }, readyTimeout: const Duration(milliseconds: 20));
    await t.pumpWidget(launcher((ctx) =>
        openEditor(ctx, api, '${api.baseUrl}/filmcraft/wfm.html?project=p1')));
    await t.tap(find.text('go'));
    for (var i = 0;
        i < 50 && find.textContaining('waiting for preload').evaluate().isEmpty;
        i++) {
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 10)));
      await t.pump();
    }
    expect(find.textContaining('waiting for preload'), findsOneWidget);
    preload.complete();
    for (var i = 0; i < 50 && spawned == null; i++) {
      await drainIo(t, 1);
    }
    expect(spawned, isNotNull);
    await drainIo(t);
    expect(find.byType(AlertDialog), findsNothing);
    for (var i = 0;
        i < 50 && (craftRunnerForTesting?.runs.isEmpty ?? true);
        i++) {
      await drainIo(t, 1);
    }
    proc.done.complete(0);
    for (var i = 0;
        i < 50 && (craftRunnerForTesting?.runs.isNotEmpty ?? false);
        i++) {
      await drainIo(t, 1);
    }
  });

  testWidgets('filmcraft open continues when a running preload fails',
      (t) async {
    final preload = Completer<void>();
    final proc = _Proc();
    final api = installApi(extra: {
      'POST /api/projects/p1/locks': (_) => {'acquired': true},
      'GET /api/projects/p1/manifest': (_) => [
            {
              'name': 'project.fcproj',
              'path': 'project.fcproj',
              'type': 'file',
              'rev': 'r1',
              'size': 2,
              'modified': 0,
            },
          ],
      'GET /api/projects/p1/download': (_) =>
          http.Response.bytes('{}'.codeUnits, 200),
    })
      ..baseUrl = 'http://test';
    installPreloadForTesting(api, 'p1', preload.future);
    File('${tmp.path}/wfm-filmcraft').createSync();
    craftDirForTesting = tmp.path;
    List<String>? spawned;
    craftRunnerForTesting =
        CraftRunner(api, spawn: (e, a, {workingDirectory, env}) async {
      spawned = [e, ...a];
      File(env!['WFM_READY_FILE']!).createSync(recursive: true);
      return proc;
    }, readyTimeout: const Duration(milliseconds: 20));
    await t.pumpWidget(launcher((ctx) =>
        openEditor(ctx, api, '${api.baseUrl}/filmcraft/wfm.html?project=p1')));
    await t.tap(find.text('go'));
    for (var i = 0;
        i < 50 && find.textContaining('waiting for preload').evaluate().isEmpty;
        i++) {
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 10)));
      await t.pump();
    }
    expect(find.textContaining('waiting for preload'), findsOneWidget);
    preload.completeError(ApiException(500, 'down'));
    for (var i = 0; i < 50 && spawned == null; i++) {
      await drainIo(t, 1);
    }
    expect(spawned, isNotNull);
    for (var i = 0;
        i < 50 && (craftRunnerForTesting?.runs.isEmpty ?? true);
        i++) {
      await drainIo(t, 1);
    }
    proc.done.complete(0);
    for (var i = 0;
        i < 50 && (craftRunnerForTesting?.runs.isNotEmpty ?? false);
        i++) {
      await drainIo(t, 1);
    }
  });

  testWidgets('filmcraft lock take-over asks the user first', (t) async {
    var calls = 0;
    final proc = _Proc();
    final api = installApi(extra: {
      'POST /api/projects/p1/locks': (_) {
        calls++;
        return calls == 1
            ? http.Response(
                '{"acquired":false,"lock":{"holder":"ada","label":"","expiresAt":0}}',
                409)
            : {'acquired': true};
      },
      'GET /api/projects/p1/manifest': (_) => [],
    });
    File('${tmp.path}/wfm-filmcraft').createSync();
    craftDirForTesting = tmp.path;
    craftRunnerForTesting =
        CraftRunner(api, spawn: (e, a, {workingDirectory, env}) async {
      File(env!['WFM_READY_FILE']!).createSync(recursive: true);
      return proc;
    }, readyTimeout: const Duration(milliseconds: 20));
    await t.pumpWidget(launcher((ctx) =>
        openEditor(ctx, api, '${api.baseUrl}/filmcraft/wfm.html?project=p1')));
    await t.tap(find.text('go'));
    for (var i = 0;
        i < 50 && find.text(l10n.editLockHeld('ada')).evaluate().isEmpty;
        i++) {
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 10)));
      await t.pump();
    }
    expect(find.text(l10n.editLockHeld('ada')), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, l10n.confirm));
    await drainIo(t);
    expect(calls, 2);
    proc.done.complete(0);
    for (var i = 0;
        i < 50 && (craftRunnerForTesting?.runs.isNotEmpty ?? false);
        i++) {
      await drainIo(t, 1);
    }
  });

  testWidgets('filmcraft open failures show the reason in the log dialog',
      (t) async {
    final proc = _Proc();
    final api = installApi(extra: {
      'POST /api/projects/p1/locks': (_) => {'acquired': true},
      'GET /api/projects/p1/manifest': (_) => [],
    });
    File('${tmp.path}/wfm-filmcraft').createSync();
    craftDirForTesting = tmp.path;
    craftRunnerForTesting =
        CraftRunner(api, spawn: (e, a, {workingDirectory, env}) async {
      File(env!['WFM_READY_FILE']!).createSync(recursive: true);
      return proc;
    }, readyTimeout: const Duration(milliseconds: 20));
    await t.pumpWidget(launcher((ctx) =>
        openEditor(ctx, api, '${api.baseUrl}/filmcraft/wfm.html?project=p1')));
    await tapGo(t);
    await t.tap(find.text('go'));
    await drainIo(t);
    expect(find.text(l10n.editAlreadyOpen), findsOneWidget);
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
    expect(find.textContaining('refused: filmcraft:p1 is already open'),
        findsOneWidget);
    await t.tap(find.widgetWithText(TextButton, l10n.copy));
    await t.tap(find.widgetWithText(FilledButton, l10n.close));
    await drainIo(t);
    expect(find.byType(AlertDialog), findsNothing);
    proc.done.complete(0);
    for (var i = 0;
        i < 50 && (craftRunnerForTesting?.runs.isNotEmpty ?? false);
        i++) {
      await drainIo(t, 1);
    }
  });

  testWidgets('filmcraft declined take-over snacks', (t) async {
    final api = installApi(extra: {
      'POST /api/projects/p1/locks': (_) => http.Response(
          '{"acquired":false,"lock":{"holder":"ada","label":"","expiresAt":0}}',
          409),
    });
    File('${tmp.path}/wfm-filmcraft').createSync();
    craftDirForTesting = tmp.path;
    craftRunnerForTesting =
        CraftRunner(api, spawn: (e, a, {workingDirectory, env}) async {
      File(env!['WFM_READY_FILE']!).createSync(recursive: true);
      return _Proc();
    }, readyTimeout: const Duration(milliseconds: 20));
    await t.pumpWidget(launcher((ctx) =>
        openEditor(ctx, api, '${api.baseUrl}/filmcraft/wfm.html?project=p1')));
    await t.tap(find.text('go'));
    for (var i = 0;
        i < 50 &&
            find.widgetWithText(FilledButton, l10n.confirm).evaluate().isEmpty;
        i++) {
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 10)));
      await t.pump();
    }
    await t.tap(find.widgetWithText(TextButton, l10n.cancel));
    await drainIo(t);
    expect(find.text(l10n.editDeclined), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, l10n.close));
    await drainIo(t);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('filmcraft spawn failure keeps the log dialog open', (t) async {
    final api = installApi(extra: {
      'POST /api/projects/p1/locks': (_) => {'acquired': true},
      'GET /api/projects/p1/manifest': (_) => [],
    });
    File('${tmp.path}/wfm-filmcraft').createSync();
    craftDirForTesting = tmp.path;
    craftRunnerForTesting = CraftRunner(api,
        spawn: (e, a, {workingDirectory, env}) async =>
            throw StateError('dead binary'),
        readyTimeout: const Duration(milliseconds: 20));
    await t.pumpWidget(launcher((ctx) =>
        openEditor(ctx, api, '${api.baseUrl}/filmcraft/wfm.html?project=p1')));
    await tapGo(t);
    expect(find.text('Bad state: dead binary'), findsOneWidget);
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
    expect(find.textContaining('open failed: Bad state'), findsWidgets);
    expect(find.textContaining('run.log'), findsWidgets);
    expect(find.byType(Notice), findsNothing);
    await t.tap(find.widgetWithText(FilledButton, l10n.close));
    await drainIo(t);
    await settle(t);
    expect(find.byType(AlertDialog), findsNothing);
  });

  test('spawnHelper starts a detached process', () async {
    await spawnHelper('/bin/true', [], {});
  });

  test('mediaPlayer builds a native player', () {
    expect(mediaPlayer('http://m/x.mp4', audio: false, openLabel: 'Open'),
        isA<NativeMediaPlayer>());
  });

  testWidgets('titlebar buttons drive the window controls', (t) async {
    final calls = <String>[];
    windowIsMaximizedForTesting = () async => true;
    windowMinimizeForTesting = () async => calls.add('min');
    windowToggleMaximizeForTesting = () async {
      calls.add('max');
      return false;
    };
    windowCloseForTesting = () async => calls.add('close');
    addTearDown(() {
      windowIsMaximizedForTesting = null;
      windowMinimizeForTesting = null;
      windowToggleMaximizeForTesting = null;
      windowCloseForTesting = null;
    });
    await t.pumpWidget(testApp(Scaffold(body: nativeTitleBar())));
    await settle(t);
    final gesture = await t.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);
    await gesture.moveTo(t.getCenter(find.byKey(const Key('titlebar-zoom'))));
    await t.pump();
    expect(find.byIcon(Icons.filter_none), findsOneWidget);
    await t.tap(find.byKey(const Key('titlebar-min')));
    await t.tap(find.byKey(const Key('titlebar-zoom')));
    await t.tap(find.byKey(const Key('titlebar-close')));
    await t.pump();
    expect(calls, ['min', 'max', 'close']);
    expect(find.byIcon(Icons.add), findsOneWidget);
    await gesture.moveTo(const Offset(400, 200));
    await t.pump();
    expect(find.byIcon(Icons.add), findsNothing);
  });

  testWidgets('titlebar hides while the window is fullscreen', (t) async {
    windowIsMaximizedForTesting = () async => false;
    windowIsFullScreenForTesting = () async => false;
    addTearDown(() {
      windowIsMaximizedForTesting = null;
      windowIsFullScreenForTesting = null;
    });
    await t.pumpWidget(testApp(Scaffold(body: nativeTitleBar())));
    await settle(t);
    expect(find.byKey(const Key('titlebar-min')), findsOneWidget);
    final listener = windowManager.listeners.last;
    listener.onWindowEnterFullScreen();
    await settle(t);
    expect(find.byKey(const Key('titlebar-min')), findsNothing);
    listener.onWindowLeaveFullScreen();
    await settle(t);
    expect(find.byKey(const Key('titlebar-min')), findsOneWidget);
  });

  testWidgets('titlebar starts hidden in a fullscreen window', (t) async {
    windowIsFullScreenForTesting = () async => true;
    addTearDown(() => windowIsFullScreenForTesting = null);
    await t.pumpWidget(testApp(Scaffold(body: nativeTitleBar())));
    await settle(t);
    expect(find.byKey(const Key('titlebar-min')), findsNothing);
    await t.pumpWidget(const SizedBox.shrink());
  });

  test('window controls fall through to the plugin', () {
    expectLater(windowIsMaximized(), throwsA(anything));
    expectLater(windowMinimize(), throwsA(anything));
    expectLater(windowToggleMaximize(), throwsA(anything));
    expectLater(windowClose(), throwsA(anything));
    expectLater(windowIsFullScreen(), throwsA(anything));
    expectLater(initNativeWindow(), completes);
  });

  test('runnerFor builds and caches a real runner', () {
    final api = installApi();
    expect(runnerFor(api), same(runnerFor(api)));
  });

  testWidgets('filmcraft lock loss snacks a warning', (t) async {
    final proc = _Proc();
    final api = installApi(extra: {
      'POST /api/projects/p1/locks': (_) => {'acquired': true},
      'GET /api/projects/p1/manifest': (_) => [],
      'POST /api/projects/p1/locks/heartbeat': (_) =>
          http.Response('{"error":"lost"}', 409),
    });
    File('${tmp.path}/wfm-filmcraft').createSync();
    craftDirForTesting = tmp.path;
    craftRunnerForTesting = CraftRunner(api,
        spawn: (e, a, {workingDirectory, env}) async {
      File(env!['WFM_READY_FILE']!).createSync(recursive: true);
      return proc;
    },
        beatInterval: const Duration(milliseconds: 15),
        readyTimeout: const Duration(milliseconds: 20));
    await t.pumpWidget(launcher((ctx) =>
        openEditor(ctx, api, '${api.baseUrl}/filmcraft/wfm.html?project=p1')));
    await tapGo(t);
    for (var i = 0;
        i < 50 && find.text(l10n.editLockLost).evaluate().isEmpty;
        i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(find.text(l10n.editLockLost), findsWidgets);
    proc.done.complete(0);
    for (var i = 0;
        i < 50 && (craftRunnerForTesting?.runs.isNotEmpty ?? false);
        i++) {
      await drainIo(t, 1);
    }
  });

  testWidgets('filmcraft lock loss after close falls back to nav context',
      (t) async {
    final proc = _Proc();
    final api = installApi(extra: {
      'POST /api/projects/p1/locks': (_) => {'acquired': true},
      'GET /api/projects/p1/manifest': (_) => [],
      'POST /api/projects/p1/locks/heartbeat': (_) =>
          http.Response('{"error":"lost"}', 409),
    });
    File('${tmp.path}/wfm-filmcraft').createSync();
    craftDirForTesting = tmp.path;
    craftRunnerForTesting = CraftRunner(api,
        spawn: (e, a, {workingDirectory, env}) async {
      File(env!['WFM_READY_FILE']!).createSync(recursive: true);
      return proc;
    },
        beatInterval: const Duration(milliseconds: 15),
        readyTimeout: const Duration(milliseconds: 20));
    await t.pumpWidget(launcher((ctx) =>
        openEditor(ctx, api, '${api.baseUrl}/filmcraft/wfm.html?project=p1')));
    await tapGo(t);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(milliseconds: 100));
    proc.done.complete(0);
    for (var i = 0;
        i < 50 && (craftRunnerForTesting?.runs.isNotEmpty ?? false);
        i++) {
      await drainIo(t, 1);
    }
  });

  testWidgets('filmcraft launch dialog closes when the editor exits',
      (t) async {
    final proc = _Proc();
    final api = installApi(extra: {
      'POST /api/projects/p1/locks': (_) => {'acquired': true},
      'DELETE /api/projects/p1/locks': (_) => {'ok': true},
      'GET /api/projects/p1/manifest': (_) => [],
    });
    File('${tmp.path}/wfm-filmcraft').createSync();
    craftDirForTesting = tmp.path;
    craftRunnerForTesting =
        CraftRunner(api, spawn: (e, a, {workingDirectory, env}) async {
      proc.done.complete(1);
      return proc;
    }, readyTimeout: const Duration(seconds: 30));
    await t.pumpWidget(launcher((ctx) =>
        openEditor(ctx, api, '${api.baseUrl}/filmcraft/wfm.html?project=p1')));
    await tapGo(t);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('go'), findsOneWidget);
  });

  testWidgets('filmcraft unknown open failure reports missing', (t) async {
    final api = installApi(extra: {
      'POST /api/projects/p1/locks': (_) => {'acquired': true},
      'GET /api/projects/p1/manifest': (_) => [],
    });
    File('${tmp.path}/wfm-filmcraft').createSync();
    craftDirForTesting = tmp.path;
    craftRunnerForTesting = CraftRunner(api,
        spawn: (e, a, {workingDirectory, env}) async =>
            throw CraftOpenException('gone'),
        readyTimeout: const Duration(milliseconds: 20));
    await t.pumpWidget(launcher((ctx) =>
        openEditor(ctx, api, '${api.baseUrl}/filmcraft/wfm.html?project=p1')));
    await tapGo(t);
    expect(find.text(l10n.editMissing), findsOneWidget);
  });

  testWidgets('gate error retries and offers change server', (t) async {
    Api.i = Api(FakeClient({
      'GET /api/setup': (_) => http.Response('{"error":"down"}', 500),
    }));
    await t.pumpWidget(const WfmApp());
    await settle(t);
    expect(find.byType(GateError), findsWidgets);
    await t.tap(find.widgetWithText(FilledButton, l10n.retry).last);
    await settle(t);
    expect(find.byType(GateError), findsWidgets);
    await t.tap(find.widgetWithText(TextButton, l10n.changeServer).last);
    await settle(t);
    expect(find.byType(ConnectPage), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getString('server'), isNull);
  });

  testWidgets('login page offers a server switch on native', (t) async {
    Api.i = Api(FakeClient({
      'GET /api/setup': (_) => {'needsSetup': false},
      'GET /api/me': (_) => http.Response('{"error":"x"}', 401),
    }));
    await t.pumpWidget(const WfmApp());
    await settle(t);
    expect(find.byType(LoginPage), findsOneWidget);
    await t.tap(find.byIcon(Icons.dns_outlined));
    await settle(t);
    expect(find.byType(ConnectPage), findsOneWidget);
  });
}
