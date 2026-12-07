import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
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
    await t.tap(find.widgetWithText(ListTile, 'Render queue'));
    await settle(t);
  }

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

  testWidgets('narrow flyout retries errors and closes outside', (t) async {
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
    await t.tap(find.widgetWithText(ListTile, 'Render queue'));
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
