import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wfm/api.dart';
import 'package:wfm/l10n/app_localizations_en.dart';
import 'package:wfm/platform.dart';
import 'package:wfm/util.dart';
import 'helpers.dart';

void main() {
  setUp(
      () => SharedPreferences.setMockInitialValues({'server': 'http://test'}));
  final l10n = AppLocalizationsEn();

  test('fmtBytes', () {
    expect(fmtBytes(0), '0 B');
    expect(fmtBytes(1023), '1023 B');
    expect(fmtBytes(2048), '2.0 KB');
    expect(fmtBytes(5 * 1024 * 1024), '5.0 MB');
    expect(fmtBytes(3 * 1024 * 1024 * 1024), '3.0 GB');
    expect(fmtBytes(2 * 1024 * 1024 * 1024 * 1024), '2.0 TB');
    expect(fmtBytes(2 * 1024 * 1024 * 1024 * 1024 * 1024), '2048.0 TB');
  });

  test('role labels are human readable', () {
    expect(roleLabel(l10n, 'student'), 'Student');
    expect(roleLabel(l10n, 'mod'), 'Moderator');
    expect(roleLabel(l10n, 'teacher'), 'Teacher');
    expect(roleLabel(l10n, 'admin'), 'Administrator');
    expect(roleLabel(l10n, 'owner'), 'Owner');
    expect(roleLabel(l10n, 'custom'), 'custom');
  });

  test('fmtTime', () {
    expect(fmtTime(l10n, 0), l10n.never);
    expect(fmtTime(l10n, -5), l10n.never);
    expect(fmtTime(l10n, 86400),
        matches(RegExp(r'^\d{4}-\d{2}-\d{2} \d{2}:\d{2}$')));
  });

  test('fmtAgo', () {
    expect(fmtAgo(l10n, 0), l10n.never);
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    expect(fmtAgo(l10n, now), l10n.justNow);
    expect(fmtAgo(l10n, now - 120), l10n.minutesAgo(2));
    expect(fmtAgo(l10n, now - 3600 * 3), l10n.hoursAgo(3));
    expect(fmtAgo(l10n, now - 86400 * 5), l10n.daysAgo(5));
    expect(fmtAgo(l10n, now - 86400 * 40), l10n.weeksAgo(5));
    expect(fmtAgo(l10n, now - 86400 * 100), l10n.monthsAgo(3));
    expect(fmtAgo(l10n, now - 86400 * 800), l10n.yearsAgo(2));
  });

  test('extOf', () {
    expect(extOf('a.mp4'), 'mp4');
    expect(extOf('A.MP4'), 'mp4');
    expect(extOf('nodot'), '');
  });

  test('youtube uploadable video extensions match the server', () {
    for (final name in [
      'a.mp4',
      'a.mov',
      'a.webm',
      'a.mkv',
      'a.avi',
      'a.mpeg',
      'a.mpg',
      'A.MP4'
    ]) {
      expect(youTubeUploadable(name), isTrue, reason: name);
    }
    for (final name in ['a.m4v', 'a.srt', 'a.png', 'nodot']) {
      expect(youTubeUploadable(name), isFalse, reason: name);
    }
  });

  test('upload accept lists quicktime before extensions', () {
    final accept = uploadAccept(uploadExts);
    expect(
        accept.startsWith('video/quicktime,video/x-quicktime,video/*'), isTrue);
    expect(accept, contains('.mov'));
    expect(accept.indexOf('video/quicktime'), lessThan(accept.indexOf('.mov')));
    expect(uploadAccept(const ['png']), 'image/png,.png');
    expect(uploadAccept(const ['srt']), '.srt');
    expect(uploadAccept(const []), '');
    expect(uploadAccept(const ['mp4']), contains('video/*'));
    expect(uploadAccept(const ['mp4']), isNot(contains('video/quicktime')));
  });

  test('upload name keeps mov and fills a missing extension', () {
    expect(uploadName('IMG_0001.MOV', 'video/quicktime'), 'IMG_0001.MOV');
    expect(uploadName('IMG_0001', 'video/quicktime'), 'IMG_0001.mov');
    expect(uploadName('IMG_0001', 'video/quicktime;charset=binary'),
        'IMG_0001.mov');
    expect(uploadName('', 'video/x-quicktime'), 'clip.mov');
    expect(uploadName('   ', 'video/quicktime'), 'clip.mov');
    expect(uploadName('notes', 'text/plain'), 'notes');
    expect(uploadName('notes', ''), 'notes');
    expect(uploadName('', ''), '');
    expect(uploadName('  x  ', ''), 'x');
  });

  test('platform_io hooks', () async {
    var opened = '';
    openExternalForTesting = (u) => opened = u;
    await openExternal('https://example.com');
    expect(opened, 'https://example.com');
    pickFilesForTesting = () async => [
          PickedFile('a.txt', Uint8List.fromList([1]))
        ];
    final files = await pickFiles();
    expect(files.single.name, 'a.txt');
    expect(files.single.bytes, [1]);
    expect(await pickedFileBytes(files.single), [1]);
    final disk = File(
        '${Directory.systemTemp.path}/picked-${DateTime.now().microsecondsSinceEpoch}.bin');
    disk.writeAsBytesSync([2, 3]);
    addTearDown(() => disk.deleteSync());
    expect(
        await pickedFileBytes(
            PickedFile('disk.bin', Uint8List(0), path: disk.path)),
        [2, 3]);
    openExternalForTesting = null;
    pickFilesForTesting = null;
  });

  test('openExternal handoffs api urls', () async {
    final api = Api(FakeClient({
      'POST /api/handoff': (_) => {'t': 'tk'},
    }));
    Api.i = api;
    try {
      await openExternal('/api/projects/p1/zip?paths=Raw');
    } catch (_) {}
    expect(lastRequest!.url.path, '/api/handoff');
    try {
      await openExternal('https://example.com');
    } catch (_) {}
    expect(lastRequest!.url.path, '/api/handoff');
  });

  testWidgets('openEditor launches the handoff url', (t) async {
    final api = Api(FakeClient({
      'POST /api/handoff': (_) => {'t': 'tk'},
    }));
    Api.i = api;
    late BuildContext ctx;
    await t.pumpWidget(Builder(builder: (c) {
      ctx = c;
      return const SizedBox();
    }));
    try {
      await openEditor(ctx, api, '/filmcraft/wfm.html?project=p1');
    } catch (_) {}
    expect(lastRequest!.url.path, '/api/handoff');
    await t.pumpWidget(const SizedBox());
  });

  test('uploadPicked and avatar, bytes and disk', () async {
    final uploads = <List<int>>[];
    var avatarBytes = 0;
    final api = Api(FakeClient({
      'PUT /api/projects/p1/files': (req) {
        uploads.add(req.bodyBytes);
        return {'ok': true};
      },
      'POST /api/projects/p1/files/upload': (_) => {'id': 'u1'},
      'PUT /api/uploads/u1/chunk': (req) {
        uploads.add(req.bodyBytes);
        return {'received': 0};
      },
      'POST /api/uploads/u1/complete': (_) => {'ok': true},
      'PUT /api/me/avatar': (req) {
        avatarBytes = req.bodyBytes.length;
        return {'ok': true};
      },
    }));
    final prog = <List<int>>[];
    await uploadPicked(
        api,
        'p1',
        'a.bin',
        PickedFile('a.bin', Uint8List.fromList([1, 2])),
        (s, t) => prog.add([s, t]));
    expect(uploads.single, [1, 2]);
    expect(prog.last, [2, 2]);

    final dir = await Directory.systemTemp.createTemp();
    addTearDown(() => dir.delete(recursive: true));
    final f = File('${dir.path}/b.bin');
    await f.writeAsBytes([9, 8, 7, 6, 5, 4, 3, 2, 1]);
    api.chunkSize = 4;
    await uploadPicked(api, 'p1', 'b.bin',
        PickedFile('b.bin', Uint8List(0), path: f.path, size: 9));
    expect(uploads.sublist(1), [
      [9, 8, 7, 6],
      [5, 4, 3, 2],
      [1]
    ]);

    var instantCalls = 0;
    final deduped = Api(FakeClient({
      'POST /api/projects/p1/files/instant': (req) {
        instantCalls++;
        return {'stored': true};
      },
    }));
    final dedupProgress = <List<int>>[];
    await uploadPicked(
        deduped,
        'p1',
        'seen.bin',
        PickedFile('seen.bin', Uint8List.fromList([1, 2])),
        (sent, total) => dedupProgress.add([sent, total]));
    expect(instantCalls, 1);
    expect(dedupProgress.last, [2, 2]);
    await uploadPicked(
        deduped,
        'p1',
        'seen-disk.bin',
        PickedFile('seen-disk.bin', Uint8List(0), path: f.path, size: 9),
        (sent, total) => dedupProgress.add([sent, total]));
    expect(dedupProgress.last, [9, 9]);
    expect(instantCalls, 2);

    await uploadAvatarPicked(api, PickedFile('a.png', Uint8List.fromList([1])));
    expect(avatarBytes, 1);
    await uploadAvatarPicked(
        api, PickedFile('b.bin', Uint8List(0), path: f.path));
    expect(avatarBytes, 9);

    installDropHandler((_) {});
  });

  test('external markdown links use safe schemes', () {
    expect(externalLinkUri('https://example.com/x')?.host, 'example.com');
    expect(externalLinkUri('http://example.com')?.scheme, 'http');
    expect(externalLinkUri('mailto:a@example.com')?.scheme, 'mailto');
    expect(externalLinkUri('javascript:alert(1)'), isNull);
    expect(externalLinkUri('file:///etc/passwd'), isNull);
    expect(externalLinkUri('/relative/path'), isNull);
  });

  test('fmtDur', () {
    expect(fmtDur(5), '5s');
    expect(fmtDur(90), '1m');
    expect(fmtDur(3700), '1h1m');
  });
}
