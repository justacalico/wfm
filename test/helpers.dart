import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wfm/api.dart';
import 'package:wfm/connect.dart';
import 'package:wfm/l10n/app_localizations.dart';
import 'package:wfm/main.dart';
import 'package:wfm/privacy.dart';

class FakeClient extends MockClient {
  FakeClient(Map<String, dynamic Function(http.Request)> routes)
      : super((req) async {
          lastRequest = req;
          appVersionForTesting = '1.2.3';
          final key = '${req.method} ${req.url.path}';
          final f = routes[key] ??
              (req.url.path == '/api/version'
                  ? (_) => {'version': '1.2.3'}
                  : null) ??
              routes['${req.method} *'];
          if (f == null) {
            return http.Response(jsonEncode({'error': 'no route $key'}), 404);
          }
          final v = await f(req);
          if (v is http.Response) return v;
          return http.Response.bytes(
            utf8.encode(jsonEncode(v)),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        });
}

http.Request? lastRequest;

Map<String, dynamic Function(http.Request)> apiRoutes(
  Map<String, dynamic> canned,
) {
  return {
    for (final e in canned.entries)
      '${e.key.split(' ').first} ${e.key.split(' ').last}': (req) {
        lastRequest = req;
        final v = canned[e.key];
        if (v is int) return http.Response('{"error":"forced"}', v);
        return v;
      },
  };
}

const userJson = {
  'id': 'u1',
  'username': 'ada',
  'displayName': 'Ada Lovelace',
  'role': 'owner',
  'studentId': 'S42',
  'note': '',
  'disabled': false,
  'createdAt': 1700000000,
  'lastLogin': 1700000100,
};

FakeClient sessionClient({Map<String, dynamic> extra = const {}}) =>
    FakeClient({
      'GET /api/setup': (_) => {'needsSetup': false},
      'GET /api/me': (_) => {'csrf': 'tok', 'user': userJson},
      'GET /api/roles': (_) => {
            'creatable': ['student', 'mod', 'teacher'],
            'canManage': true,
            'canAudit': true,
          },
      'GET /api/version': (_) => {
            'version': '1.2.3',
            'allowOutdatedWebClients': false,
            'allowOutdatedDesktopClients': false,
            'allowOutdatedMobileClients': true,
          },
      'GET /api/settings': (_) => {
            'trustedProxies': '10.0.0.0/8, 172.16.0.1',
            'allowOutdatedWebClients': false,
            'allowOutdatedDesktopClients': false,
            'allowOutdatedMobileClients': true,
          },
      'PUT /api/settings': (_) => {'ok': true},
      'GET /api/projects/p1/proxy-status': (_) => {
            'policy': 'user',
            'generating': <String>[],
          },
      'GET /api/projects': (_) => [
            {
              'id': 'p1',
              'name': 'short-film',
              'displayName': 'Short Film',
              'createdAt': 1700000000,
            },
          ],
      'GET /api/folders': (_) => [],
      'GET /api/projects/p1': (_) => {
            'id': 'p1',
            'name': 'short-film',
            'displayName': 'Short Film',
            'ownerId': 'u1',
            'ownerName': 'Ada Lovelace',
            'access': 'edit',
            'createdAt': 1700000000,
          },
      'GET /api/projects/p1/files': (req) =>
          req.url.queryParameters['path'] == 'Exports'
              ? [
                  {
                    'name': 'final.mp4',
                    'path': 'Exports/final.mp4',
                    'type': 'file',
                    'size': 2048,
                    'modified': 1700000000,
                  },
                ]
              : [
                  {'name': 'Raw', 'path': 'Raw', 'type': 'dir'},
                  {
                    'name': 'clip.mp4',
                    'path': 'clip.mp4',
                    'type': 'file',
                    'size': 2048,
                    'modified': 1700000000,
                  },
                  {
                    'name': 'song.mp3',
                    'path': 'song.mp3',
                    'type': 'file',
                    'size': 512,
                    'modified': 0,
                  },
                  {
                    'name': 'poster.png',
                    'path': 'poster.png',
                    'type': 'file',
                    'size': 99,
                    'modified': 1,
                  },
                  {
                    'name': 'notes.txt',
                    'path': 'notes.txt',
                    'type': 'file',
                    'size': 10,
                    'modified': 0,
                  },
                ],
      'GET /api/renders': (_) => <dynamic>[],
      'GET /api/review/turned-in': (_) => [
            {
              'assignmentId': 'a1',
              'assignmentName': 'Documentary',
              'projectId': 'p1',
              'projectName': 'Short Film',
              'studentId': 'u2',
              'studentUsername': 'bob',
              'studentName': 'Bob',
              'classId': 'c1',
              'className': 'Film 1',
              'teacherId': 't1',
              'teacherName': 'Teacher One',
              'status': 'submitted',
              'submittedAt': 1700000000,
              'submissions': 1,
              'late': true,
              'exportPath': 'Exports/final.mp4',
            },
            {
              'assignmentId': 'a2',
              'assignmentName': 'Trailer',
              'projectId': 'p2',
              'projectName': 'Trailer',
              'studentId': 'u3',
              'studentUsername': 'cyd',
              'studentName': '',
              'classId': '',
              'className': '',
              'teacherId': 't2',
              'teacherName': 'Teacher Two',
              'status': 'reviewed',
              'submittedAt': 0,
              'submissions': 2,
              'exportPath': '',
            },
          ],
      'GET /api/review/final-cuts': (_) => [
            {
              'projectId': 'p3',
              'projectName': 'Finished Cut',
              'studentId': 'u2',
              'studentUsername': 'bob',
              'studentName': 'Bob',
              'classId': 'c2',
              'className': 'Film 2',
              'teacherId': 't1',
              'teacherName': 'Teacher One',
              'finalState': 'final',
              'finalAt': 1700000000,
              'exportPath': 'Exports/final.mp4',
            },
            {
              'projectId': 'p4',
              'projectName': 'Approved Cut',
              'studentId': 'u3',
              'studentUsername': 'cyd',
              'studentName': '',
              'classId': 'c2',
              'className': 'Film 2',
              'teacherId': 't1',
              'teacherName': 'Teacher One',
              'finalState': 'approved',
              'finalAt': 1700000000,
              'exportPath': '',
            },
          ],
      'POST /api/renders/r2/cancel': (_) => {'ok': true},
      'GET /api/projects/p1/renders': (_) => [
            {
              'id': 'r1',
              'status': 'done',
              'outputName': 'final',
              'worker': 'local',
              'createdAt': 1700000000,
              'finishedAt': 1700000060,
            },
            {
              'id': 'r2',
              'status': 'running',
              'outputName': 'scene2.mp4',
              'progress': 0.5,
              'worker': '',
              'createdAt': 1700000000,
            },
            {
              'id': 'r3',
              'status': 'failed',
              'outputName': 'bad',
              'error': 'ffmpeg exploded',
              'worker': 'n1',
              'createdAt': 0,
            },
            {
              'id': 'r4',
              'status': 'canceled',
              'outputName': 'nope',
              'worker': '',
              'createdAt': 0,
            },
            {
              'id': 'r5',
              'status': 'queued',
              'outputName': 'wait',
              'worker': '',
              'createdAt': 0,
            },
          ],
      'GET /api/accounts': (_) => [
            userJson,
            {
              'id': 'u2',
              'username': 'bob',
              'role': 'student',
              'disabled': true
            },
          ],
      'GET /api/audit': (_) => [
            {
              'ts': 1700000000,
              'actorName': 'Ada',
              'action': 'login',
              'target': '',
              'detail': 'ok',
            },
            {
              'ts': 0,
              'actorName': 'Bob',
              'action': 'upload',
              'target': 'clip.mp4',
              'detail': '',
            },
          ],
      'GET /api/nodes': (_) => [
            {
              'id': 'internal',
              'name': 'local-0',
              'disabled': true,
              'createdAt': 0,
              'lastSeen': 0,
              'internal': true,
              'formats': [
                {
                  'id': 'h264',
                  'label': 'H.264',
                  'extension': 'mp4',
                  'video': true,
                  'audio': true,
                  'imageSequence': false,
                  'available': true,
                },
                {
                  'id': 'hevc',
                  'label': 'H.265 (HEVC)',
                  'extension': 'mp4',
                  'video': true,
                  'audio': true,
                  'imageSequence': false,
                  'available': false,
                },
              ],
              'formatsError': '',
              'formatsAt': 1700000000,
            },
            {
              'id': 'n1',
              'name': 'render-box',
              'disabled': false,
              'createdAt': 0,
              'lastSeen': 1700000000,
              'formats': [],
              'formatsError': 'filmcraft-cli missing',
              'formatsAt': 1700000000,
            },
            {
              'id': 'n2',
              'name': 'laptop',
              'disabled': true,
              'createdAt': 0,
              'lastSeen': 9999999999,
              'disabledAt': 1700000000,
              'formats': [],
              'formatsError': '',
              'formatsAt': 1700000000,
            },
            {
              'id': 'n3',
              'name': 'workstation',
              'disabled': false,
              'createdAt': 0,
              'lastSeen': DateTime.now().millisecondsSinceEpoch ~/ 1000,
              'formats': [
                {
                  'id': 'prores',
                  'label': 'Apple ProRes',
                  'extension': 'mov',
                  'video': true,
                  'audio': true,
                  'imageSequence': false,
                  'available': true,
                },
              ],
              'formatsError': '',
              'formatsAt': 1700000000,
            },
          ],
      'GET /api/providers/youtube': (_) => {
            'configured': true,
            'connected': false,
            'channelTitle': '',
          },
      'GET /api/youtube/uploads': (_) => <dynamic>[],
      'GET /api/videos': (_) => <dynamic>[],
      'POST /api/youtube/disconnect': (_) => {'ok': true},
      'POST *': (_) => {'ok': true},
      'PATCH *': (_) => {'ok': true},
      'PUT *': (_) => {'ok': true},
      'DELETE *': (_) => {'ok': true},
      ...extra,
    });

Api installApi({Map<String, dynamic> extra = const {}}) {
  final api = Api(sessionClient(extra: extra))
    ..csrf = 'tok'
    ..user = User.fromJson(userJson)
    ..caps = Caps.fromJson({
      'creatable': ['student', 'mod', 'teacher'],
      'canManage': true,
      'canAudit': true,
    });
  Api.i = api;
  Privacy.enabled = false;
  return api;
}

Future<void> settle(WidgetTester t, [int n = 10]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

Future<void> loadTestFonts() async {
  final reg = await rootBundle.load('assets/fonts/NotoSans-Regular.ttf');
  final bold = await rootBundle.load('assets/fonts/NotoSans-Bold.ttf');
  final loader = FontLoader('Noto Sans')
    ..addFont(Future.value(reg.buffer.asByteData()))
    ..addFont(Future.value(bold.buffer.asByteData()));
  await loader.load();
  final sc = await rootBundle.load('assets/fonts/NotoSansSC-Regular.ttf');
  final scLoader = FontLoader('Noto Sans SC')
    ..addFont(Future.value(sc.buffer.asByteData()));
  await scLoader.load();
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root != null) {
    final icons = File(
      '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    );
    if (icons.existsSync()) {
      final iconLoader = FontLoader('MaterialIcons')
        ..addFont(Future.value(icons.readAsBytesSync().buffer.asByteData()));
      await iconLoader.load();
    }
  }
}

Widget testApp(
  Widget home, {
  Locale? locale,
  ThemeMode mode = ThemeMode.light,
}) {
  return MaterialApp(
    locale: locale,
    supportedLocales: appLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    theme: ThemeData(
      fontFamily: 'Noto Sans',
      fontFamilyFallback: const ['Noto Sans SC'],
    ),
    themeMode: mode,
    home: home,
  );
}
