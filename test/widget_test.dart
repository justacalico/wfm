import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wfm/announcements.dart';
import 'package:wfm/api.dart';
import 'package:wfm/downloads.dart';
import 'package:wfm/l10n/app_localizations.dart';
import 'package:wfm/main.dart';
import 'package:wfm/manage.dart';
import 'package:wfm/notifications.dart';
import 'package:wfm/platform.dart';
import 'package:wfm/projects.dart';
import 'package:wfm/settings.dart';
import 'package:wfm/shared.dart';
import 'package:wfm/videos.dart';

import 'helpers.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'server': 'http://test'});
    openExternalForTesting = null;
    openEditorForTesting = null;
    pickFilesForTesting = null;
    isDesktopForTesting = null;
  });

  Future<void> pumpWfm(WidgetTester t) async {
    await t.pumpWidget(const WfmApp());
    await settle(t);
  }

  Future<void> tapNav(WidgetTester t, String label) =>
      t.tap(find.widgetWithText(ListTile, label).first).then((_) => settle(t));

  testWidgets('gate shows setup when needed', (t) async {
    Api.i = Api(
      sessionClient(
        extra: {
          'GET /api/setup': (_) => {'needsSetup': true},
        },
      ),
    );
    await pumpWfm(t);
    expect(find.byType(SetupPage), findsOneWidget);
    expect(find.byType(CheckboxListTile), findsNothing);
    expect(find.text('Trusted proxies'), findsNothing);
  });

  testWidgets('setup creates owner and lands on shell', (t) async {
    String? body;
    Api.i = Api(
      FakeClient({
        'GET /api/setup': (_) => {'needsSetup': true},
        'POST /api/setup': (req) {
          body = req.body;
          return {'csrf': 'c', 'user': userJson};
        },
        'GET /api/roles': (_) => {
              'creatable': ['student'],
              'canManage': true,
              'canAudit': true,
            },
        'GET *': (_) => [],
      }),
    );
    await pumpWfm(t);
    await t.enterText(find.byType(TextField).at(0), 'Ada');
    await t.enterText(find.byType(TextField).at(1), 'ada');
    await t.enterText(find.byType(TextField).at(2), 'pw');
    await t.tap(find.byType(FilledButton));
    await settle(t);
    expect(body, isNot(contains('trustedProxies')));
    expect(find.byType(Shell), findsOneWidget);
  });

  testWidgets('setup error is displayed', (t) async {
    Api.i = Api(
      FakeClient({
        'GET /api/setup': (_) => {'needsSetup': true},
        'POST /api/setup': (_) => http.Response('{"error":"taken"}', 409),
      }),
    );
    await pumpWfm(t);
    await t.tap(find.byType(FilledButton));
    await settle(t);
    expect(find.text('taken'), findsOneWidget);
    expect(find.byType(SetupPage), findsOneWidget);
  });

  testWidgets('gate shows login when signed out, login works', (t) async {
    var posts = 0;
    Api.i = Api(
      FakeClient({
        'GET /api/setup': (_) => {'needsSetup': false},
        'GET /api/me': (_) => http.Response('{"error":"auth"}', 401),
        'POST /api/login': (_) {
          posts++;
          return {'csrf': 'c', 'user': userJson};
        },
        'GET /api/roles': (_) => {
              'creatable': ['student'],
              'canManage': true,
              'canAudit': true,
            },
        'GET *': (_) => [],
      }),
    );
    await pumpWfm(t);
    expect(find.byType(LoginPage), findsOneWidget);
    await t.enterText(find.byType(TextField).at(0), 'ada');
    await t.enterText(find.byType(TextField).at(1), 'pw');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await settle(t);
    expect(posts, 1);
    expect(find.byType(Shell), findsOneWidget);
  });

  testWidgets('login failure shows error', (t) async {
    Api.i = Api(
      FakeClient({
        'GET /api/setup': (_) => {'needsSetup': false},
        'GET /api/me': (_) => http.Response('{"error":"auth"}', 401),
        'POST /api/login': (_) => http.Response('{"error":"bad"}', 403),
      }),
    );
    await pumpWfm(t);
    await t.tap(find.byType(FilledButton));
    await settle(t);
    expect(find.textContaining('bad'), findsWidgets);
  });

  testWidgets('gate shows error and retry when server is down', (t) async {
    var down = true;
    Api.i = Api(
      FakeClient({
        'GET /api/setup': (_) =>
            down ? http.Response('x', 500) : {'needsSetup': false},
        'GET /api/me': (_) => http.Response('{"error":"auth"}', 401),
      }),
    );
    await pumpWfm(t);
    expect(find.byType(GateError), findsOneWidget);
    expect(find.byType(LoginPage), findsNothing);
    down = false;
    await t.tap(find.byType(FilledButton));
    await settle(t);
    expect(find.byType(LoginPage), findsOneWidget);
  });

  testWidgets('gate shows error when me fails non-auth', (t) async {
    Api.i = Api(
      FakeClient({
        'GET /api/setup': (_) => {'needsSetup': false},
        'GET /api/me': (_) => http.Response('{"error":"boom"}', 500),
      }),
    );
    await pumpWfm(t);
    expect(find.byType(GateError), findsOneWidget);
    expect(find.byType(LoginPage), findsNothing);
  });

  testWidgets('mid-session 401 returns to login', (t) async {
    var expired = false;
    Api.i = Api(
      FakeClient({
        'GET /api/setup': (_) => {'needsSetup': false},
        'GET /api/me': (_) => expired
            ? http.Response('{"error":"auth"}', 401)
            : {'csrf': 'c', 'user': userJson},
        'GET /api/roles': (_) => {
              'creatable': ['student'],
              'canManage': true,
              'canAudit': true,
            },
        'GET /api/ping': (_) => http.Response('{"error":"x"}', 401),
        'GET *': (_) => [],
      }),
    );
    await pumpWfm(t);
    expect(find.byType(Shell), findsOneWidget);
    expired = true;
    await Api.i.get('/ping').catchError((_) => null);
    await settle(t);
    expect(Api.i.user, isNull);
    expect(find.byType(LoginPage), findsOneWidget);
  });

  testWidgets('pages do not crash on a null user', (t) async {
    installApi(extra: {'GET *': (_) => []});
    Api.i.user = null;
    Future<void> bare(Widget w) => t.pumpWidget(
          MaterialApp(
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: appLocales,
            home: w,
          ),
        );
    await bare(const Shell());
    await bare(const HomePage());
    await bare(const SettingsPage());
    await settle(t);
  });

  testWidgets('session resume goes straight to shell', (t) async {
    installApi(extra: {'GET *': (_) => []});
    await pumpWfm(t);
    expect(find.byType(Shell), findsOneWidget);
    expect(find.textContaining('Ada'), findsWidgets);
  });

  testWidgets('shell nav and logout', (t) async {
    var authed = true;
    Api.i = Api(
      FakeClient({
        'GET /api/setup': (_) => {'needsSetup': false},
        'GET /api/me': (_) => authed
            ? {'csrf': 'c', 'user': userJson}
            : http.Response('{"error":"auth"}', 401),
        'GET /api/roles': (_) => {
              'creatable': ['student'],
              'canManage': true,
              'canAudit': true,
            },
        'GET /api/version': (_) => {'version': '1.2.3'},
        'POST /api/logout': (_) {
          authed = false;
          return {'ok': true};
        },
        'POST /api/projects': (_) => {
              'id': 'p9',
              'name': 'x',
              'displayName': 'x',
            },
        'GET /api/projects/p9/assignment': (_) =>
            http.Response('{"error":"none"}', 404),
        'GET *': (_) => [],
      }),
    );
    await pumpWfm(t);
    expect(find.byType(Shell), findsOneWidget);
    await tapNav(t, 'Projects');
    expect(find.byType(ProjectsPage), findsOneWidget);
    await t.tap(find.widgetWithText(FloatingActionButton, 'New project'));
    await settle(t);
    await t.enterText(find.byType(TextField).last, 'New Film');
    await t.tap(find.text('OK'));
    await settle(t);
    expect(find.byType(ProjectPage), findsNothing);
    expect(find.byType(ProjectsPage), findsOneWidget);
    await tapNav(t, 'Manage');
    expect(find.byType(ManagePage), findsOneWidget);
    await tapNav(t, 'Settings');
    expect(find.byType(SettingsPage), findsOneWidget);
    await t.tap(find.byIcon(Icons.logout));
    await settle(t);
    expect(Api.i.user, isNull);
    expect(find.byType(LoginPage), findsOneWidget);
  });

  testWidgets('native shell keeps downloads out of navigation and settings', (
    t,
  ) async {
    installApi(extra: {'GET *': (_) => []});
    await pumpWfm(t);
    expect(find.byType(Shell), findsOneWidget);
    expect(find.widgetWithText(ListTile, 'Downloads'), findsNothing);
    await tapNav(t, 'Settings');
    expect(find.byType(SettingsPage), findsOneWidget);
  });

  testWidgets('shell hides the videos nav when the server disables it', (
    t,
  ) async {
    installApi(
      extra: {
        'GET /api/version': (_) => {'version': '1.2.3', 'videosEnabled': false},
        'GET *': (_) => [],
      },
    );
    await pumpWfm(t);
    expect(find.byType(Shell), findsOneWidget);
    expect(Api.i.videosEnabled.value, isFalse);
    expect(find.widgetWithText(ListTile, 'Videos'), findsNothing);
  });

  testWidgets('owner page flags hide every page except the fixed ones', (
    t,
  ) async {
    isNativeAppForTesting = false;
    t.view.physicalSize = const Size(1200, 2000);
    t.view.devicePixelRatio = 1;
    addTearDown(() {
      isNativeAppForTesting = null;
      t.view.reset();
      Api.i.pages.value = const PageFlags();
      Api.i.videosEnabled.value = true;
    });
    final pages = {
      'home': false,
      'shared': false,
      'announcements': false,
      'manage': false,
      'videos': false,
      'logs': false,
      'downloads': false,
    };
    installApi(
      extra: {
        'GET /api/version': (_) => {
              'version': '1.2.3',
              'videosEnabled': true,
              'pages': pages,
            },
        'GET /api/downloads': (_) => {'tag': 'v9', 'url': 'u', 'assets': []},
        'GET /api/logs': (_) => {'entries': []},
        'GET *': (_) => [],
      },
    );
    await pumpWfm(t);
    expect(find.byType(ProjectsPage), findsOneWidget);
    expect(find.byType(HomePage), findsNothing);
    for (final label in [
      'Home',
      'Shared with me',
      'Announcements',
      'Manage',
      'Videos',
    ]) {
      expect(find.widgetWithText(ListTile, label), findsNothing);
    }
    for (final label in ['Projects', 'Notifications', 'Queue', 'Settings']) {
      expect(find.widgetWithText(ListTile, label), findsOneWidget);
    }
    t.state<ShellState>(find.byType(Shell)).go(ShellPage.shared);
    await settle(t);
    expect(find.byType(SharedPage), findsNothing);

    for (final key in pages.keys) {
      pages[key] = true;
    }
    Api.i.pages.value = const PageFlags();
    Api.i.videosEnabled.value = true;
    await settle(t);
    await tapNav(t, 'Home');
    expect(find.byType(HomePage), findsOneWidget);
    await tapNav(t, 'Shared with me');
    expect(find.byType(SharedPage), findsOneWidget);
    await tapNav(t, 'Announcements');
    expect(find.byType(AnnouncementsPage), findsOneWidget);
    await tapNav(t, 'Manage');
    expect(find.byType(ManagePage), findsOneWidget);
    await tapNav(t, 'Videos');
    expect(find.byType(VideosPage), findsOneWidget);
    for (final label in ['For review', 'Server logs', 'Downloads']) {
      expect(find.widgetWithText(ListTile, label), findsNothing);
    }
    await tapNav(t, 'Notifications');
    expect(find.byType(NotificationsPage), findsOneWidget);
    await tapNav(t, 'Settings');
    expect(find.byType(SettingsPage), findsOneWidget);
    await tapNav(t, 'Home');
    Api.i.pages.value = Api.i.pages.value.set('home', false);
    await settle(t);
    expect(find.byType(ProjectsPage), findsOneWidget);
    expect(find.widgetWithText(ListTile, 'Home'), findsNothing);
  });

  testWidgets('web shell opens downloads from settings', (t) async {
    isNativeAppForTesting = false;
    addTearDown(() => isNativeAppForTesting = null);
    installApi(
      extra: {
        'GET /api/downloads': (_) => {'tag': 'v9', 'url': 'u', 'assets': []},
        'GET *': (_) => [],
      },
    );
    await pumpWfm(t);
    expect(find.byType(Shell), findsOneWidget);
    expect(find.widgetWithText(ListTile, 'Downloads'), findsNothing);
    await tapNav(t, 'Settings');
    await t.tap(find.widgetWithText(ListTile, 'Downloads'));
    await settle(t);
    expect(find.byType(DownloadsPage), findsOneWidget);
  });

  Map<String, dynamic> assignment(
    String id,
    String name, {
    int due = 0,
    bool locked = false,
    String teacher = 'Ms T',
    int subs = 0,
    int created = 1,
    String status = 'draft',
  }) =>
      {
        'id': id,
        'projectId': 's$id',
        'teacherId': 'u9',
        'allowWithdraw': true,
        'maxSubmissions': 0,
        'dueAt': due,
        'hidden': false,
        'locked': locked,
        'createdAt': created,
        'copy': {
          'projectId': 'c$id',
          'assignmentId': id,
          'studentId': 'u1',
          'submissions': subs,
        },
        'projectName': name,
        'teacherName': teacher,
        'status': status,
      };

  testWidgets('home lists assignments with lock, due and status', (t) async {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    installApi(
      extra: {
        'GET /api/assignments': (_) => [
              assignment('a1', 'Essay', teacher: ''),
              assignment('a2', 'Quiz', due: now - 60, locked: true),
              assignment('a3', 'Lab', due: now + 200000, status: 'reviewed'),
              assignment('a4', 'Report', due: now + 5400, subs: 1),
              assignment('a5', 'Model', due: now + 30, status: 'submitted'),
              assignment('a6', 'Draft', due: now + 1800),
              assignment('a7', 'Notes', created: 2),
            ],
        'GET /api/notifications': (_) => {
              'list': [
                {
                  'id': 'n1',
                  'kind': 'reply',
                  'payload': {'from': 'bob', 'projectName': 'Short Film'},
                  'createdAt': 1,
                  'readAt': 0,
                }
              ],
              'unread': 1,
            },
      },
    );
    t.view.physicalSize = const Size(900, 1600);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await pumpWfm(t);
    expect(find.text('Assigned to you'), findsOneWidget);
    expect(find.text('Quiz'), findsOneWidget);
    expect(find.textContaining('due now'), findsOneWidget);
    expect(find.textContaining('Due date: in '), findsNWidgets(3));
    expect(find.textContaining('Overdue'), findsWidgets);
    expect(find.text('Not started'), findsWidgets);
    expect(find.text('In progress'), findsOneWidget);
    expect(find.text('Submitted'), findsWidgets);
    expect(find.text('Reviewed'), findsWidgets);
    expect(find.byIcon(Icons.lock_outline), findsOneWidget);
    final locked = t.widget<ListTile>(
      find.ancestor(of: find.text('Quiz'), matching: find.byType(ListTile)),
    );
    expect(locked.onTap, isNull);
    await t.tap(find.text('bob replied to you in Short Film'));
    await settle(t);
    expect(find.byType(NotificationsPage), findsOneWidget);
    await tapNav(t, 'Home');
    await t.tap(find.text('Report'));
    await settle(t);
    expect(find.byType(ProjectPage), findsOneWidget);
  });

  testWidgets('home assignment tile pushes page without a shell', (t) async {
    installApi(
      extra: {
        'GET /api/assignments': (_) => [assignment('a1', 'Essay')],
      },
    );
    await t.pumpWidget(testApp(const HomePage()));
    await settle(t);
    expect(find.text('Essay'), findsOneWidget);
    await t.tap(find.text('Essay'));
    await settle(t);
    expect(find.byType(ProjectPage), findsOneWidget);
  });

  testWidgets('back from a project returns to its folder', (t) async {
    installApi(
      extra: {
        'GET /api/projects': (_) => [
              {
                'id': 'p1',
                'name': 'alpha',
                'displayName': 'Alpha',
                'folderId': 'f1',
                'createdAt': 1,
              },
              {
                'id': 'p2',
                'name': 'beta',
                'displayName': 'Beta',
                'createdAt': 1
              },
            ],
        'GET /api/folders': (_) => [
              {'id': 'f1', 'name': 'Class A'},
            ],
        'GET /api/projects/p1/assignment': (_) =>
            http.Response('{"error":"none"}', 404),
        'GET *': (_) => [],
      },
    );
    await pumpWfm(t);
    await tapNav(t, 'Projects');
    await t.tap(find.text('Class A'));
    await settle(t);
    expect(find.text('Alpha'), findsOneWidget);
    expect(find.text('Beta'), findsNothing);
    await t.tap(find.text('Alpha'));
    await settle(t);
    expect(find.byType(ProjectPage), findsOneWidget);
    await t.tap(find.byIcon(Icons.arrow_back));
    await settle(t);
    expect(find.byType(ProjectsPage), findsOneWidget);
    expect(find.text('Alpha'), findsOneWidget);
    expect(find.text('Beta'), findsNothing);
  });

  testWidgets('leaving projects returns to the root', (t) async {
    installApi(
      extra: {
        'GET /api/projects': (_) => [
              {
                'id': 'p1',
                'name': 'alpha',
                'displayName': 'Alpha',
                'folderId': 'f1',
                'createdAt': 1,
              },
              {
                'id': 'p2',
                'name': 'beta',
                'displayName': 'Beta',
                'createdAt': 1
              },
            ],
        'GET /api/folders': (_) => [
              {'id': 'f1', 'name': 'Class A'},
            ],
        'GET *': (_) => [],
      },
    );
    await pumpWfm(t);
    await tapNav(t, 'Projects');
    await t.tap(find.text('Class A'));
    await settle(t);
    expect(find.text('Alpha'), findsOneWidget);
    await tapNav(t, 'Settings');
    await tapNav(t, 'Projects');
    expect(find.text('Beta'), findsOneWidget);
    expect(find.text('Alpha'), findsNothing);
    expect(find.text('Class A'), findsOneWidget);
  });

  testWidgets('narrow layout uses drawer', (t) async {
    installApi(extra: {'GET *': (_) => []});
    await t.binding.setSurfaceSize(const Size(500, 800));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await pumpWfm(t);
    await t.tap(find.byIcon(Icons.menu));
    await settle(t);
    expect(find.byType(Drawer), findsOneWidget);
    await t.tap(find.widgetWithText(ListTile, 'Projects'));
    await settle(t);
    expect(find.byType(ProjectsPage), findsOneWidget);
  });

  testWidgets('student without manage caps sees fewer tabs', (t) async {
    Api.i = Api(
      FakeClient({
        'GET /api/setup': (_) => {'needsSetup': false},
        'GET /api/me': (_) => {
              'csrf': 'c',
              'user': {
                'id': 'u9',
                'username': 'stu',
                'role': 'student',
                'displayName': '',
              },
            },
        'GET /api/roles': (_) => {
              'creatable': [],
              'canManage': false,
              'canAudit': false,
            },
        'GET /api/version': (_) => {'version': '1.2.3'},
        'GET *': (_) => [],
      }),
    );
    isDesktopForTesting = false;
    addTearDown(() => isDesktopForTesting = null);
    await pumpWfm(t);
    expect(find.byType(Shell), findsOneWidget);
    expect(find.text('Manage'), findsNothing);
    await tapNav(t, 'Settings');
    expect(find.byType(SettingsPage), findsOneWidget);
  });

  testWidgets('desktop student still gets manage for local storage', (t) async {
    Api.i = Api(
      FakeClient({
        'GET /api/setup': (_) => {'needsSetup': false},
        'GET /api/me': (_) => {
              'csrf': 'c',
              'user': {
                'id': 'u9',
                'username': 'stu',
                'role': 'student',
                'displayName': '',
              },
            },
        'GET /api/roles': (_) => {
              'creatable': [],
              'canManage': false,
              'canAudit': false,
            },
        'GET /api/version': (_) => {'version': '1.2.3'},
        'GET *': (_) => [],
      }),
    );
    final support = Directory.systemTemp.createTempSync('wfm-student-local');
    appSupportForTesting = support.path;
    addTearDown(() {
      appSupportForTesting = null;
      support.deleteSync(recursive: true);
    });
    await pumpWfm(t);
    expect(find.text('Manage'), findsOneWidget);
    await tapNav(t, 'Manage');
    expect(find.text('Local storage'), findsOneWidget);
    expect(find.text('Accounts'), findsNothing);
    expect(find.textContaining('No local project files'), findsOneWidget);
  });

  testWidgets('theme and locale persist', (t) async {
    installApi(extra: {'GET *': (_) => []});
    await pumpWfm(t);
    await tapNav(t, 'Settings');
    await t.ensureVisible(find.byType(DropdownButtonFormField<AppTheme>));
    await settle(t);
    await t.tap(find.byType(DropdownButtonFormField<AppTheme>));
    await settle(t);
    await t.tap(find.text('OLED').last);
    await settle(t);
    final p = await SharedPreferences.getInstance();
    expect(p.getInt('theme'), AppTheme.oled.index);
    await t.ensureVisible(find.byType(DropdownButtonFormField<Locale?>));
    await settle(t);
    await t.tap(find.byType(DropdownButtonFormField<Locale?>));
    await settle(t);
    await t.tap(find.text('Gaeilge').last);
    await settle(t);
    expect(p.getString('locale'), 'ga');
    expect(find.textContaining('Socruithe'), findsWidgets);
  });

  testWidgets('saved theme and locale restore on boot', (t) async {
    SharedPreferences.setMockInitialValues({
      'server': 'http://test',
      'theme': 3,
      'locale': 'zh',
      'chunkMb': 16,
    });
    installApi(extra: {'GET *': (_) => []});
    await pumpWfm(t);
    final app = t.state<WfmAppState>(find.byType(WfmApp));
    expect(app.appTheme, AppTheme.oled);
    expect(app.appLocale?.languageCode, 'zh');
    expect(Api.i.chunkSize, 16 * 1048576);
  });

  testWidgets('country-coded locale serializes with underscore', (t) async {
    installApi(extra: {'GET *': (_) => []});
    await pumpWfm(t);
    t
        .state<WfmAppState>(find.byType(WfmApp))
        .setLocale(const Locale('en', 'GB'));
    final p = await SharedPreferences.getInstance();
    expect(p.getString('locale'), 'en_GB');
  });

  testWidgets('no saved theme defaults to system', (t) async {
    installApi(extra: {'GET *': (_) => []});
    await pumpWfm(t);
    expect(t.state<WfmAppState>(find.byType(WfmApp)).appTheme, AppTheme.system);
  });
}
