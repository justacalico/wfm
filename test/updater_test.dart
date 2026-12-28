import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wfm/platform_io.dart';
import 'package:wfm/updater.dart';

void main() {
  late Directory tmp;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('updater_test');
    appSupportForTesting = tmp.path;
    craftDirForTesting = '';
    isDesktopForTesting = null;
    isMobileForTesting = null;
    spawnDesktopUpdaterForTesting = null;
    startDesktopUpdaterForTesting = null;
    desktopUpdateFailureForTesting = null;
    quitForDesktopUpdateForTesting = null;
    desktopUpdatePollIntervalForTesting = Duration.zero;
    desktopUpdateApiForTesting = null;
  });

  tearDown(() {
    appSupportForTesting = null;
    craftDirForTesting = null;
    isDesktopForTesting = null;
    isMobileForTesting = null;
    spawnDesktopUpdaterForTesting = null;
    startDesktopUpdaterForTesting = null;
    desktopUpdateFailureForTesting = null;
    quitForDesktopUpdateForTesting = null;
    desktopUpdatePollIntervalForTesting = Duration.zero;
    desktopUpdateApiForTesting = null;
    tmp.deleteSync(recursive: true);
  });

  test('status json parses every updater state', () {
    final names = {
      'preparing': DesktopUpdateState.preparing,
      'downloading': DesktopUpdateState.downloading,
      'verifying': DesktopUpdateState.verifying,
      'ready': DesktopUpdateState.ready,
      'installing': DesktopUpdateState.installing,
      'relaunching': DesktopUpdateState.relaunching,
      'done': DesktopUpdateState.done,
      'error': DesktopUpdateState.error,
      'other': DesktopUpdateState.unknown,
    };
    for (final e in names.entries) {
      final status = DesktopUpdateStatus.fromJson({
        'state': e.key,
        'progress': 0.25,
        'message': 'm',
        'version': '1.2.3',
      });
      expect(status.state, e.value);
      expect(status.progress, 0.25);
      expect(status.message, 'm');
      expect(status.version, '1.2.3');
    }
    final empty = DesktopUpdateStatus.fromJson({});
    expect(empty.state, DesktopUpdateState.unknown);
    expect(empty.progress, isNull);
    expect(empty.message, '');
    expect(empty.version, '');
  });

  test('startDesktopUpdater is gated to desktop platforms', () async {
    isDesktopForTesting = false;
    expect(await startDesktopUpdater('9.9'), isNull);
    isDesktopForTesting = true;
    isMobileForTesting = true;
    expect(await startDesktopUpdater('9.9'), isNull);
  });

  test('startDesktopUpdater uses the testing hook', () async {
    final session = DesktopUpdateSession(const Stream.empty(), Object());
    startDesktopUpdaterForTesting = (version) async {
      expect(version, '9.9');
      return session;
    };
    expect(await startDesktopUpdater('9.9'), same(session));
  });

  test('startDesktopUpdater copies the helper and passes the exact version',
      () async {
    isDesktopForTesting = true;
    isMobileForTesting = false;
    craftDirForTesting = tmp.path;
    File('${tmp.path}/wfm-updater').writeAsStringSync('#!/bin/sh\nexit 0\n');
    Directory('${tmp.path}/updater').createSync();
    File('${tmp.path}/updater/status.json').writeAsStringSync('old');
    desktopUpdateApiForTesting = 'http://asset.test/release.json';
    String? exe;
    List<String>? args;
    spawnDesktopUpdaterForTesting = (e, a) async {
      exe = e;
      args = a;
      return SpawnedUpdater(Object());
    };
    final session = await startDesktopUpdater('9.9');
    expect(session, isNotNull);
    expect(exe, '${tmp.path}/updater/wfm-updater');
    expect(File(exe!).readAsStringSync(), '#!/bin/sh\nexit 0\n');
    expect(File('${tmp.path}/updater/status.json').existsSync(), isFalse);
    expect(args, [
      '--version',
      '9.9',
      '--exe',
      Platform.resolvedExecutable,
      '--status-file',
      '${tmp.path}/updater/status.json',
      '--api-url',
      'http://asset.test/release.json',
    ]);
  });

  test('startDesktopUpdater can launch the copied helper', () async {
    isDesktopForTesting = true;
    isMobileForTesting = false;
    craftDirForTesting = tmp.path;
    File('${tmp.path}/wfm-updater').writeAsStringSync('#!/bin/sh\nexit 0\n');
    final session = await startDesktopUpdater('9.9');
    expect(session, isNotNull);
  });

  test('missing helper returns the manual fallback', () async {
    isDesktopForTesting = true;
    isMobileForTesting = false;
    craftDirForTesting = tmp.path;
    expect(await startDesktopUpdater('9.9'), isNull);
  });

  test('desktopUpdateFailure reads only errors for the same version', () async {
    final updater = Directory('${tmp.path}/updater')..createSync();
    final file = File('${updater.path}/status.json');
    expect(await desktopUpdateFailure('9.9'), isNull);
    file.writeAsStringSync('not json');
    expect(await desktopUpdateFailure('9.9'), isNull);
    file.writeAsStringSync(
        '{"state":"error","version":"9.8","message":"wrong"}');
    expect(await desktopUpdateFailure('9.9'), isNull);
    file.writeAsStringSync(
        '{"state":"error","version":"9.9","message":"missing asset"}');
    expect(await desktopUpdateFailure('9.9'), 'missing asset');
    file.writeAsStringSync('{"state":"error","version":"9.9","message":""}');
    expect(await desktopUpdateFailure('9.9'), 'unknown');
    desktopUpdateFailureForTesting = (_) async => 'hook';
    expect(await desktopUpdateFailure('9.9'), 'hook');
  });

  test('status stream parses updates and finishes on error', () async {
    isDesktopForTesting = true;
    isMobileForTesting = false;
    craftDirForTesting = tmp.path;
    File('${tmp.path}/wfm-updater').writeAsStringSync('#!/bin/sh\nexit 0\n');
    desktopUpdatePollIntervalForTesting = const Duration(milliseconds: 1);
    spawnDesktopUpdaterForTesting = (e, a) async => SpawnedUpdater(Object());
    final session = await startDesktopUpdater('9.9');
    final seen = <DesktopUpdateStatus>[];
    final done = Completer<void>();
    final preparing = Completer<void>();
    final sub = session!.statuses.listen((status) {
      seen.add(status);
      if (status.state == DesktopUpdateState.preparing &&
          !preparing.isCompleted) {
        preparing.complete();
      }
    }, onDone: done.complete);
    final file = File('${tmp.path}/updater/status.json');
    await Future.delayed(const Duration(milliseconds: 10));
    file.writeAsStringSync('broken');
    await Future.delayed(const Duration(milliseconds: 10));
    file.writeAsStringSync('{"state":"preparing","version":"9.9"}');
    await preparing.future.timeout(const Duration(seconds: 2));
    file.writeAsStringSync('{"state":"preparing","version":"9.9"}');
    file.writeAsStringSync('{"state":"error","version":"9.9","message":"bad"}');
    await done.future.timeout(const Duration(seconds: 2));
    await sub.cancel();
    expect(seen.map((s) => s.state), [
      DesktopUpdateState.preparing,
      DesktopUpdateState.error,
    ]);
  });

  test('status stream finishes on done', () async {
    isDesktopForTesting = true;
    isMobileForTesting = false;
    craftDirForTesting = tmp.path;
    File('${tmp.path}/wfm-updater').writeAsStringSync('#!/bin/sh\nexit 0\n');
    desktopUpdatePollIntervalForTesting = const Duration(milliseconds: 1);
    spawnDesktopUpdaterForTesting = (e, a) async => SpawnedUpdater(Object());
    final session = await startDesktopUpdater('9.9');
    final done = Completer<void>();
    final sub = session!.statuses.listen((_) {}, onDone: done.complete);
    File('${tmp.path}/updater/status.json')
        .writeAsStringSync('{"state":"done","version":"9.9"}');
    await done.future.timeout(const Duration(seconds: 2));
    await sub.cancel();
  });

  test('quitForDesktopUpdate uses the testing hook', () async {
    var called = false;
    quitForDesktopUpdateForTesting = () async => called = true;
    await quitForDesktopUpdate();
    expect(called, isTrue);
  });
}
