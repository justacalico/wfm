import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'dart:typed_data';

import 'package:wfm/api.dart';
import 'package:wfm/logs.dart';
import 'package:wfm/main.dart';
import 'package:wfm/platform.dart';
import 'package:wfm/prefs.dart';
import 'package:wfm/privacy.dart';
import 'package:wfm/progress.dart';
import 'package:wfm/sessions.dart';
import 'package:wfm/settings.dart';
import 'package:wfm/version_check.dart';

import 'helpers.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'server': 'http://test'});
    openExternalForTesting = null;
    openEditorForTesting = null;
    pickFilesForTesting = null;
    UpdateChecker.factoryForTesting = null;
  });

  Future<void> pumpApp(WidgetTester t) async {
    await t.pumpWidget(const WfmApp());
    await settle(t);
  }

  Future<void> goSettings(WidgetTester t) async {
    await pumpApp(t);
    await t.tap(find.widgetWithText(ListTile, 'Settings').first);
    await settle(t);
  }

  Future<void> scrollTo(WidgetTester t, Finder f) => t.scrollUntilVisible(
        f,
        300,
        scrollable: find
            .descendant(
              of: find.byType(SettingsPage),
              matching: find.byType(Scrollable),
            )
            .first,
      );

  testWidgets('avatar upload picks a file and refreshes the user', (t) async {
    final withAvatar = {...userJson, 'avatar': 'avatars/u1/x.png'};
    installApi(
      extra: {
        'GET /api/me': (_) => {'csrf': 'tok', 'user': withAvatar},
        'PUT /api/me/avatar': (_) => {'ok': true, 'avatar': 'avatars/u1/x.png'},
      },
    );
    pickFilesForTesting = () async => [
          PickedFile('me.png', Uint8List.fromList(const [137, 80, 78, 71])),
        ];
    await goSettings(t);
    expect(find.byType(CircleAvatar), findsWidgets);
    await t.tap(find.byTooltip('Photo options'));
    await settle(t);
    await t.tap(find.text('Change photo').last);
    await settle(t);
    expect(Api.i.user!.avatar, 'avatars/u1/x.png');
  });

  testWidgets('avatar upload errors snack and cancelled picks do nothing', (
    t,
  ) async {
    installApi(
      extra: {
        'PUT /api/me/avatar': (_) => http.Response('{"error":"nope"}', 500),
      },
    );
    pickFilesForTesting = () async => [PickedFile('me.png', Uint8List(4))];
    await goSettings(t);
    await t.tap(find.byTooltip('Photo options'));
    await settle(t);
    await t.tap(find.text('Change photo').last);
    await settle(t);
    expect(find.byType(Notice), findsWidgets);
    pickFilesForTesting = () async => [];
    await t.tap(find.byTooltip('Photo options'));
    await settle(t);
    await t.tap(find.text('Change photo').last);
    await settle(t);
  });

  testWidgets('avatar can be cleared and returns to initials', (t) async {
    final withAvatar = {...userJson, 'avatar': 'avatars/u1/x.png'};
    var cleared = false;
    installApi(
      extra: {
        'GET /api/me': (_) => {
              'csrf': 'tok',
              'user': cleared ? userJson : withAvatar,
            },
        'DELETE /api/me/avatar': (_) {
          cleared = true;
          return {'ok': true};
        },
      },
    );
    await goSettings(t);
    expect(Api.i.user!.hasAvatar, isTrue);
    await t.tap(find.byTooltip('Photo options'));
    await settle(t);
    await t.tap(find.text('Remove photo'));
    await settle(t);
    expect(cleared, isTrue);
    expect(Api.i.user!.hasAvatar, isFalse);
    await t.tap(find.byTooltip('Photo options'));
    await settle(t);
    expect(find.text('Remove photo'), findsNothing);
    await t.tapAt(const Offset(8, 8));
    await settle(t);
  });

  testWidgets('avatar clear errors snack', (t) async {
    final withAvatar = {...userJson, 'avatar': 'avatars/u1/x.png'};
    installApi(
      extra: {
        'GET /api/me': (_) => {'csrf': 'tok', 'user': withAvatar},
        'DELETE /api/me/avatar': (_) => http.Response('{"error":"nope"}', 500),
      },
    );
    await goSettings(t);
    await t.tap(find.byTooltip('Photo options'));
    await settle(t);
    await t.tap(find.text('Remove photo'));
    await settle(t);
    expect(find.byType(Notice), findsWidgets);
  });

  testWidgets('shows user line, language and theme pickers', (t) async {
    installApi(extra: {'GET *': (_) => []});
    await goSettings(t);
    expect(find.textContaining('ada'), findsWidgets);
    expect(find.byType(DropdownButtonFormField<Locale?>), findsOneWidget);
    expect(find.byType(DropdownButtonFormField<AppTheme>), findsOneWidget);
    await t.ensureVisible(find.byType(DropdownButtonFormField<AppTheme>));
    await settle(t);
    await t.tap(find.byType(DropdownButtonFormField<AppTheme>));
    await settle(t);
    await t.tap(find.text('Dark').last);
    await settle(t);
    final p = await SharedPreferences.getInstance();
    expect(p.getInt('theme'), AppTheme.dark.index);
  });

  testWidgets('upload chunk size persists to prefs', (t) async {
    installApi(extra: {'GET *': (_) => []});
    await goSettings(t);
    await t.ensureVisible(find.byType(DropdownButtonFormField<int>));
    await settle(t);
    await t.tap(find.byType(DropdownButtonFormField<int>));
    await settle(t);
    await t.tap(find.text('16 MB').last);
    await settle(t);
    expect(Api.i.chunkSize, 16 * 1048576);
    final p = await SharedPreferences.getInstance();
    expect(p.getInt('chunkMb'), 16);
  });

  testWidgets('owner sets a custom chunk size and it persists', (t) async {
    installApi(extra: {'GET *': (_) => []});
    await goSettings(t);
    await t.ensureVisible(find.byType(DropdownButtonFormField<int>));
    await settle(t);
    await t.tap(find.byType(DropdownButtonFormField<int>));
    await settle(t);
    await t.tap(find.text('Custom…').last);
    await settle(t);
    final field = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    await t.enterText(field, '96');
    await settle(t);
    await t.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Save'),
      ),
    );
    await settle(t);
    expect(Api.i.chunkSize, 96 * 1048576);
    final p = await SharedPreferences.getInstance();
    expect(p.getInt('chunkMb'), 96);
    expect(find.text('96 MB'), findsOneWidget);
    await t.tap(find.byType(DropdownButtonFormField<int>));
    await settle(t);
    expect(find.text('96 MB'), findsWidgets);
    expect(find.text('100 MB'), findsWidgets);
  });

  testWidgets('custom chunk size can submit by keyboard and cancel', (t) async {
    installApi(extra: {'GET *': (_) => []});
    await goSettings(t);
    await t.ensureVisible(find.byType(DropdownButtonFormField<int>));
    await settle(t);
    await t.tap(find.byType(DropdownButtonFormField<int>));
    await settle(t);
    await t.tap(find.text('Custom…').last);
    await settle(t);
    final field = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    await t.enterText(field, '0');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await settle(t);
    expect(find.byType(AlertDialog), findsOneWidget);
    await t.enterText(field, '250');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await settle(t);
    expect(Api.i.chunkSize, 250 * 1048576);
    await t.tap(find.byType(DropdownButtonFormField<int>));
    await settle(t);
    await t.tap(find.text('Custom…').last);
    await settle(t);
    await t.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Cancel'),
      ),
    );
    await settle(t);
    expect(find.text('250 MB'), findsOneWidget);
  });

  testWidgets('owner configures proxy jobs and policy', (t) async {
    final bodies = <String>[];
    installApi(
      extra: {
        'GET *': (_) => [],
        'PUT /api/settings': (req) {
          bodies.add(req.body);
          return {'ok': true};
        },
      },
    );
    await goSettings(t);
    final jobs = find.widgetWithText(
      DropdownButtonFormField<int>,
      'Proxy jobs at once',
    );
    await scrollTo(t, jobs);
    await settle(t);
    await t.tap(jobs);
    await settle(t);
    await t.tap(find.text('4').last);
    await settle(t);
    expect(bodies.single, contains('"proxyJobs":4'));
    final policy = find.widgetWithText(
      DropdownButtonFormField<String>,
      'Playback media',
    );
    await scrollTo(t, policy);
    await settle(t);
    await t.tap(policy);
    await settle(t);
    await t.tap(find.text('Force proxy').last);
    await settle(t);
    expect(bodies.last, contains('"proxyPolicy":"proxy"'));
  });

  testWidgets('proxy settings errors snack', (t) async {
    installApi(
      extra: {
        'GET *': (_) => [],
        'PUT /api/settings': (_) => http.Response('{"error":"x"}', 500),
      },
    );
    await goSettings(t);
    final jobs = find.widgetWithText(
      DropdownButtonFormField<int>,
      'Proxy jobs at once',
    );
    await scrollTo(t, jobs);
    await settle(t);
    await t.tap(jobs);
    await settle(t);
    await t.tap(find.text('8').last);
    await settle(t);
    expect(find.byType(Notice), findsWidgets);
    final policy = find.widgetWithText(
      DropdownButtonFormField<String>,
      'Playback media',
    );
    await scrollTo(t, policy);
    await settle(t);
    await t.tap(policy);
    await settle(t);
    await t.tap(find.text('Force raw').last);
    await settle(t);
    expect(find.byType(Notice), findsWidgets);
  });

  testWidgets('students get presets only, no custom chunk size', (t) async {
    installApi(
      extra: {
        'GET *': (_) => [],
        'GET /api/me': (_) => {
              'csrf': 'tok',
              'user': {...userJson, 'role': 'student'},
            },
      },
    );
    await goSettings(t);
    await t.ensureVisible(find.byType(DropdownButtonFormField<int>));
    await settle(t);
    await t.tap(find.byType(DropdownButtonFormField<int>));
    await settle(t);
    expect(find.text('Custom…'), findsNothing);
    expect(find.text('100 MB'), findsWidgets);
  });

  testWidgets('narrow settings uses popup theme and inline password', (
    t,
  ) async {
    installApi(extra: {'GET *': (_) => []});
    t.view.physicalSize = const Size(400, 800);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await pumpApp(t);
    await t.tap(find.byIcon(Icons.menu));
    await settle(t);
    await t.tap(find.widgetWithText(ListTile, 'Settings').last);
    await settle(t);
    expect(find.byType(DropdownButtonFormField<AppTheme>), findsNothing);
    expect(find.byType(PopupMenuButton<AppTheme>), findsOneWidget);
    expect(find.text('Change password'), findsOneWidget);
    await t.tap(find.byType(PopupMenuButton<AppTheme>));
    await settle(t);
    await t.tap(find.text('Light').last);
    await settle(t);
    final p = await SharedPreferences.getInstance();
    expect(p.getInt('theme'), AppTheme.light.index);
  });

  testWidgets('streamer mode switch persists and redacts the profile', (
    t,
  ) async {
    final bodies = <String>[];
    installApi(
      extra: {
        'GET /api/me/preferences': (_) => {'streamerMode': false},
        'PUT /api/me/preferences': (req) {
          bodies.add(req.body);
          return {'ok': true};
        },
        'GET *': (_) => [],
      },
    );
    await t.binding.setSurfaceSize(const Size(1000, 1100));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await goSettings(t);
    final tile = find.widgetWithText(SwitchListTile, 'Streamer mode');
    await scrollTo(t, tile);
    expect(t.widget<SwitchListTile>(tile).value, isFalse);
    await t.tap(tile);
    await settle(t);
    expect(t.widget<SwitchListTile>(tile).value, isTrue);
    expect(
      bodies.map((b) => jsonDecode(b)).any((b) => b['streamerMode'] == true),
      isTrue,
    );
    expect(find.text('Ada Lovelace'), findsNothing);
    expect(find.textContaining('@ada'), findsNothing);
    expect(find.textContaining('S42'), findsNothing);
    expect(find.textContaining('User '), findsWidgets);

    await t.tap(tile);
    await settle(t);
    expect(Privacy.enabled, isFalse);
    expect(find.text('Ada Lovelace'), findsOneWidget);
    expect(
      bodies.map((b) => jsonDecode(b)).any((b) => b['streamerMode'] == false),
      isTrue,
    );
  });

  testWidgets('streamer mode is available to a student', (t) async {
    final student = {...userJson, 'role': 'student', 'createdBy': 't1'};
    installApi(
      extra: {
        'GET /api/me': (_) => {'csrf': 'tok', 'user': student},
        'GET /api/roles': (_) => {'creatable': <String>[]},
        'GET *': (_) => [],
      },
    );
    Api.i.user = User.fromJson(student);
    Api.i.caps = Caps.fromJson({'creatable': <String>[]});
    await goSettings(t);
    await scrollTo(t, find.widgetWithText(SwitchListTile, 'Streamer mode'));
    expect(
      find.widgetWithText(SwitchListTile, 'Streamer mode'),
      findsOneWidget,
    );
  });

  testWidgets('streamer mode hides session addresses and agents', (t) async {
    installApi(
      extra: {
        'GET /api/sessions': (_) => [
              {
                'id': 'a1',
                'ip': '10.0.0.2',
                'ua': 'Agent/1.0',
                'createdAt': 100,
                'expiresAt': 999,
                'lastSeen': 0,
                'current': true,
              },
            ],
      },
    );
    Privacy.enabled = true;
    await t.pumpWidget(testApp(const SessionsPage()));
    await settle(t);
    expect(find.textContaining('10.0.0.2'), findsNothing);
    expect(find.textContaining('Agent/1.0'), findsNothing);
    expect(find.textContaining('Device '), findsOneWidget);
    expect(find.textContaining('Hidden text'), findsOneWidget);
    Privacy.enabled = false;
  });

  testWidgets('lists sessions and revokes them', (t) async {
    String? deleted;
    installApi(
      extra: {
        'GET /api/sessions': (_) => [
              {
                'id': 'a1',
                'ip': '10.0.0.2',
                'ua': 'Agent/1.0',
                'createdAt': 100,
                'expiresAt': 999,
                'lastSeen': 0,
                'current': true,
              },
              {
                'id': 'b2',
                'ip': '10.0.0.9',
                'ua': 'Agent/2.0',
                'createdAt': 100,
                'expiresAt': 999,
                'lastSeen': 200,
                'current': false,
              },
            ],
        'DELETE /api/sessions/b2': (_) {
          deleted = 'b2';
          return {};
        },
        'GET *': (_) => [],
      },
    );
    await goSettings(t);
    await t.tap(find.text('Sessions'));
    await settle(t);
    expect(find.textContaining('This session'), findsOneWidget);
    expect(find.text('Revoke'), findsOneWidget);
    await t.tap(find.text('Revoke'));
    await settle(t);
    await t.tap(find.text('Cancel'));
    await settle(t);
    expect(find.textContaining('10.0.0.9'), findsOneWidget);
    await t.tap(find.text('Revoke'));
    await settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'Confirm'));
    await settle(t);
    expect(deleted, 'b2');
    expect(find.textContaining('10.0.0.9'), findsNothing);
  });

  testWidgets('session revoke error keeps the row', (t) async {
    installApi(
      extra: {
        'GET /api/sessions': (_) => [
              {
                'id': 'b2',
                'ip': '10.0.0.9',
                'ua': 'Agent/2.0',
                'createdAt': 100,
                'expiresAt': 999,
                'lastSeen': 200,
                'current': false,
              },
            ],
        'DELETE /api/sessions/b2': (_) =>
            http.Response('{"error":"nope"}', 500),
        'GET *': (_) => [],
      },
    );
    await goSettings(t);
    await t.tap(find.text('Sessions'));
    await settle(t);
    await t.tap(find.text('Revoke'));
    await settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'Confirm'));
    await settle(t);
    expect(find.textContaining('10.0.0.9'), findsOneWidget);
    expect(find.byType(Notice), findsOneWidget);
  });

  testWidgets('sessions page shows error and retries', (t) async {
    var calls = 0;
    installApi(
      extra: {
        'GET /api/sessions': (_) {
          calls++;
          return calls == 1
              ? http.Response('{"error":"down"}', 500)
              : [
                  {
                    'id': 'a1',
                    'ip': '10.0.0.2',
                    'ua': 'Agent/1.0',
                    'createdAt': 100,
                    'expiresAt': 999,
                    'lastSeen': 0,
                    'current': true,
                  },
                ];
        },
        'GET *': (_) => [],
      },
    );
    await goSettings(t);
    await t.tap(find.text('Sessions'));
    await settle(t);
    expect(find.textContaining('down'), findsOneWidget);
    await t.tap(find.text('Retry'));
    await settle(t);
    expect(find.textContaining('Agent/1.0'), findsOneWidget);
  });

  testWidgets('sessions page empty state', (t) async {
    installApi(extra: {'GET /api/sessions': (_) => [], 'GET *': (_) => []});
    await goSettings(t);
    await t.tap(find.text('Sessions'));
    await settle(t);
    expect(find.text('No sessions yet.'), findsOneWidget);
  });

  testWidgets('owner sees and saves trusted proxies', (t) async {
    String? saved;
    var backupSaveCount = 0;
    installApi(
      extra: {
        'PUT /api/settings': (req) {
          saved = req.body;
          if (jsonDecode(req.body)['backupCount'] != null &&
              ++backupSaveCount == 2) {
            return http.Response('{"error":"save failed"}', 500);
          }
          return {'ok': true};
        },
        'GET *': (_) => [],
      },
    );
    t.view.physicalSize = const Size(800, 1500);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await goSettings(t);
    await scrollTo(t, find.text('Trusted proxies'));
    expect(find.text('Trusted proxies'), findsOneWidget);
    await t.enterText(find.byType(TextField).last, '192.168.1.1, 10.0.0.0/8');
    await scrollTo(t, find.text('Save'));
    await t.tap(find.text('Save'));
    await settle(t);
    expect(saved, contains('192.168.1.1'));
    expect(find.byType(Notice), findsOneWidget);
    final field = find.byType(DropdownButtonFormField<String>).first;
    await t.ensureVisible(field);
    await t.tap(field);
    await settle(t);
    await t.tap(find.text('6').last);
    await settle(t);
    await t.tap(field);
    await settle(t);
    await t.tap(find.text('10').last);
    await settle(t);
    expect(find.byType(Notice), findsWidgets);
  });

  testWidgets('proxies edits survive a rebuild', (t) async {
    installApi(extra: {'GET *': (_) => []});
    await t.binding.setSurfaceSize(const Size(1000, 1200));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await goSettings(t);
    await t.enterText(find.byType(TextField).last, '192.168.1.1, 10.0.0.0/8');
    // Switching theme rebuilds the page; a build()-scoped controller
    // would wipe the unsaved text here.
    await t.tap(find.byType(DropdownButtonFormField<AppTheme>));
    await settle(t);
    await t.tap(find.text('Dark').last);
    await settle(t);
    expect(
      t.widget<TextField>(find.byType(TextField).last).controller!.text,
      '192.168.1.1, 10.0.0.0/8',
    );
  });

  testWidgets('save proxies error and submit via keyboard', (t) async {
    installApi(
      extra: {
        'PUT /api/settings': (_) => http.Response('{"error":"bad list"}', 400),
        'GET *': (_) => [],
      },
    );
    t.view.physicalSize = const Size(800, 1500);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await goSettings(t);
    await scrollTo(t, find.text('Trusted proxies'));
    await t.enterText(find.byType(TextField).last, 'bad');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await settle(t);
    expect(find.byType(Notice), findsOneWidget);
    await scrollTo(t, find.text('Save'));
    await t.tap(find.text('Save'));
    await settle(t);
    expect(find.byType(Notice), findsWidgets);
  });

  testWidgets('auto clear local storage preferences save', (t) async {
    installApi(extra: {'GET *': (_) => []});
    Prefs.i.resetForTesting();
    t.view.physicalSize = const Size(800, 1800);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await goSettings(t);
    final tile = find.widgetWithText(
      SwitchListTile,
      'Auto-clear local storage',
    );
    await t.ensureVisible(tile);
    await t.tap(tile);
    await settle(t);
    expect(Prefs.i.getBool('localAutoClear'), isTrue);
    final days = find.widgetWithText(
      DropdownButtonFormField<int>,
      'Remove copies unused for',
    );
    await t.ensureVisible(days);
    await t.tap(days);
    await settle(t);
    await t.tap(find.text('7 days').last);
    await settle(t);
    expect(Prefs.i.getInt('localAutoClearDays'), 7);
  });

  testWidgets('owner toggles server logs', (t) async {
    String? body;
    installApi(
      extra: {
        'PUT /api/settings': (req) {
          if (body == null) {
            body = '';
            return http.Response('{"error":"logs err"}', 500);
          }
          body = req.body;
          return {'ok': true};
        },
        'GET *': (_) => [],
      },
    );
    t.view.physicalSize = const Size(800, 1800);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await goSettings(t);
    final tile = find.widgetWithText(SwitchListTile, 'Server logs');
    await t.ensureVisible(tile);
    await t.tap(tile);
    await settle(t);
    expect(find.textContaining('logs err'), findsOneWidget);
    await t.tap(tile);
    await settle(t);
    expect(body, contains('"serverLogs":false'));
    expect(t.widget<SwitchListTile>(tile).value, isFalse);
  });

  testWidgets('owner opens server logs from settings', (t) async {
    installApi(
      extra: {
        'GET /api/logs': (_) => {'entries': <dynamic>[]},
        'GET *': (_) => [],
      },
    );
    t.view.physicalSize = const Size(800, 1800);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await goSettings(t);
    final tile = find.ancestor(
      of: find.byIcon(Icons.terminal_outlined),
      matching: find.byType(ListTile),
    );
    await scrollTo(t, tile);
    await t.tap(tile);
    await settle(t);
    expect(find.byType(ServerLogsPage), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('owner disables and re-enables the videos tab', (t) async {
    String? body;
    var fail = true;
    installApi(
      extra: {
        'PUT /api/settings': (req) {
          if (fail) {
            fail = false;
            return http.Response('{"error":"nope"}', 500);
          }
          body = req.body;
          return {'ok': true};
        },
        'GET *': (_) => [],
      },
    );
    t.view.physicalSize = const Size(800, 2600);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await goSettings(t);
    expect(find.widgetWithText(ListTile, 'Videos'), findsOneWidget);
    final tile = find.widgetWithText(SwitchListTile, 'Videos tab');
    await t.ensureVisible(tile);
    expect(t.widget<SwitchListTile>(tile).value, isTrue);

    await t.tap(tile);
    await settle(t);
    expect(find.textContaining('nope'), findsOneWidget);
    expect(t.widget<SwitchListTile>(tile).value, isTrue);
    expect(find.widgetWithText(ListTile, 'Videos'), findsOneWidget);

    await t.tap(tile);
    await settle(t);
    expect(jsonDecode(body!)['videosEnabled'], false);
    expect(Api.i.videosEnabled.value, isFalse);
    expect(t.widget<SwitchListTile>(tile).value, isFalse);
    expect(find.widgetWithText(ListTile, 'Videos'), findsNothing);
    expect(find.byType(SettingsPage), findsOneWidget);

    await t.tap(tile);
    await settle(t);
    expect(jsonDecode(body!)['videosEnabled'], true);
    expect(Api.i.videosEnabled.value, isTrue);
    expect(t.widget<SwitchListTile>(tile).value, isTrue);
    expect(find.widgetWithText(ListTile, 'Videos'), findsOneWidget);
    expect(find.byType(SettingsPage), findsOneWidget);
  });

  testWidgets('owner disables every page except the fixed ones', (t) async {
    String? body;
    var fail = true;
    installApi(
      extra: {
        'PUT /api/settings': (req) {
          if (fail) {
            fail = false;
            return http.Response('{"error":"nope"}', 500);
          }
          body = req.body;
          return {'ok': true};
        },
        'GET *': (_) => [],
      },
    );
    t.view.physicalSize = const Size(900, 2600);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await goSettings(t);

    final home = find.widgetWithText(SwitchListTile, 'Home tab');
    await t.ensureVisible(home);
    await t.tap(home);
    await settle(t);
    expect(find.textContaining('nope'), findsOneWidget);
    expect(t.widget<SwitchListTile>(home).value, isTrue);
    expect(find.widgetWithText(ListTile, 'Home'), findsOneWidget);

    await t.tap(home);
    await settle(t);
    expect(jsonDecode(body!)['pages']['home'], false);
    expect(Api.i.pages.value.home, isFalse);
    expect(t.widget<SwitchListTile>(home).value, isFalse);
    expect(find.widgetWithText(ListTile, 'Home'), findsNothing);

    Future<void> turnOff(String label, String key, String? nav) async {
      final tile = find.widgetWithText(SwitchListTile, label);
      await t.ensureVisible(tile);
      expect(t.widget<SwitchListTile>(tile).value, isTrue);
      await t.tap(tile);
      await settle(t);
      expect(jsonDecode(body!)['pages'][key], false);
      expect(t.widget<SwitchListTile>(tile).value, isFalse);
      if (nav != null) {
        expect(find.widgetWithText(ListTile, nav), findsNothing);
      }
    }

    await turnOff('Shared tab', 'shared', 'Shared with me');
    await turnOff('Announcements tab', 'announcements', 'Announcements');
    await turnOff('Manage tab', 'manage', 'Manage');
    await turnOff('Server logs tab', 'logs', null);
    await turnOff('Downloads tab', 'downloads', null);
    expect(Api.i.pages.value.logs, isFalse);
    expect(Api.i.pages.value.downloads, isFalse);
    expect(find.widgetWithText(ListTile, 'Projects'), findsOneWidget);
    expect(find.widgetWithText(ListTile, 'Notifications'), findsOneWidget);
    expect(find.widgetWithText(ListTile, 'Queue'), findsOneWidget);
    expect(find.widgetWithText(ListTile, 'Settings'), findsOneWidget);
    expect(find.byType(SettingsPage), findsOneWidget);
  });

  testWidgets('owner toggles enforce https and errors revert it', (t) async {
    String? body;
    var fail = false;
    installApi(
      extra: {
        'PUT /api/settings': (req) {
          if (fail) return http.Response('{"error":"nope"}', 500);
          body = req.body;
          return {'ok': true};
        },
        'GET *': (_) => [],
      },
    );
    t.view.physicalSize = const Size(800, 1400);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await goSettings(t);
    final tile = find.widgetWithText(SwitchListTile, 'Require HTTPS');
    await t.ensureVisible(tile);
    await t.tap(tile);
    await settle(t);
    expect(jsonDecode(body!)['enforceHttps'], true);
    expect(t.widget<SwitchListTile>(tile).value, isTrue);
    fail = true;
    await t.tap(tile);
    await settle(t);
    expect(find.byType(Notice), findsWidgets);
    expect(t.widget<SwitchListTile>(tile).value, isTrue);
  });

  testWidgets('owner toggles each outdated client class and errors revert', (
    t,
  ) async {
    String? body;
    var fail = false;
    installApi(
      extra: {
        'PUT /api/settings': (req) {
          if (fail) return http.Response('{"error":"nope"}', 500);
          body = req.body;
          return {'ok': true};
        },
        'GET *': (_) => [],
      },
    );
    t.view.physicalSize = const Size(800, 2200);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await goSettings(t);

    final webTile = find.widgetWithText(
      SwitchListTile,
      'Allow outdated web clients',
    );
    await t.ensureVisible(webTile);
    await t.tap(webTile);
    await settle(t);
    expect(jsonDecode(body!)['allowOutdatedWebClients'], true);
    expect(t.widget<SwitchListTile>(webTile).value, isTrue);

    final desktopTile = find.widgetWithText(
      SwitchListTile,
      'Allow outdated desktop clients',
    );
    await t.ensureVisible(desktopTile);
    await t.tap(desktopTile);
    await settle(t);
    expect(jsonDecode(body!)['allowOutdatedDesktopClients'], true);
    expect(t.widget<SwitchListTile>(desktopTile).value, isTrue);

    final mobileTile = find.widgetWithText(
      SwitchListTile,
      'Allow outdated mobile clients',
    );
    await t.ensureVisible(mobileTile);
    expect(t.widget<SwitchListTile>(mobileTile).value, isTrue);
    await t.tap(mobileTile);
    await settle(t);
    expect(jsonDecode(body!)['allowOutdatedMobileClients'], false);
    expect(t.widget<SwitchListTile>(mobileTile).value, isFalse);

    fail = true;
    await t.tap(mobileTile);
    await settle(t);
    expect(find.byType(Notice), findsWidgets);
    expect(t.widget<SwitchListTile>(mobileTile).value, isFalse);
  });

  testWidgets('storage gate mode and thresholds save', (t) async {
    String? body;
    var failOnce = true;
    installApi(
      extra: {
        'GET /api/settings': (_) => {
              'trustedProxies': '',
              'backupCount': 3,
              'storageGateMode': 'gb',
              'storageGateValue': 5,
              'storageQuotaGb': 20,
            },
        'PUT /api/settings': (req) {
          if (failOnce) {
            failOnce = false;
            return http.Response('{"error":"nope"}', 500);
          }
          body = req.body;
          return {'ok': true};
        },
        'GET *': (_) => [],
      },
    );
    t.view.physicalSize = const Size(800, 1600);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await goSettings(t);
    final gate = find.widgetWithText(DropdownButtonFormField<String>, 'Mode');
    await scrollTo(t, gate);
    expect(find.text('Storage gate'), findsOneWidget);
    await t.tap(gate);
    await settle(t);
    await t.tap(find.text('Percentage free').last);
    await settle(t);
    expect(find.byType(Notice), findsOneWidget);
    expect(find.text('Block under % free'), findsOneWidget);
    expect(find.text('Object pool quota (GB)'), findsOneWidget);
    final fields = find.byType(TextField);
    await t.enterText(fields.at(fields.evaluate().length - 2), '7');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await settle(t);
    expect(jsonDecode(body!)['storageGateMode'], 'percent');
    expect(jsonDecode(body!)['storageGateValue'], 7);
    expect(jsonDecode(body!)['storageQuotaGb'], 20);
    await t.enterText(fields.last, '30');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await settle(t);
    expect(jsonDecode(body!)['storageQuotaGb'], 30);
    await t.tap(
      find.descendant(
        of: find.byType(DropdownButtonFormField<String>).last,
        matching: find.byType(DropdownButton<String>),
      ),
    );
    await settle(t);
    await t.tap(find.text('Off').last);
    await settle(t);
    expect(jsonDecode(body!)['storageGateMode'], 'off');
    expect(find.text('Block under % free'), findsNothing);
  });

  testWidgets('enforce https locked by server config is greyed out', (t) async {
    installApi(
      extra: {
        'GET /api/settings': (_) => {
              'trustedProxies': '',
              'enforceHttps': true,
              'enforceHttpsLocked': true,
            },
        'GET *': (_) => [],
      },
    );
    t.view.physicalSize = const Size(800, 1400);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await goSettings(t);
    final tile = find.widgetWithText(SwitchListTile, 'Require HTTPS');
    await t.ensureVisible(tile);
    expect(t.widget<SwitchListTile>(tile).onChanged, isNull);
    expect(t.widget<SwitchListTile>(tile).value, isTrue);
    expect(find.textContaining('WFM_ENFORCE_HTTPS'), findsOneWidget);
  });

  testWidgets('non-owner hides server settings', (t) async {
    installApi(
      extra: {
        'GET /api/me': (_) => {
              'csrf': 'c',
              'user': {'id': 'u9', 'username': 'tea', 'role': 'teacher'},
            },
        'GET *': (_) => [],
      },
    );
    await pumpApp(t);
    await t.tap(find.widgetWithText(ListTile, 'Settings').first);
    await settle(t);
    expect(find.text('Server'), findsNothing);
    expect(find.text('Trusted proxies'), findsNothing);
  });

  testWidgets('change password dialog', (t) async {
    String? body;
    installApi(
      extra: {
        'POST /api/me/password': (req) {
          body = req.body;
          return {'ok': true};
        },
        'GET *': (_) => [],
      },
    );
    await goSettings(t);
    await t.tap(find.byIcon(Icons.key));
    await settle(t);
    expect(find.byType(AlertDialog), findsOneWidget);
    await t.enterText(
      find
          .descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(TextField),
          )
          .at(0),
      'oldpass1',
    );
    await t.enterText(
      find
          .descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(TextField),
          )
          .at(1),
      'newpass12',
    );
    await t.pump();
    expect(
      t.widget<FilledButton>(find.byType(FilledButton).last).onPressed,
      isNull,
    );
    await t.enterText(
      find
          .descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(TextField),
          )
          .at(2),
      'newpass13',
    );
    await t.pump();
    expect(find.text('Passwords do not match'), findsOneWidget);
    expect(
      t.widget<FilledButton>(find.byType(FilledButton).last).onPressed,
      isNull,
    );
    await t.enterText(
      find
          .descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(TextField),
          )
          .at(2),
      'newpass12',
    );
    await t.pump();
    await t.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Save'),
      ),
    );
    await settle(t);
    expect(body, contains('"next":"newpass12"'));
    expect(find.byType(Notice), findsOneWidget);

    await t.tap(find.byIcon(Icons.key));
    await settle(t);
    await t.tap(find.text('Cancel'));
    await settle(t);
  });

  testWidgets('change password error', (t) async {
    installApi(
      extra: {
        'POST /api/me/password': (_) => http.Response('{"error":"wrong"}', 400),
        'GET *': (_) => [],
      },
    );
    await goSettings(t);
    await t.tap(find.byIcon(Icons.key));
    await settle(t);
    final save = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.widgetWithText(FilledButton, 'Save'),
    );
    final field = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    expect(t.widget<FilledButton>(save).onPressed, isNull);
    await t.enterText(field.at(0), 'oldpass1');
    await t.enterText(field.at(1), 'short');
    await settle(t);
    expect(t.widget<FilledButton>(save).onPressed, isNull);
    await t.enterText(field.at(1), 'newpass12');
    await t.enterText(field.at(2), 'newpass12');
    await settle(t);
    await t.tap(save);
    await settle(t);
    expect(find.byType(Notice), findsOneWidget);
  });

  testWidgets('update check up to date', (t) async {
    installApi(
      extra: {
        'GET /api/update-check': (_) => {'upToDate': true},
        'GET *': (_) => [],
      },
    );
    await t.binding.setSurfaceSize(const Size(1000, 900));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await goSettings(t);
    await t.scrollUntilVisible(
      find.text('Check for updates'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(SettingsPage),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await settle(t);
    await t.tap(find.text('Check for updates'));
    await settle(t);
    expect(find.textContaining('up to date'), findsOneWidget);
  });

  testWidgets('license tile opens dialog and GitLab link', (t) async {
    var opened = '';
    openExternalForTesting = (u) => opened = u;
    installApi(extra: {'GET *': (_) => []});
    await t.binding.setSurfaceSize(const Size(1000, 1400));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await goSettings(t);
    await scrollTo(t, find.text('View on GitLab'));
    await t.tap(find.text('View on GitLab'));
    await settle(t);
    expect(opened, 'https://gitlab.com/HttpAnimations/wfm');
    openExternalForTesting = (_) => throw 'no browser';
    await t.tap(find.text('View on GitLab'));
    await settle(t);
    expect(find.byType(Notice), findsWidgets);
    await t.tap(find.text('Licensed under AGPL-3.0'));
    await settle(t);
    expect(find.textContaining('GNU AFFERO'), findsOneWidget);
    await t.tap(find.text('Done'));
    await settle(t);
    expect(find.textContaining('GNU AFFERO'), findsNothing);
  });

  testWidgets('update available opens release', (t) async {
    var opened = '';
    openExternalForTesting = (u) => opened = u;
    installApi(
      extra: {
        'GET /api/update-check': (_) => {
              'latest': '9.9.9',
              'tag': 'v9.9.9',
              'url': 'https://page/v9.9.9',
            },
        'GET *': (_) => [],
      },
    );
    await t.binding.setSurfaceSize(const Size(1000, 900));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await goSettings(t);
    await t.scrollUntilVisible(
      find.text('Check for updates'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(SettingsPage),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await settle(t);
    await t.tap(find.text('Check for updates'));
    await settle(t);
    expect(find.textContaining('9.9.9'), findsOneWidget);
    await t.tap(find.text('View release'));
    await settle(t);
    expect(opened, 'https://page/v9.9.9');
  });

  testWidgets('view release without browser shows snack', (t) async {
    installApi(
      extra: {
        'GET /api/update-check': (_) => {
              'latest': '9.9.9',
              'tag': 'v9.9.9',
              'url': 'https://page/v9.9.9',
            },
        'GET *': (_) => [],
      },
    );
    await t.binding.setSurfaceSize(const Size(1000, 900));
    addTearDown(() => t.binding.setSurfaceSize(null));
    openExternalForTesting = (_) => throw 'no browser';
    await goSettings(t);
    await t.scrollUntilVisible(
      find.text('Check for updates'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(SettingsPage),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await settle(t);
    await t.tap(find.text('Check for updates'));
    await settle(t);
    await t.tap(find.text('View release'));
    await settle(t);
    expect(find.byType(Notice), findsOneWidget);
  });

  testWidgets('update check failure', (t) async {
    installApi(
      extra: {
        'GET /api/update-check': (_) => http.Response('x', 502),
        'GET *': (_) => [],
      },
    );
    await t.binding.setSurfaceSize(const Size(1000, 900));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await goSettings(t);
    await t.scrollUntilVisible(
      find.text('Check for updates'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(SettingsPage),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await settle(t);
    await t.tap(find.text('Check for updates'));
    await settle(t);
    expect(find.text('Update check failed'), findsOneWidget);
    await t.scrollUntilVisible(
      find.text('Check for updates'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(SettingsPage),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await settle(t);
    await t.tap(find.text('Check for updates'));
    await settle(t);
    expect(find.text('Update check failed'), findsOneWidget);
  });

  testWidgets('all languages render the page', (t) async {
    for (final code in ['zh', 'ru', 'ga']) {
      SharedPreferences.setMockInitialValues({
        'server': 'http://test',
        'locale': code,
      });
      installApi(extra: {'GET *': (_) => []});
      await pumpApp(t);
      await t.tap(find.byIcon(Icons.settings_outlined).first);
      await settle(t);
      expect(find.byType(Scaffold), findsWidgets);
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('auto-share list add and remove', (t) async {
    var added = false, removed = false, addFail = true;
    final sent = <String>[];
    final levels = <String>[];
    installApi(
      extra: {
        'GET /api/auto-shares': (_) => [
              {
                'id': 'a1',
                'inviteeId': 'u2',
                'inviteeUsername': 'bob',
                'inviteeName': '',
                'level': 'edit',
                'status': 'accepted',
                'createdAt': 1,
              },
              {
                'id': 'a2',
                'inviteeId': 'u3',
                'inviteeUsername': 'carol',
                'inviteeName': '',
                'level': 'view',
                'status': 'declined',
                'createdAt': 1,
              },
              {
                'id': 'a3',
                'inviteeId': 'u4',
                'inviteeUsername': 'dan',
                'inviteeName': '',
                'level': 'view',
                'status': 'pending',
                'createdAt': 1,
              },
            ],
        'GET /api/share-targets': (_) => [
              {
                'id': 'u5',
                'username': 'bob',
                'displayName': 'Robert',
                'classId': 'c1',
              },
              {'id': 'u6', 'username': 'cat', 'classId': 'cu'},
            ],
        'GET /api/classes': (_) => [
              {'id': 'c1', 'name': 'Period 1', 'members': 2, 'createdAt': 1},
              {
                'id': 'cu',
                'name': 'unmanaged',
                'unmanaged': true,
                'createdAt': 2
              },
            ],
        'POST /api/auto-shares': (req) {
          final body = jsonDecode(req.body);
          sent.add(body['username']);
          levels.add(body['level']);
          if (addFail) return http.Response('{"error":"nope"}', 400);
          added = true;
          return {'ok': true};
        },
        'DELETE /api/auto-shares/a1': (_) {
          removed = true;
          return {'ok': true};
        },
        'DELETE /api/auto-shares/a2': (_) =>
            http.Response('{"error":"nope"}', 400),
      },
    );
    await t.binding.setSurfaceSize(const Size(1000, 1400));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await goSettings(t);
    await scrollTo(t, find.text('Auto-share'));
    expect(find.text('Auto-share'), findsOneWidget);
    expect(find.text('bob'), findsOneWidget);
    expect(find.textContaining('Can edit'), findsWidgets);
    await t.pump();
    await scrollTo(t, find.textContaining('Pending'));
    expect(find.textContaining('Accepted'), findsOneWidget);
    expect(find.textContaining('Declined'), findsOneWidget);
    expect(find.textContaining('Pending'), findsOneWidget);
    await t.tap(find.text('Add auto-share'));
    await settle(t);
    final username = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    await t.tap(find.byType(DropdownMenu<User>));
    await settle(t);
    expect(find.text('cat · Unmanaged'), findsOneWidget);
    await t.enterText(username, 'robe');
    await settle(t);
    expect(find.text('cat · Unmanaged'), findsNothing);
    await t.enterText(username, '');
    await settle(t);
    expect(find.text('cat · Unmanaged'), findsOneWidget);
    await t.enterText(username, 'robe');
    await settle(t);
    expect(find.text('Robert (bob) · Period 1'), findsOneWidget);
    await t.testTextInput.receiveAction(TextInputAction.done);
    await settle(t);
    expect(t.widget<TextField>(username).controller!.text, 'bob');
    await t.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(DropdownButtonFormField<String>),
      ),
    );
    await settle(t);
    await t.tap(find.text('Can edit').last);
    await settle(t);
    await t.tap(find.text('Send'));
    await settle(t);
    expect(added, isFalse);
    expect(sent, ['bob']);
    expect(levels, ['edit']);
    expect(find.byType(Notice), findsOneWidget);
    addFail = false;
    await t.tap(find.text('Add auto-share'));
    await settle(t);
    await t.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'dave',
    );
    await t.testTextInput.receiveAction(TextInputAction.done);
    await settle(t);
    expect(added, isTrue);
    expect(sent, ['bob', 'dave']);
    expect(levels, ['edit', 'view']);
    final list = t.state<ScrollableState>(
      find
          .descendant(
            of: find.byType(SettingsPage),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    list.position.jumpTo(0);
    await t.pump();
    await scrollTo(t, find.text('Auto-share'));
    final secondClose = find.widgetWithIcon(ListTile, Icons.close).at(1);
    await t.ensureVisible(secondClose);
    await settle(t);
    await t.tap(
      find.descendant(of: secondClose, matching: find.byIcon(Icons.close)),
    );
    await settle(t);
    expect(find.byType(Notice), findsWidgets);
    await t.ensureVisible(find.widgetWithIcon(ListTile, Icons.close).first);
    await settle(t);
    await t.tap(
      find.descendant(
        of: find.widgetWithIcon(ListTile, Icons.close).first,
        matching: find.byIcon(Icons.close),
      ),
    );
    await settle(t);
    expect(removed, isTrue);
    list.position.jumpTo(0);
    await t.pump();
    await scrollTo(t, find.text('Add auto-share'));
    await t.tap(find.text('Add auto-share'));
    await settle(t);
    await t.tap(find.widgetWithText(TextButton, 'Cancel'));
    await settle(t);
  });

  testWidgets('auto-share cancel and failed remove', (t) async {
    installApi(
      extra: {
        'GET /api/auto-shares': (_) => [
              {
                'id': 'a1',
                'inviteeId': 'u2',
                'inviteeUsername': 'bob',
                'inviteeName': '',
                'level': 'view',
                'status': 'pending',
                'createdAt': 1,
              },
            ],
        'GET /api/share-targets': (_) => [],
        'GET /api/classes': (_) => [],
        'DELETE /api/auto-shares/a1': (_) =>
            http.Response('{"error":"nope"}', 400),
      },
    );
    await t.binding.setSurfaceSize(const Size(1000, 1400));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await goSettings(t);
    await scrollTo(t, find.text('Add auto-share'));
    await t.tap(find.text('Add auto-share'));
    await settle(t);
    await t.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Cancel'),
      ),
    );
    await settle(t);
    expect(find.byType(AlertDialog), findsNothing);
    final list = t.state<ScrollableState>(
      find
          .descendant(
            of: find.byType(SettingsPage),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    list.position.jumpTo(0);
    await t.pump();
    await scrollTo(t, find.byIcon(Icons.close));
    await t.tap(find.byIcon(Icons.close));
    await settle(t);
    expect(find.textContaining('nope'), findsOneWidget);
  });

  testWidgets('auto-share hidden for students', (t) async {
    installApi(
      extra: {
        'GET /api/roles': (_) => {
              'creatable': <dynamic>[],
              'canManage': false,
              'canAudit': false,
            },
      },
    );
    await goSettings(t);
    expect(find.text('Auto-share'), findsNothing);
  });

  testWidgets('progress template settings entry opens the editor', (t) async {
    installApi(
      extra: {
        'GET /api/me/progress-template': (_) => {'items': []},
      },
    );
    await t.binding.setSurfaceSize(const Size(1000, 900));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await goSettings(t);
    await scrollTo(t, find.text('Project progress template'));
    await t.tap(find.text('Project progress template'));
    await settle(t);
    expect(find.byType(ProgressTemplatePage), findsOneWidget);
  });

  testWidgets('update check without factory uses real checker', (t) async {
    installApi(extra: {'GET *': (_) => []});
    await t.binding.setSurfaceSize(const Size(1000, 900));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await goSettings(t);
    await t.scrollUntilVisible(
      find.text('Check for updates'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(SettingsPage),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await settle(t);
    await t.tap(find.text('Check for updates'));
    await settle(t, 60);
    expect(find.text('Update check failed'), findsOneWidget);
  });

  testWidgets('iPad shows only the iPadOS native FilmCraft toggle', (t) async {
    installApi(extra: {'GET *': (_) => []});
    Prefs.i.resetForTesting();
    isIosForTesting = true;
    isIpadForTesting = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('wfm/device'),
      (call) async => call.method == 'isPad',
    );
    addTearDown(() {
      isIosForTesting = null;
      isIpadForTesting = null;
      resetIosDeviceTypeForTesting();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('wfm/device'), null);
    });
    await t.binding.setSurfaceSize(const Size(900, 1100));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await goSettings(t);
    expect(find.text('Experimental', skipOffstage: false), findsOneWidget);
    expect(
      find.text('Native FilmCraft for iOS', skipOffstage: false),
      findsNothing,
    );

    final ipad = find.widgetWithText(
      SwitchListTile,
      'Native FilmCraft for iPadOS',
    );
    await scrollTo(t, ipad);
    await t.tap(ipad);
    await settle(t);
    expect(Prefs.i.getBool('nativeFilmcraftIpadOS'), isTrue);
    await Prefs.i.settleForTesting();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('nativeFilmcraftIpadOS'), isTrue);
  });

  testWidgets('iPhone shows only the iOS native FilmCraft toggle', (t) async {
    installApi(extra: {'GET *': (_) => []});
    Prefs.i.resetForTesting();
    isIosForTesting = true;
    isIpadForTesting = false;
    addTearDown(() {
      isIosForTesting = null;
      isIpadForTesting = null;
    });
    await t.binding.setSurfaceSize(const Size(1000, 900));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await goSettings(t);
    expect(find.text('Experimental', skipOffstage: false), findsOneWidget);
    expect(
      find.text('Native FilmCraft for iPadOS', skipOffstage: false),
      findsNothing,
    );

    final phone = find.widgetWithText(
      SwitchListTile,
      'Native FilmCraft for iOS',
    );
    await scrollTo(t, phone);
    await t.tap(phone);
    await settle(t);
    expect(Prefs.i.getBool('nativeFilmcraftIOS'), isTrue);
    await Prefs.i.settleForTesting();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('nativeFilmcraftIOS'), isTrue);
  });

  testWidgets('editors external toggle persists the preference', (t) async {
    installApi(extra: {'GET *': (_) => []});
    await t.binding.setSurfaceSize(const Size(1000, 900));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await goSettings(t);
    final tile = find.widgetWithText(
      SwitchListTile,
      'Open editors in the browser',
    );
    await t.scrollUntilVisible(
      tile,
      500,
      scrollable: find
          .descendant(
            of: find.byType(SettingsPage),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await t.pumpAndSettle();
    await t.tap(tile);
    await settle(t);
    expect(
      (await SharedPreferences.getInstance()).getBool('editorsExternal'),
      isTrue,
    );
  });
}
