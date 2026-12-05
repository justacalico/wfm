import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wfm/l10n/app_localizations.dart';
import 'package:wfm/uploads.dart';

UploadJob fakeUpload(String name, int total, int state,
    {int sent = 0, Object? error, String pid = 'p'}) {
  final j = UploadJob(pid, name, total, (p) async {});
  j.total = total;
  j.sent = sent;
  j.state = state;
  j.error = error;
  return j;
}

Widget uploadApp(Widget child) => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: child),
    );

Widget panelApp(UploadQueue q) => uploadApp(UploadsPanel(queue: q, pid: 'p'));

void main() {
  test('queue drains in order, reports progress, keeps done visible', () async {
    final q = UploadQueue();
    final marks = <String>[];
    var notified = 0;
    q.addListener(() => notified++);
    await q.enqueue([
      UploadJob('p', 'a.bin', 4, (p) async {
        p(2, 4);
        p(4, 4);
        marks.add('a');
      }),
      UploadJob('p', 'b.bin', 2, (p) async {
        p(0, 2);
        marks.add('b');
      }),
    ]);
    expect(marks, ['a', 'b']);
    expect(q.jobs.map((j) => j.state).toList(), [2, 2]);
    expect(notified, greaterThan(3));
  });

  test('progress notifications are throttled, completion still lands',
      () async {
    final q = UploadQueue();
    var notified = 0;
    q.addListener(() => notified++);
    await q.enqueue([
      UploadJob('p', 'a.bin', 100, (p) async {
        for (var i = 1; i <= 100; i++) {
          p(i, 100);
        }
      }),
    ]);
    expect(notified, lessThan(50));
  });

  test('failed jobs stay until dismissed', () async {
    final q = UploadQueue();
    await q.enqueue([
      UploadJob('p', 'a.bin', 4, (p) async => throw 'disk full'),
    ]);
    expect(q.jobs.single.state, 3);
    expect('${q.jobs.single.error}', 'disk full');
    q.dismiss(q.jobs.single);
    expect(q.jobs, isEmpty);
  });

  test('enqueue while draining joins the run', () async {
    final q = UploadQueue();
    final done = <String>[];
    final run = q.enqueue([
      UploadJob('p', 'a', 1, (p) async {
        q.enqueue([
          UploadJob('p', 'b', 1, (p) async {
            done.add('b');
          })
        ]);
        done.add('a');
      }),
    ]);
    await run;
    expect(done, ['a', 'b']);
    expect(q.jobs.map((j) => j.state).toList(), [2, 2]);
  });

  test('a new idle batch replaces old terminal jobs', () async {
    final q = UploadQueue();
    await q.enqueue([
      UploadJob('p', 'done', 1, (p) async {}),
      UploadJob('p', 'failed', 1, (p) async => throw 'nope'),
    ]);
    expect(q.jobs.map((j) => j.state).toList(), [2, 3]);
    q.jobs.add(fakeUpload('other-project', 1, 3, pid: 'other'));
    await q.enqueue([
      UploadJob('p', 'fresh', 1, (p) async {}),
    ]);
    expect(q.jobs.map((j) => j.name).toList(), ['other-project', 'fresh']);
    expect(q.jobs.last.state, 2);
  });

  test('uploadStats totals bytes, files, failures and zero-size fallback', () {
    final jobs = [
      fakeUpload('active', 200, 1, sent: 50),
      fakeUpload('done', 100, 2),
      fakeUpload('failed', 100, 3, sent: 20),
      fakeUpload('zero', 0, 2),
    ];
    final stats = uploadStats(jobs);
    expect(stats.total, 4);
    expect(stats.done, 2);
    expect(stats.failed, 1);
    expect(stats.sentBytes, 170);
    expect(stats.totalBytes, 400);
    expect(stats.progress, 0.425);
    expect(uploadStats([jobs[3]]).progress, 1);
    expect(uploadStats(const []).progress, isNull);
  });

  testWidgets('panel summarizes and sorts jobs, failed rows can be dismissed',
      (t) async {
    final q = UploadQueue();
    final failed = fakeUpload('failed.mov', 4096, 3, error: 'disk full');
    q.jobs.addAll([
      fakeUpload('done.png', 100, 2),
      fakeUpload('queued.wav', 1024, 0),
      failed,
      fakeUpload('active.mp4', 2048, 1, sent: 512),
      fakeUpload('stream.mov', 0, 1, sent: 30),
      fakeUpload('empty.txt', 0, 2),
    ]);
    await t.pumpWidget(panelApp(q));
    await t.pump();
    expect(find.text('Uploading files'), findsOneWidget);
    expect(find.textContaining('2 of 6 uploaded'), findsOneWidget);
    expect(find.text('Queued'), findsOneWidget);
    expect(find.text('disk full'), findsOneWidget);
    expect(find.text('Done  ·  100 B'), findsOneWidget);
    expect(find.text('512 B / 2.0 KB'), findsOneWidget);
    expect(find.text('30 B'), findsOneWidget);
    expect(
        find.text('Uploads keep running if you close this.'), findsOneWidget);
    expect(t.getTopLeft(find.text('active.mp4')).dy,
        lessThan(t.getTopLeft(find.text('done.png')).dy));
    await t.tap(find.byIcon(Icons.close).last);
    await t.pump();
    expect(q.jobs.contains(failed), isFalse);
    expect(find.text('disk full'), findsNothing);
  });

  testWidgets('panel list scrolls through large batches', (t) async {
    final q = UploadQueue();
    q.jobs.addAll([
      fakeUpload('active.mp4', 2048, 1, sent: 512),
      for (var i = 1; i <= 40; i++) fakeUpload('take-$i.mov', 1024, 0),
    ]);
    await t.pumpWidget(panelApp(q));
    await t.pump();
    expect(find.text('take-40.mov'), findsNothing);
    await t.drag(find.byType(ListView), const Offset(0, -1800));
    await t.pump();
    expect(find.text('take-40.mov'), findsOneWidget);
  });

  testWidgets('panel covers empty, complete and failed completion states',
      (t) async {
    await t.pumpWidget(panelApp(UploadQueue()));
    await t.pump();
    expect(find.text('Upload complete'), findsOneWidget);
    expect(find.text('0 of 0 uploaded'), findsOneWidget);
    expect(find.text('Uploads keep running if you close this.'), findsNothing);

    final done = UploadQueue()..jobs.add(fakeUpload('done.mp4', 10, 2));
    await t.pumpWidget(panelApp(done));
    await t.pump();
    expect(find.text('Upload complete'), findsOneWidget);
    expect(find.textContaining('1 of 1 uploaded'), findsOneWidget);

    final failed = UploadQueue()
      ..jobs.add(fakeUpload('bad.mp4', 10, 3, error: 'full'));
    await t.pumpWidget(panelApp(failed));
    await t.pump();
    expect(find.text('Uploads finished with errors'), findsOneWidget);
    expect(find.textContaining('1 failed'), findsOneWidget);
  });

  testWidgets('wide layouts use a dialog that can close', (t) async {
    final q = UploadQueue()..jobs.add(fakeUpload('done.mp4', 10, 2));
    await t.pumpWidget(uploadApp(Builder(
      builder: (context) => TextButton(
          onPressed: () => showUploadsPanel(context, q, 'p'),
          child: const Text('open')),
    )));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('Upload complete'), findsOneWidget);
    await t.tap(find.descendant(
        of: find.byType(Dialog), matching: find.byIcon(Icons.close)));
    await t.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('narrow layouts use a scrollable bottom sheet', (t) async {
    t.view.physicalSize = const Size(420, 800);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    final q = UploadQueue()..jobs.add(fakeUpload('done.mp4', 10, 2));
    await t.pumpWidget(uploadApp(Builder(
      builder: (context) => TextButton(
          onPressed: () => showUploadsPanel(context, q, 'p'),
          child: const Text('open')),
    )));
    expect(t.getSize(find.byType(Scaffold)).width, 420);
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(find.byType(UploadsPanel), findsOneWidget);
    expect(find.text('Upload complete'), findsOneWidget);
  });
}
