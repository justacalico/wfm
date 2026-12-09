import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wfm/api.dart';
import 'package:wfm/main.dart';
import 'package:wfm/platform.dart';
import 'package:wfm/render_queue.dart';

import 'helpers.dart';

Map<String, dynamic> renderJob({
  required String id,
  required String status,
  String output = 'export',
  String? projectName,
  String statusText = '',
  double progress = 0,
  String error = '',
  int createdAt = 1700000000,
}) =>
    {
      'id': id,
      'projectId': 'p1',
      if (projectName != null) 'projectName': projectName,
      'userId': 'u1',
      'status': status,
      'statusText': statusText,
      'outputName': output,
      'progress': progress,
      'error': error,
      'createdAt': createdAt,
    };

Map<String, dynamic> uploadJson({
  required String renderId,
  String sourcePath = 'Exports/final.mp4',
  String title = 'final',
  String description = '',
  String privacy = 'private',
  String videoId = '',
  String status = 'queued',
  double progress = 0,
  int createdAt = 0,
  int updatedAt = 0,
  int finishedAt = 0,
}) =>
    {
      'id': 'y-$renderId',
      'userId': 'u1',
      'projectId': 'p1',
      'renderId': renderId,
      'sourcePath': sourcePath,
      'title': title,
      'description': description,
      'privacy': privacy,
      'status': status,
      'progress': progress,
      'error': '',
      'videoId': videoId,
      'attempts': 0,
      'createdAt': createdAt,
      'updatedAt': updatedAt,
      'finishedAt': finishedAt,
    };

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'server': 'http://test'});
    openExternalForTesting = null;
  });

  tearDown(() => openExternalForTesting = null);

  Widget host() => const Scaffold(
          body: Row(children: [
        SizedBox(
            width: 240,
            child: Column(children: [Spacer(), RenderQueueButton()])),
        Spacer()
      ]));

  Future<void> pumpQueue(WidgetTester t, {Size? size}) async {
    final child = host();
    await t.pumpWidget(testApp(size == null
        ? child
        : MediaQuery(data: MediaQueryData(size: size), child: child)));
    await settle(t);
  }

  Future<void> openQueue(WidgetTester t) async {
    await t.tap(find.widgetWithText(ListTile, 'Queue'));
    await settle(t);
  }

  test('sortedQueueJobs uses render and YouTube activity', () {
    RenderJob job(String id, int createdAt, [int finishedAt = 0]) =>
        RenderJob.fromJson(
            renderJob(id: id, status: 'done', output: id, createdAt: createdAt)
              ..['finishedAt'] = finishedAt);
    YouTubeUpload upload(String renderId, int updatedAt) =>
        YouTubeUpload.fromJson(
            uploadJson(renderId: renderId, updatedAt: updatedAt));

    expect(
        sortedQueueJobs([job('older', 100), job('newer', 200)], const [])
            .map((j) => j.id),
        ['newer', 'older']);
    expect(
        sortedQueueJobs([
          job('older', 100),
          job('newer', 200)
        ], [
          upload('older', 300),
          upload('', 500),
        ]).map((j) => j.id),
        ['older', 'newer']);
    expect(
        sortedQueueJobs([job('done', 100, 400), job('newer', 200)], const [])
            .first
            .id,
        'done');
    expect(
        sortedQueueJobs([job('b', 100), job('a', 100)], const [])
            .map((j) => j.id),
        ['a', 'b']);
  });

  testWidgets('wide flyout shows jobs, actions, and reopens', (t) async {
    var canceled = 0;
    String? opened;
    openExternalForTesting = (u) => opened = u;
    installApi(extra: {
      'GET /api/renders': (_) => [
            renderJob(
                id: 'r1',
                status: 'running',
                output: 'scene',
                projectName: 'Short Film',
                statusText: 'Encoding frames',
                progress: .45),
            renderJob(
                id: 'r2',
                status: 'queued',
                output: 'waiting',
                projectName: 'Short Film'),
            renderJob(
                id: 'r3',
                status: 'done',
                output: 'final',
                projectName: 'Short Film'),
            renderJob(
                id: 'r4',
                status: 'failed',
                output: 'broken',
                projectName: 'Short Film',
                error: 'ffmpeg exploded'),
            renderJob(
                id: 'r5',
                status: 'canceled',
                output: 'stopped',
                projectName: 'Short Film'),
            renderJob(
                id: 'r6', status: 'mystery', output: 'unknown', createdAt: 0),
          ],
      'GET /api/projects/p1/files': (_) => [
            {
              'name': 'final.mp4',
              'path': 'Exports/final.mp4',
              'type': 'file',
              'size': 20
            },
            {
              'name': 'final.srt',
              'path': 'Exports/final.srt',
              'type': 'file',
              'size': 3
            },
          ],
      'POST /api/renders/r1/cancel': (_) {
        canceled++;
        return {'ok': true};
      },
    });
    await pumpQueue(t);
    expect(
        find.descendant(
            of: find.byType(RenderQueueButton), matching: find.text('2')),
        findsOneWidget);

    await openQueue(t);
    expect(find.textContaining('Encoding frames'), findsOneWidget);
    expect(find.text('ffmpeg exploded'), findsOneWidget);
    expect(find.text('unknown'), findsOneWidget);
    expect(find.text('p1'), findsOneWidget);

    await t.tap(find.byIcon(Icons.download));
    await settle(t);
    expect(opened, contains('Exports%2Ffinal.mp4'));

    await t.tap(find.byIcon(Icons.stop).first);
    await settle(t);
    expect(canceled, 1);

    await t.tap(find.text('final'));
    await settle(t);
    expect(find.textContaining('Encoding frames'), findsNothing);

    await openQueue(t);
    expect(find.textContaining('Encoding frames'), findsOneWidget);
    await t.tapAt(const Offset(790, 20));
    await settle(t);
    expect(find.textContaining('Encoding frames'), findsNothing);

    await openQueue(t);
    await t.pump(const Duration(seconds: 5));
    await settle(t, 2);
    await t.pumpWidget(const SizedBox());
    await settle(t, 2);
  });

  testWidgets('narrow sheet retries errors and closes outside', (t) async {
    await t.binding.setSurfaceSize(const Size(500, 800));
    addTearDown(() => t.binding.setSurfaceSize(null));
    var failing = true;
    var loads = 0;
    installApi(extra: {
      'GET /api/renders': (_) {
        loads++;
        return failing
            ? http.Response('{"error":"offline"}', 500)
            : <dynamic>[];
      },
    });
    await pumpQueue(t, size: const Size(500, 800));
    await openQueue(t);
    expect(find.text("Couldn't load render jobs."), findsOneWidget);
    expect(find.byType(BottomSheet), findsOneWidget);
    final sheet = t.getRect(find.byType(BottomSheet));
    expect(sheet.left, 0);
    expect(sheet.bottom, 800);

    failing = false;
    await t.tap(find.text('Retry'));
    await settle(t);
    expect(find.text('No render jobs yet.'), findsOneWidget);

    await t.tap(find.byIcon(Icons.refresh));
    await settle(t);
    expect(loads, greaterThan(2));

    await t.tapAt(const Offset(4, 4));
    await settle(t);
    expect(find.text('No render jobs yet.'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('narrow sheet closes cleanly when the button disappears',
      (t) async {
    await t.binding.setSurfaceSize(const Size(500, 800));
    addTearDown(() => t.binding.setSurfaceSize(null));
    installApi(extra: {'GET /api/renders': (_) => <dynamic>[]});
    final shown = ValueNotifier(true);
    await t.pumpWidget(testApp(MediaQuery(
      data: const MediaQueryData(size: Size(500, 800)),
      child: ValueListenableBuilder<bool>(
        valueListenable: shown,
        builder: (context, value, _) =>
            value ? host() : const Scaffold(body: Text('gone')),
      ),
    )));
    await settle(t);
    await openQueue(t);
    expect(find.byType(BottomSheet), findsOneWidget);

    shown.value = false;
    await settle(t);
    expect(find.byType(BottomSheet), findsNothing);
    shown.dispose();
  });

  testWidgets('clear queue removes non-running jobs after confirmation',
      (t) async {
    final jobs = [
      renderJob(id: 'r1', status: 'running', output: 'active'),
      renderJob(id: 'r2', status: 'done', output: 'done'),
      renderJob(id: 'r3', status: 'failed', output: 'failed'),
      renderJob(id: 'r4', status: 'canceled', output: 'canceled'),
    ];
    final deleted = <String>[];
    final uploads = [
      uploadJson(renderId: 'r2', status: 'uploading', progress: .4),
    ];
    installApi(extra: {
      'GET /api/renders': (_) => jobs,
      'GET /api/youtube/uploads': (_) => uploads,
      for (final id in ['r2', 'r3', 'r4'])
        'DELETE /api/renders/$id': (_) {
          deleted.add(id);
          jobs.removeWhere((job) => job['id'] == id);
          return {'ok': true};
        },
    });
    await pumpQueue(t);
    await openQueue(t);

    await t.tap(find.byTooltip('Clear queue'));
    await settle(t);
    expect(find.text('Clear queue'), findsOneWidget);
    expect(
        find.text(
            'Remove 2 non-running render jobs from the queue? Exported files are kept.'),
        findsOneWidget);
    await t.tap(find.text('Cancel'));
    await settle(t);
    expect(deleted, isEmpty);

    uploads.single['status'] = 'published';
    uploads.single['progress'] = 1;
    await openQueue(t);
    await t.tap(find.byTooltip('Clear queue'));
    await settle(t);
    expect(
        find.text(
            'Remove 3 non-running render jobs from the queue? Exported files are kept.'),
        findsOneWidget);
    await t.tap(find.text('Confirm'));
    await settle(t);
    expect(deleted, ['r2', 'r3', 'r4']);
    await openQueue(t);
    expect(find.text('active'), findsOneWidget);
    expect(find.text('done'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('clear queue failure surfaces a notice', (t) async {
    installApi(extra: {
      'GET /api/renders': (_) => [
            renderJob(id: 'r2', status: 'done', output: 'done'),
          ],
      'DELETE /api/renders/r2': (_) =>
          http.Response('{"error":"cannot delete"}', 409),
    });
    await pumpQueue(t);
    await openQueue(t);
    await t.tap(find.byTooltip('Clear queue'));
    await settle(t);
    await t.tap(find.text('Confirm'));
    await settle(t);
    expect(find.text('cannot delete'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('action failures surface notices', (t) async {
    installApi(extra: {
      'GET /api/renders': (_) => [
            renderJob(
                id: 'r1',
                status: 'running',
                output: 'scene',
                projectName: 'Short Film'),
            renderJob(
                id: 'r3',
                status: 'done',
                output: 'final',
                projectName: 'Short Film'),
          ],
      'POST /api/renders/r1/cancel': (_) =>
          http.Response('{"error":"cant cancel"}', 409),
      'GET /api/projects/p1/files': (_) => <dynamic>[],
      'GET /api/projects/p1': (_) => http.Response('{"error":"gone"}', 404),
    });
    await pumpQueue(t);
    await openQueue(t);

    await t.tap(find.byIcon(Icons.stop));
    await settle(t);
    expect(find.text('cant cancel'), findsOneWidget);

    await t.tap(find.byIcon(Icons.download));
    await settle(t);
    expect(find.text('Bad state: not found'), findsOneWidget);

    await t.tap(find.text('final'));
    await settle(t);
    expect(find.text('gone'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('done render queues YouTube upload and reconnect surfaces',
      (t) async {
    final bodies = <String>[];
    final uploads = <Map<String, dynamic>>[];
    String? opened;
    openExternalForTesting = (u) => opened = u;
    installApi(extra: {
      'GET /api/renders': (_) => [
            renderJob(
                id: 'r3',
                status: 'done',
                output: 'final',
                projectName: 'Short Film'),
          ],
      'GET /api/youtube/uploads': (_) => uploads,
      'POST /api/renders/r3/youtube': (req) {
        bodies.add(req.body);
        final upload = {
          'id': 'y1',
          'userId': 'u1',
          'projectId': 'p1',
          'renderId': 'r3',
          'sourcePath': 'Exports/final.mp4',
          'title': 'final',
          'description': '',
          'privacy': 'private',
          'status': 'queued',
          'progress': 0,
          'error': '',
          'videoId': '',
          'attempts': 0,
          'createdAt': 1,
          'updatedAt': 1,
          'finishedAt': 0,
        };
        uploads.add(upload);
        return upload;
      },
    });
    await pumpQueue(t);
    await openQueue(t);
    await t.tap(find.byIcon(Icons.cloud_upload_outlined));
    await settle(t);
    expect(find.text('Upload to YouTube'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Upload'));
    await settle(t);
    expect(bodies.single, contains('"title":"final"'));
    await openQueue(t);
    expect(find.textContaining('Queued for YouTube'), findsOneWidget);

    uploads.single['status'] = 'auth_required';
    uploads.single['error'] = 'auth_required';
    await t.tap(find.byTooltip('Refresh'));
    await settle(t);
    expect(find.text('Reconnect YouTube'), findsOneWidget);
    await t.tap(find.text('Reconnect YouTube'));
    await settle(t);
    expect(opened, '/api/providers/youtube/connect');

    openExternalForTesting = (_) => throw StateError('no browser');
    await t.tap(find.text('Reconnect YouTube'));
    await settle(t);
    expect(find.text('Bad state: no browser'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('published queue upload copies its link and edits metadata',
      (t) async {
    final bodies = <Map<String, dynamic>>[];
    final uploads = [
      uploadJson(
          renderId: 'r3',
          title: 'Published final',
          description: 'Old description',
          privacy: 'private',
          videoId: 'videoabc',
          status: 'published',
          progress: 1,
          finishedAt: 2),
    ];
    installApi(extra: {
      'GET /api/renders': (_) => [
            renderJob(
                id: 'r3',
                status: 'done',
                output: 'final',
                projectName: 'Short Film'),
          ],
      'GET /api/youtube/uploads': (_) => uploads,
      'PATCH /api/youtube/uploads/y-r3': (req) {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        bodies.add(body);
        uploads[0]['title'] = body['title'];
        uploads[0]['description'] = body['description'];
        uploads[0]['privacy'] = body['privacy'];
        return uploads[0];
      },
    });
    await pumpQueue(t);
    await openQueue(t);
    expect(find.textContaining('Published on YouTube'), findsOneWidget);
    expect(find.byIcon(Icons.cloud_upload_outlined), findsNothing);
    expect(find.byIcon(Icons.edit_outlined), findsOneWidget);

    await t.tap(find.byIcon(Icons.link));
    await settle(t);
    expect(find.text('Copied'), findsOneWidget);

    await t.tap(find.byIcon(Icons.edit_outlined));
    await settle(t);
    expect(find.text('Edit video'), findsOneWidget);
    expect(t.widget<TextField>(find.byType(TextField).first).controller!.text,
        'Published final');
    await t.enterText(find.byType(TextField).first, 'Renamed final');
    await t.enterText(find.byType(TextField).at(1), 'New description');
    await t.tap(find.byType(DropdownButtonFormField<String>));
    await settle(t);
    await t.tap(find.text('Public').last);
    await settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'Save'));
    await settle(t);
    expect(bodies.single, {
      'title': 'Renamed final',
      'description': 'New description',
      'privacy': 'public',
      'showOnWfm': false
    });
    expect(find.text('YouTube video updated'), findsOneWidget);
    await openQueue(t);
    expect(find.textContaining('Renamed final'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('upload action is hidden when YouTube is not configured',
      (t) async {
    var uploadLoads = 0;
    installApi(extra: {
      'GET /api/renders': (_) => [
            renderJob(id: 'r3', status: 'done', output: 'final'),
          ],
      'GET /api/providers/youtube': (_) =>
          {'configured': false, 'connected': false},
      'GET /api/youtube/uploads': (_) {
        uploadLoads++;
        return <dynamic>[];
      },
    });
    await pumpQueue(t);
    await openQueue(t);
    expect(find.text('final'), findsOneWidget);
    expect(find.byIcon(Icons.cloud_upload_outlined), findsNothing);
    expect(find.byIcon(Icons.download), findsOneWidget);
    expect(uploadLoads, 0);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('queue loads when the YouTube connection check fails', (t) async {
    installApi(extra: {
      'GET /api/renders': (_) => [
            renderJob(id: 'r3', status: 'done', output: 'final'),
          ],
      'GET /api/providers/youtube': (_) =>
          http.Response('{"error":"offline"}', 500),
    });
    await pumpQueue(t);
    await openQueue(t);
    expect(find.text('final'), findsOneWidget);
    expect(find.byIcon(Icons.cloud_upload_outlined), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('render queue still loads when YouTube uploads fail', (t) async {
    installApi(extra: {
      'GET /api/renders': (_) => [
            renderJob(id: 'r3', status: 'done', output: 'final'),
          ],
      'GET /api/youtube/uploads': (_) =>
          http.Response('{"error":"offline"}', 500),
    });
    await pumpQueue(t);
    await openQueue(t);
    expect(find.text('final'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('file upload activity joins its render and moves it up',
      (t) async {
    installApi(extra: {
      'GET /api/renders': (_) => [
            renderJob(
                id: 'r1', status: 'done', output: 'final', createdAt: 100),
            renderJob(
                id: 'r2', status: 'done', output: 'newer', createdAt: 200),
          ],
      'GET /api/youtube/uploads': (_) => [
            uploadJson(
                renderId: '',
                sourcePath: 'Exports/final.mp4',
                title: 'uploaded final',
                updatedAt: 300),
          ],
    });
    await pumpQueue(t);
    await openQueue(t);
    expect(find.text('final.mp4'), findsNothing);
    expect(find.textContaining('uploaded final'), findsOneWidget);
    expect(t.getTopLeft(find.text('final')).dy,
        lessThan(t.getTopLeft(find.text('newer')).dy));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('an active upload makes its done render count as running',
      (t) async {
    installApi(extra: {
      'GET /api/renders': (_) => [
            renderJob(id: 'r3', status: 'done', output: 'final'),
          ],
      'GET /api/youtube/uploads': (_) => [
            uploadJson(renderId: 'r3', status: 'uploading', progress: .4),
          ],
    });
    await pumpQueue(t);
    expect(
        find.descendant(
            of: find.byType(RenderQueueButton), matching: find.text('1')),
        findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('published standalone file uploads leave the queue', (t) async {
    installApi(extra: {
      'GET /api/renders': (_) => <dynamic>[],
      'GET /api/youtube/uploads': (_) => [
            uploadJson(
                renderId: '',
                sourcePath: 'Exports/manual.mp4',
                title: 'manual',
                status: 'published',
                progress: 1,
                videoId: 'videoabc',
                createdAt: 1700000000,
                finishedAt: 1700000100),
          ],
    });
    await pumpQueue(t);
    await openQueue(t);
    expect(find.text('manual.mp4'), findsNothing);
    expect(find.text('No render jobs yet.'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('standalone file uploads appear and open project files',
      (t) async {
    installApi(extra: {
      'GET /api/renders': (_) => <dynamic>[],
      'GET /api/youtube/uploads': (_) => [
            uploadJson(
                renderId: '',
                sourcePath: 'Exports/manual.mp4',
                title: 'manual',
                status: 'uploading',
                progress: .4,
                createdAt: 1700000000),
          ],
    });
    await pumpQueue(t);
    await openQueue(t);
    expect(find.text('manual.mp4'), findsOneWidget);
    expect(find.textContaining('Uploading to YouTube'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);

    await t.tap(find.text('manual.mp4'));
    await settle(t);
    expect(find.text('manual.mp4'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('queue entry opens project renders inside the shell', (t) async {
    installApi(extra: {
      'GET /api/renders': (_) => [
            renderJob(
                id: 'r9',
                status: 'done',
                output: 'final',
                projectName: 'Short Film'),
          ],
    });
    await t.pumpWidget(const WfmApp());
    await settle(t);
    await openQueue(t);
    await t.tap(find.text('final'));
    await settle(t, 20);
    expect(find.text('scene2.mp4'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('pending loads can be shown and ignored after dispose',
      (t) async {
    final first = Completer<dynamic>();
    installApi(extra: {'GET /api/renders': (_) async => first.future});
    await t.pumpWidget(testApp(const Scaffold(
        body: Row(children: [
      SizedBox(
          width: 240, child: Column(children: [Spacer(), RenderQueueButton()])),
      Spacer()
    ]))));
    await t.pump();
    await t.tap(find.widgetWithText(ListTile, 'Queue'));
    await t.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    first.complete(<dynamic>[]);
    await t.pump();

    final second = Completer<dynamic>();
    installApi(extra: {'GET /api/renders': (_) async => second.future});
    await t.pumpWidget(testApp(const Scaffold(
        body: Row(children: [
      SizedBox(
          width: 240, child: Column(children: [Spacer(), RenderQueueButton()])),
      Spacer()
    ]))));
    await t.pump();
    await t.pumpWidget(const SizedBox());
    second.completeError(StateError('offline'));
    await t.pump();
  });

  testWidgets('project load finishing after dispose is ignored', (t) async {
    final projectResponse = Completer<dynamic>();
    installApi(extra: {
      'GET /api/renders': (_) => [
            renderJob(
                id: 'r1',
                status: 'done',
                output: 'final',
                projectName: 'Short Film'),
          ],
      'GET /api/projects/p1': (_) async => projectResponse.future,
    });
    await pumpQueue(t);
    await openQueue(t);
    await t.tap(find.text('final'));
    await t.pump();
    await t.pumpWidget(const SizedBox());
    projectResponse.complete({
      'id': 'p1',
      'name': 'short-film',
      'displayName': 'Short Film',
    });
    await t.pump();
  });
}
