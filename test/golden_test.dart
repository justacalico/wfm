import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wfm/api.dart';
import 'package:wfm/l10n/app_localizations.dart';
import 'package:wfm/main.dart';
import 'package:wfm/platform.dart';
import 'package:wfm/projects.dart';
import 'package:wfm/theme.dart';
import 'package:wfm/uploads.dart';
import 'package:wfm/videos.dart';

import 'helpers.dart';

class _TolerantComparator extends LocalFileComparator {
  _TolerantComparator(Uri basedir) : super(basedir.resolve('t.dart'));

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final result = await GoldenFileComparator.compareLists(
      imageBytes,
      await getGoldenBytes(golden),
    );
    if (!result.passed && result.diffPercent < 0.005) {
      debugPrint('golden $golden diff ${result.diffPercent} tolerated');
      return true;
    }
    return result.passed;
  }
}

void main() {
  setUpAll(loadTestFonts);

  setUp(() {
    SharedPreferences.setMockInitialValues({'server': 'http://test'});
    openExternalForTesting = null;
    openEditorForTesting = null;
    pickFilesForTesting = null;
    videoThumbnailForTesting = (_) => const ColoredBox(
          color: Color(0xFF263238),
          child: Center(
            child: Icon(
              Icons.smart_display_outlined,
              color: Colors.white70,
              size: 42,
            ),
          ),
        );
    addTearDown(() => videoThumbnailForTesting = null);
    final support = Directory.systemTemp.createTempSync('wfm-golden-support');
    appSupportForTesting = support.path;
    addTearDown(() {
      appSupportForTesting = null;
      if (support.existsSync()) support.deleteSync(recursive: true);
    });
    final prev = goldenFileComparator;
    if (prev is LocalFileComparator) {
      goldenFileComparator = _TolerantComparator(prev.basedir);
      addTearDown(() => goldenFileComparator = prev);
    }
  });

  Future<void> snap(WidgetTester t, String name) async {
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/$name.png'),
    );
  }

  Future<void> tapNav(WidgetTester t, String label) =>
      t.tap(find.widgetWithText(ListTile, label).first).then((_) => settle(t));

  Future<void> pumpWfm(WidgetTester t, {Uri? uri}) async {
    await t.binding.setSurfaceSize(const Size(1280, 800));
    await t.pumpWidget(WfmApp(uri: uri));
    await settle(t);
  }

  final contentResponse = <String, dynamic>{
    'items': [
      {
        'id': 'y1',
        'userId': 'u1',
        'projectId': 'p1',
        'renderId': 'rq2',
        'accountId': 'yt1',
        'parentId': '',
        'sourcePath': 'Exports/final.mp4',
        'title': 'Final cut',
        'description': 'Finished class film',
        'privacy': 'unlisted',
        'showOnWfm': true,
        'status': 'published',
        'progress': 1,
        'error': '',
        'videoId': 'videoabc',
        'thumbnailMime': '',
        'thumbnailSize': 0,
        'attempts': 0,
        'createdAt': 1700000000,
        'updatedAt': 1700000000,
        'finishedAt': 1700000000,
        'provider': 'youtube',
        'accountTitle': 'Class channel',
        'accountAvatarUrl': '',
        'external': false,
        'platformUrl': 'https://youtu.be/videoabc',
      },
      {
        'id': 'y2',
        'userId': 'u1',
        'projectId': 'p1',
        'renderId': 'rq2',
        'accountId': 'yt2',
        'parentId': 'y1',
        'sourcePath': 'Exports/final.mp4',
        'title': 'Final cut',
        'description': 'Finished class film',
        'privacy': 'public',
        'showOnWfm': false,
        'status': 'published',
        'progress': 1,
        'error': '',
        'videoId': 'videocopy',
        'thumbnailMime': '',
        'thumbnailSize': 0,
        'attempts': 0,
        'createdAt': 1700000100,
        'updatedAt': 1700000100,
        'finishedAt': 1700000100,
        'provider': 'youtube',
        'accountTitle': 'Second channel',
        'accountAvatarUrl': '',
        'external': false,
        'platformUrl': 'https://youtu.be/videocopy',
      },
      {
        'id': 'y3',
        'userId': 'u1',
        'projectId': '',
        'renderId': '',
        'accountId': 'yt1',
        'parentId': '',
        'sourcePath': '',
        'title': 'Older channel upload',
        'description': 'Uploaded before WFM',
        'privacy': 'public',
        'showOnWfm': false,
        'status': 'published',
        'progress': 1,
        'error': '',
        'videoId': 'outsidevideo',
        'thumbnailMime': '',
        'thumbnailSize': 0,
        'attempts': 0,
        'createdAt': 1699990000,
        'updatedAt': 1699990000,
        'finishedAt': 1699990000,
        'provider': 'youtube',
        'accountTitle': 'Class channel',
        'accountAvatarUrl': '',
        'external': true,
        'platformUrl': 'https://youtu.be/outsidevideo',
      },
    ],
    'accounts': [
      {
        'id': 'yt1',
        'provider': 'youtube',
        'externalId': 'channel1',
        'externalTitle': 'Class channel',
        'avatarUrl': '',
        'connectedAt': 1699900000,
      },
      {
        'id': 'yt2',
        'provider': 'youtube',
        'externalId': 'channel2',
        'externalTitle': 'Second channel',
        'avatarUrl': '',
        'connectedAt': 1699900100,
      },
    ],
    'providers': [
      {'id': 'youtube', 'configured': true},
    ],
    'synced': 1,
  };

  final shellData = <String, dynamic>{
    'GET /api/folders': (_) => [
          {'id': 'f1', 'name': 'Class work'},
        ],
    'GET /api/assignments': (_) => [
          {
            'id': 'a1',
            'projectId': 'p1',
            'projectName': 'Short Film',
            'teacherName': 'Mr. Doe',
            'dueAt': 1700000000,
            'createdAt': 1699990000,
            'status': 'draft',
            'copy': {
              'projectId': 'p1',
              'assignmentId': 'a1',
              'studentId': 'u1',
              'submissions': 1,
            },
          },
        ],
    'GET /api/shares': (_) => [
          {
            'id': 'sh1',
            'projectId': 'p9',
            'projectName': 'Group doc',
            'inviterUsername': 'bob',
            'level': 'view',
            'status': 'pending',
            'createdAt': 1700000000,
          },
          {
            'id': 'sh2',
            'projectId': 'p8',
            'projectName': 'Shared film',
            'inviterUsername': 'carol',
            'level': 'edit',
            'status': 'accepted',
            'createdAt': 1700000000,
          },
        ],
    'GET /api/renders': (_) => [
          {
            'id': 'rq1',
            'projectId': 'p1',
            'projectName': 'Short Film',
            'userId': 'u1',
            'status': 'running',
            'statusText': 'Encoding frames',
            'outputName': 'final-cut',
            'progress': .62,
            'error': '',
            'createdAt': 1700000000,
          },
          {
            'id': 'rq2',
            'projectId': 'p1',
            'projectName': 'Short Film',
            'userId': 'u1',
            'status': 'done',
            'statusText': '',
            'outputName': 'review-copy',
            'progress': 1,
            'error': '',
            'createdAt': 1699999000,
          },
          {
            'id': 'rq3',
            'projectId': 'p1',
            'projectName': 'Short Film',
            'userId': 'u1',
            'status': 'failed',
            'statusText': '',
            'outputName': 'classroom-cut',
            'progress': 0,
            'error': 'ffmpeg exited with status 1',
            'createdAt': 1699998000,
          },
        ],
    'GET /api/notifications': (_) => {
          'unread': 1,
          'list': [
            {
              'id': 'n1',
              'kind': 'share_invite',
              'payload': {'from': 'bob', 'projectName': 'Group doc'},
              'createdAt': 1700000000,
              'readAt': 0,
            },
            {
              'id': 'n2',
              'kind': 'render_done',
              'payload': {'name': 'final.mp4', 'projectName': 'Short Film'},
              'createdAt': 1699999000,
              'readAt': 1,
            },
            {
              'id': 'n3',
              'kind': 'comment',
              'payload': {'from': 'carol', 'projectName': 'Short Film'},
              'createdAt': 1699998000,
              'readAt': 1,
            },
          ],
        },
    'GET /api/projects/p1/progress': (_) => {
          'items': [
            {
              'id': 'plan',
              'title': 'Plan',
              'done': false,
              'children': [
                {
                  'id': 'script',
                  'title': 'Script',
                  'done': true,
                  'children': []
                },
                {
                  'id': 'boards',
                  'title': 'Boards',
                  'done': false,
                  'children': []
                },
              ],
            },
            {'id': 'film', 'title': 'Film', 'done': false, 'children': []},
          ],
        },
    'GET /api/me/progress-template': (_) => {'items': []},
    'GET /api/projects/p1/comments': (_) => [
          {
            'id': 'c1',
            'userId': 'u2',
            'username': 'bob',
            'displayName': 'Bob',
            'body': 'Establishing shot runs long',
            'createdAt': 1700000000,
          },
          {
            'id': 'c2',
            'userId': 'u1',
            'username': 'ada',
            'displayName': 'Ada Lovelace',
            'body': 'Will trim it today',
            'createdAt': 1700000100,
            'editedAt': 1700000200,
          },
        ],
    'GET /api/sessions': (_) => [
          {
            'id': 's1',
            'ua': 'Firefox on Linux',
            'ip': '10.0.0.5',
            'current': true,
            'lastSeen': 1700000000,
          },
          {
            'id': 's2',
            'ua': 'Chrome on Windows',
            'ip': '10.0.0.9',
            'current': false,
            'lastSeen': 1699990000,
          },
        ],
    'GET /api/shortcuts/catalog': (_) => [
          {
            'id': 'play',
            'label': 'Play / pause',
            'category': 'Playback',
            'menu': ['Playback'],
            'shortcuts': [
              {'keys': 'Space'},
            ],
          },
          {
            'id': 'split',
            'label': 'Split clip',
            'category': 'Edit',
            'menu': ['Edit', 'Clip'],
            'shortcuts': [
              {'keys': 'S'},
              {'keys': 'B', 'panel': 'Timeline'},
            ],
          },
          {
            'id': 'save',
            'label': 'Save project',
            'category': 'File',
            'menu': ['File'],
            'shortcuts': [
              {'keys': 'Cmd+S'},
            ],
          },
        ],
    'GET /api/shortcuts': (_) => {
          'bindings': {'play': 'P'},
        },
    'GET /api/auto-shares': (_) => [
          {
            'id': 'as1',
            'inviteeId': 'u9',
            'inviteeUsername': 'sam',
            'inviteeName': '',
            'level': 'view',
            'createdAt': 1700000000,
          },
        ],
    'GET /api/videos': (_) => [
          {
            'id': 'v1',
            'userId': 'u2',
            'projectId': 'p8',
            'title': 'Robot film',
            'description': 'A robot movie',
            'privacy': 'unlisted',
            'showOnWfm': true,
            'status': 'published',
            'progress': 1,
            'videoId': 'videoabc',
            'createdAt': 1700000000,
            'updatedAt': 1700000000,
            'finishedAt': 1700000000,
            'ownerUsername': 'bob',
            'ownerName': 'Bob',
            'ownerAvatar': '',
            'projectName': 'Science Film',
          },
        ],
    'POST /api/content/sync': (_) => contentResponse,
    'GET /api/content': (_) => contentResponse,
    'GET /api/youtube/uploads': (_) => [
          {
            'id': 'y1',
            'userId': 'u1',
            'projectId': 'p1',
            'renderId': 'rq2',
            'sourcePath': 'Exports/final.mp4',
            'title': 'Final cut',
            'description': 'Finished class film',
            'privacy': 'unlisted',
            'showOnWfm': true,
            'status': 'published',
            'progress': 1,
            'videoId': 'videoabc',
            'createdAt': 1700000000,
            'updatedAt': 1700000000,
            'finishedAt': 1700000000,
          },
        ],
  };

  Future<void> tour(WidgetTester t, String dir) async {
    Api.i = Api(
      FakeClient({
        'GET /api/setup': (_) => {'needsSetup': true},
      }),
    );
    await pumpWfm(t);
    await snap(t, '$dir/setup');
    await t.pumpWidget(const SizedBox());

    Api.i = Api(
      FakeClient({
        'GET /api/setup': (_) => {'needsSetup': false},
        'GET /api/me': (_) => http.Response('{"error":"x"}', 401),
      }),
    );
    await pumpWfm(t);
    await snap(t, '$dir/login');
    await t.pumpWidget(const SizedBox());

    Api.i = Api(
      FakeClient({
        'GET /api/setup': (_) => http.Response('{"error":"down"}', 500),
      }),
    );
    await pumpWfm(t);
    await snap(t, '$dir/gate_error');
    await t.pumpWidget(const SizedBox());

    Api.i = Api(
      FakeClient({
        'GET /api/invites/abc': (_) => {
              'role': 'student',
              'username': '',
              'name': '',
            },
      }),
    );
    await pumpWfm(t, uri: Uri.parse('/invite/abc'));
    await snap(t, '$dir/invite');
    await t.pumpWidget(const SizedBox());

    Api.i = Api(
      FakeClient({
        'GET /api/link/tok': (_) => {
              'name': 'Short Film exports',
              'scope': 'renders',
              'files': [
                {'path': 'final.mp4', 'size': 2048},
                {'path': 'scene2.mp4', 'size': 4096},
              ],
            },
      }),
    );
    await pumpWfm(t, uri: Uri.parse('/link/tok'));
    await snap(t, '$dir/link');
    await t.pumpWidget(const SizedBox());

    installApi(extra: shellData);
    await pumpWfm(t);
    await snap(t, '$dir/home');

    await tapNav(t, 'Queue');
    await snap(t, '$dir/render_queue');
    await t.tapAt(const Offset(1270, 400));
    await settle(t);

    await tapNav(t, 'Projects');
    await snap(t, '$dir/projects');

    await t.tap(find.text('Short Film'));
    await settle(t);
    await snap(t, '$dir/project_files');
    await t.tap(find.text('Progress'));
    await settle(t);
    await snap(t, '$dir/project_progress');
    await t.tap(find.text('Renders'));
    await settle(t);
    await snap(t, '$dir/project_renders');
    await t.tap(find.text('Comments'));
    await settle(t);
    await snap(t, '$dir/project_comments');

    await tapNav(t, 'Shared with me');
    await snap(t, '$dir/shared');
    await tapNav(t, 'Notifications');
    await snap(t, '$dir/notifications');
    await tapNav(t, 'Videos');
    await snap(t, '$dir/videos_browse');
    await tapNav(t, 'Publishing');
    await snap(t, '$dir/content');

    await tapNav(t, 'Manage');
    await snap(t, '$dir/manage_accounts');
    await t.tap(find.text('Activity'));
    await settle(t);
    await snap(t, '$dir/manage_audit');
    await t.tap(find.text('Render nodes'));
    await settle(t);
    await snap(t, '$dir/manage_nodes');

    await tapNav(t, 'Settings');
    await snap(t, '$dir/settings');
    await t.tap(find.text('Sessions'));
    await settle(t);
    await snap(t, '$dir/sessions');

    await t.pumpWidget(const SizedBox());
    await pumpWfm(t);
    await tapNav(t, 'Settings');
    await t.ensureVisible(find.text('FilmCraft shortcuts'));
    await t.tap(find.text('FilmCraft shortcuts'));
    await settle(t);
    await snap(t, '$dir/shortcuts');

    await t.pumpWidget(const SizedBox());
    await pumpWfm(t);
    await tapNav(t, 'Settings');
    await t.drag(find.byType(Scrollable).last, const Offset(0, -300));
    await settle(t);
    await t.tap(find.text('ScriptCraft shortcuts'));
    await settle(t);
    await snap(t, '$dir/shortcuts_scriptcraft');
    await t.pumpWidget(const SizedBox());
  }

  for (final (dir, theme) in [
    ('light', AppTheme.light),
    ('dark', AppTheme.dark),
    ('oled', AppTheme.oled),
  ]) {
    testWidgets('$dir pages', (t) async {
      SharedPreferences.setMockInitialValues({
        'server': 'http://test',
        'theme': theme.index,
      });
      await tour(t, dir);
    });
  }

  testWidgets('web downloads page and editor notice', (t) async {
    isNativeAppForTesting = false;
    addTearDown(() => isNativeAppForTesting = null);
    openEditorForTesting = (_) {};
    for (final (dir, theme) in [
      ('light', AppTheme.light),
      ('dark', AppTheme.dark),
      ('oled', AppTheme.oled),
    ]) {
      SharedPreferences.setMockInitialValues({
        'server': 'http://test',
        'theme': theme.index,
      });
      installApi(
        extra: {
          ...shellData,
          'GET /api/downloads': (_) => {
                'tag': 'v0.54.1',
                'url': 'https://rel',
                'assets': [
                  {
                    'name': 'wfm-desktop-0.54.1-linux-x86_64.tar.gz',
                    'url': 'u1'
                  },
                  {'name': 'wfm-desktop-0.54.1-linux-x86_64.rpm', 'url': 'u2'},
                  {'name': 'wfm-desktop-0.54.1-linux-x86_64.deb', 'url': 'u3'},
                  {
                    'name': 'wfm-desktop-0.54.1-linux-aarch64.tar.gz',
                    'url': 'u4'
                  },
                  {'name': 'wfm-desktop-0.54.1-linux-aarch64.rpm', 'url': 'u5'},
                  {'name': 'wfm-desktop-0.54.1-linux-aarch64.deb', 'url': 'u6'},
                  {
                    'name': 'wfm-desktop-0.54.1-macos-arm64.tar.gz',
                    'url': 'u7'
                  },
                  {'name': 'wfm-desktop-0.54.1-windows-x64.zip', 'url': 'u8'},
                  {
                    'name': 'wfm-desktop-0.54.1-windows-x64-setup.exe',
                    'url': 'u9'
                  },
                  {'name': 'wfm-0.54.1-android.apk', 'url': 'u10'},
                  {'name': 'wfm-0.54.1-android.aab', 'url': 'u11'},
                  {'name': 'wfm-0.54.1-ios-unsigned.ipa', 'url': 'u12'},
                  {'name': 'wfm-0.54.1-web.zip', 'url': 'u13'},
                ],
              },
        },
      );
      await pumpWfm(t);
      await tapNav(t, 'Settings');
      await t.tap(find.widgetWithText(ListTile, 'Downloads'));
      await settle(t);
      await snap(t, '$dir/downloads');
      await t.pageBack();
      await settle(t);
      await tapNav(t, 'Projects');
      await t.tap(find.text('Edit'));
      await settle(t);
      if (find.text('Cancel export and open').evaluate().isNotEmpty) {
        await t.tap(find.text('Cancel export and open'));
        await settle(t);
      }
      await snap(t, '$dir/web_editor_notice');
      await t.tap(find.text('Open in browser'));
      await settle(t);
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('locale and narrow variants', (t) async {
    installApi(extra: shellData);
    SharedPreferences.setMockInitialValues({
      'server': 'http://test',
      'locale': 'zh',
    });
    await pumpWfm(t);
    await snap(t, 'light/home_zh');
    await t.pumpWidget(const SizedBox());

    SharedPreferences.setMockInitialValues({'server': 'http://test'});
    installApi(extra: shellData);
    await t.binding.setSurfaceSize(const Size(420, 800));
    await t.pumpWidget(const WfmApp());
    await settle(t);
    await snap(t, 'light/home_narrow');
    await t.pumpWidget(const SizedBox());
  });
  UploadJob goldenUpload(
    String name,
    int total,
    int state, {
    int sent = 0,
    Object? error,
  }) {
    final j = UploadJob('p1', name, total, (p) async {});
    j.sent = sent;
    j.state = state;
    j.error = error;
    return j;
  }

  List<UploadJob> seventyUploads() {
    const mb = 1024 * 1024;
    final jobs = <UploadJob>[
      for (var i = 1; i <= 23; i++)
        goldenUpload('take-$i.mov', (70 + i) * mb, 2),
      goldenUpload('take-24.mov', 118 * mb, 3, error: 'Not enough storage'),
      goldenUpload('take-25.mov', 96 * mb, 1, sent: 42 * mb),
      for (var i = 26; i <= 70; i++)
        goldenUpload('take-$i.mov', (80 + i) * mb, 0),
    ];
    return jobs;
  }

  ThemeData uploadTheme(AppTheme theme) => wfmThemeData(
        theme == AppTheme.light ? Brightness.light : Brightness.dark,
        oled: theme == AppTheme.oled,
      );

  Future<void> pumpUploadPage(WidgetTester t, AppTheme theme, Size size) async {
    await t.binding.setSurfaceSize(null);
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1.0;
    final api = installApi(extra: shellData);
    api.uploads.jobs.addAll(seventyUploads());
    final project = Project.fromJson({
      'id': 'p1',
      'name': 'short-film',
      'displayName': 'Short Film',
      'createdAt': 1700000000,
    });
    await t.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        supportedLocales: appLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        theme: uploadTheme(theme),
        home: Scaffold(body: FilesTab(project: project)),
      ),
    );
    await settle(t);
    await t.tap(find.text('23 of 70 uploaded'));
    await settle(t);
  }

  for (final (dir, theme) in [
    ('light', AppTheme.light),
    ('dark', AppTheme.dark),
    ('oled', AppTheme.oled),
  ]) {
    testWidgets('$dir upload dialog desktop', (t) async {
      addTearDown(t.view.reset);
      await pumpUploadPage(t, theme, const Size(1280, 800));
      expect(find.byType(Dialog), findsOneWidget);
      await snap(t, '$dir/uploads_desktop');
    });

    testWidgets('$dir upload sheet phone', (t) async {
      addTearDown(t.view.reset);
      await pumpUploadPage(t, theme, const Size(420, 800));
      expect(find.byType(Dialog), findsNothing);
      await snap(t, '$dir/uploads_phone');
    });
  }
}
