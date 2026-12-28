import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:wfm/api.dart';
import 'package:wfm/craft/log.dart';
import 'package:wfm/craft/runner.dart';
import 'package:wfm/craft/sync.dart';

import 'helpers.dart';

class _Store {
  final files = <String, List<int>>{};
  final revs = <String, int>{};
  var uploads = 0;
  var staleOnce = <String>{};
  var deleteStale = false;
  var locked = false;
  var failHeartbeat = false;
  var failManifest = false;
  var failUploads = false;
  var failDownloads = <String>{};
  Map<String, String>? shortcuts;
  final pending = <String, String>{};
  final chunks = <int>[];

  String? rev(String path) => revs[path] == null ? null : 'r${revs[path]}';

  FakeClient client(String pid) => FakeClient({
        'POST /api/projects/$pid/media-token': (_) => {'token': 'scoped'},
        'POST /api/projects/$pid/locks': (_) => locked
            ? http.Response(
                jsonEncode({
                  'acquired': false,
                  'lock': {'holder': 'ada', 'label': 'web', 'expiresAt': 0},
                }),
                409,
              )
            : {'acquired': true, 'lock': {}},
        'POST /api/projects/$pid/locks/heartbeat': (_) => locked
            ? http.Response('{"error":"lock lost"}', 409)
            : failHeartbeat
                ? http.Response('{"error":"down"}', 500)
                : {'ok': true},
        'DELETE /api/projects/$pid/locks': (_) => {'ok': true},
        'GET /api/projects/$pid/manifest': (_) => failManifest
            ? http.Response('{"error":"down"}', 500)
            : [
                for (final e in files.entries)
                  {
                    'name': e.key.split('/').last,
                    'path': e.key,
                    'type': 'file',
                    'rev': rev(e.key),
                    'size': e.value.length,
                    'modified': 0,
                    'sha256': sha256.convert(e.value).toString(),
                  },
              ],
        'GET /api/projects/$pid/download': (req) {
          final path = req.url.queryParameters['path']!;
          if (failDownloads.contains(path)) {
            return http.Response('{"error":"down"}', 500);
          }
          final b = files[path];
          return b == null
              ? http.Response('{"error":"missing"}', 404)
              : http.Response.bytes(b, 200);
        },
        'POST /api/projects/$pid/files/upload': (req) {
          if (failUploads) {
            return http.Response('{"error":"down"}', 500);
          }
          final body = jsonDecode(req.body);
          if (staleOnce.remove(body['path'])) {
            return http.Response(
              jsonEncode({'error': 'stale', 'rev': rev(body['path'])}),
              409,
            );
          }
          pending[pid] = body['path'] as String;
          return {'id': 'u1'};
        },
        'PUT /api/uploads/u1/chunk': (req) {
          chunks.addAll(req.bodyBytes);
          return {'ok': true};
        },
        'POST /api/uploads/u1/complete': (_) {
          final path = pending.remove(pid);
          if (path != null) {
            files[path] = List.of(chunks);
            revs[path] = (revs[path] ?? 0) + 1;
            uploads++;
          }
          chunks.clear();
          return {'ok': true};
        },
        'DELETE /api/uploads/u1': (_) => {'ok': true},
        'GET /api/shortcuts': (_) => shortcuts == null
            ? http.Response('{"error":"down"}', 500)
            : {'bindings': shortcuts},
        'DELETE /api/projects/$pid/files': (req) {
          final path = req.url.queryParameters['path']!;
          final base = req.url.queryParameters['base']!;
          if (deleteStale && rev(path) != base) {
            return http.Response(
              jsonEncode({'error': 'stale', 'rev': rev(path)}),
              409,
            );
          }
          files.remove(path);
          revs.remove(path);
          return {'ok': true};
        },
        'GET /api/uploads/u1': (_) => {'received': 1},
      });
}

class _Proc implements CraftProcess {
  final done = Completer<int>();
  final out = StreamController<List<int>>();
  final err = StreamController<List<int>>();
  bool killed = false;
  bool running = true;
  @override
  int get pid => 4242;
  @override
  Future<int> get exit => done.future;
  @override
  Stream<List<int>> get stdout => out.stream;
  @override
  Stream<List<int>> get stderr => err.stream;
  @override
  void kill() {
    killed = true;
    running = false;
    if (!done.isCompleted) done.complete(0);
  }

  @override
  bool get alive => running;
}

Directory _tmp() => Directory.systemTemp.createTempSync('craft_test');

void main() {
  late Directory dir;
  late _Store store;
  late Api api;
  const pid = 'p1';

  setUp(() {
    dir = _tmp();
    store = _Store();
    api = Api(store.client(pid))..baseUrl = 'http://test';
  });

  tearDown(() async {
    await dir.delete(recursive: true);
  });

  File w(String rel, String content) {
    final f = File('${dir.path}/$rel');
    f.parent.createSync(recursive: true);
    f.writeAsStringSync(content);
    return f;
  }

  // Watch events and pushes land on real time; poll rather than sleep a fixed
  // delay a loaded box can overrun.
  Future<void> until(bool Function() cond) async {
    final end = DateTime.now().add(const Duration(seconds: 5));
    while (!cond() && DateTime.now().isBefore(end)) {
      await Future.delayed(const Duration(milliseconds: 10));
    }
  }

  test('docPath classifies craft docs', () {
    expect(Checkout.docPath('project.fcproj'), isTrue);
    expect(Checkout.docPath('project.wfm.json'), isTrue);
    expect(Checkout.docPath('Script/a.fountain'), isTrue);
    expect(Checkout.docPath('Boards/b.json'), isTrue);
    expect(Checkout.docPath('Raw/clip.mp4'), isFalse);
  });

  test('pull downloads the tree and records revs', () async {
    store.files['project.fcproj'] = utf8.encode('{"v":1}');
    store.revs['project.fcproj'] = 3;
    store.files['Raw/clip.mp4'] = utf8.encode('media-bytes');
    store.revs['Raw/clip.mp4'] = 1;
    final co = Checkout(dir);
    final res = await SyncEngine(api, pid, 'c1', co).pull();
    expect(res.pulled, 2);
    expect(File('${dir.path}/project.fcproj').readAsStringSync(), '{"v":1}');
    expect(File('${dir.path}/Raw/clip.mp4').readAsStringSync(), 'media-bytes');
    expect(co.manifest['project.fcproj']?.rev, 'r3');
    expect(File('${dir.path}/.wfm/manifest.json').existsSync(), isTrue);
    final co2 = Checkout(dir);
    await co2.load();
    expect(co2.manifest['Raw/clip.mp4']?.rev, 'r1');
  });

  test('docOnly pull fetches just docs', () async {
    store.files['project.fcproj'] = utf8.encode('{}');
    store.revs['project.fcproj'] = 1;
    store.files['Raw/big.mp4'] = utf8.encode('x');
    store.revs['Raw/big.mp4'] = 1;
    final res = await SyncEngine(
      api,
      pid,
      'c1',
      Checkout(dir),
    ).pull(docOnly: true);
    expect(res.pulled, 1);
    expect(File('${dir.path}/Raw/big.mp4').existsSync(), isFalse);
  });

  test('pull keeps a dirty local file as a conflict copy', () async {
    store.files['project.fcproj'] = utf8.encode('remote');
    store.revs['project.fcproj'] = 2;
    w('project.fcproj', 'local-edit');
    final res = await SyncEngine(api, pid, 'c1', Checkout(dir)).pull();
    expect(res.conflicts, ['project.fcproj']);
    expect(File('${dir.path}/project.fcproj').readAsStringSync(), 'remote');
    expect(
      dir
          .listSync()
          .map((e) => e.path.split('/').last)
          .where((n) => n.contains('conflict')),
      isNotEmpty,
    );
  });

  test('pull drops clean files removed on the server, keeps dirty', () async {
    store.files['gone.txt'] = utf8.encode('x');
    store.revs['gone.txt'] = 1;
    final co = Checkout(dir);
    await SyncEngine(api, pid, 'c1', co).pull();
    store.files.remove('gone.txt');
    store.revs.remove('gone.txt');
    var res = await SyncEngine(api, pid, 'c1', co).pull();
    expect(File('${dir.path}/gone.txt').existsSync(), isFalse);
    expect(res.conflicts, isEmpty);

    store.files['dirty.txt'] = utf8.encode('remote');
    store.revs['dirty.txt'] = 1;
    await SyncEngine(api, pid, 'c1', co).pull();
    w('dirty.txt', 'edited-locally');
    store.files.remove('dirty.txt');
    res = await SyncEngine(api, pid, 'c1', co).pull();
    expect(res.conflicts, ['dirty.txt']);
    expect(File('${dir.path}/dirty.txt').existsSync(), isFalse);
    expect(
      dir
          .listSync()
          .map((e) => e.path.split('/').last)
          .where((n) => n.contains('conflict')),
      isNotEmpty,
    );
  });

  test('push uploads new, changed and deleted paths', () async {
    store.files['project.fcproj'] = utf8.encode('v1');
    store.revs['project.fcproj'] = 1;
    store.files['old.txt'] = utf8.encode('old');
    store.revs['old.txt'] = 1;
    final co = Checkout(dir);
    await SyncEngine(api, pid, 'c1', co).pull();

    w('project.fcproj', 'v2');
    w('new.txt', 'fresh');
    File('${dir.path}/old.txt').deleteSync();

    final res = await SyncEngine(api, pid, 'c1', co).push();
    expect(res.pushed, 3);
    expect(utf8.decode(store.files['project.fcproj']!), 'v2');
    expect(utf8.decode(store.files['new.txt']!), 'fresh');
    expect(store.files.containsKey('old.txt'), isFalse);
    // The manifest revs were refreshed from the server.
    expect(co.manifest['project.fcproj']!.rev, 'r2');
    expect(co.manifest['new.txt']!.rev, 'r1');
  });

  test('a push does not adopt remote revs for untouched files', () async {
    store.files['project.fcproj'] = utf8.encode('before lower thirds');
    store.revs['project.fcproj'] = 1;
    final co = Checkout(dir);
    final eng = SyncEngine(api, pid, 'c1', co);
    await eng.pull();

    store.files['project.fcproj'] = utf8.encode('web lower thirds');
    store.revs['project.fcproj'] = 2;
    await eng.push();

    expect(co.manifest['project.fcproj']!.rev, 'r1');
    final pulled = await eng.pull();
    expect(pulled.pulled, 1);
    expect(
      File('${dir.path}/project.fcproj').readAsStringSync(),
      'web lower thirds',
    );
  });

  test('push conflict keeps server bytes and retries ours', () async {
    store.files['a.txt'] = utf8.encode('remote-v1');
    store.revs['a.txt'] = 1;
    final co = Checkout(dir);
    final eng = SyncEngine(api, pid, 'c1', co);
    await eng.pull();
    w('a.txt', 'local-v2');
    // Someone else wrote rev 2 server-side.
    store.files['a.txt'] = utf8.encode('remote-v2');
    store.revs['a.txt'] = 2;
    store.staleOnce = {'a.txt'};
    final res = await eng.push();
    expect(res.conflicts, ['a.txt']);
    expect(utf8.decode(store.files['a.txt']!), 'local-v2');
    expect(
      dir
          .listSync()
          .map((e) => e.path.split('/').last)
          .where((n) => n.contains('conflict')),
      isNotEmpty,
    );
  });

  test('push adopts an untracked copy only when hashes match', () async {
    store.files['a.txt'] = utf8.encode('same bytes');
    store.revs['a.txt'] = 3;
    w('a.txt', 'same bytes');
    final eng = SyncEngine(api, pid, 'c1', Checkout(dir));
    final res = await eng.push();
    expect(res.pushed, 0);
    expect(store.uploads, 0);
    // Adopted into the manifest: a later server delete removes it locally.
    expect(eng.checkout.manifest['a.txt']?.rev, 'r3');
  });

  test('push keeps the server copy aside for a same-size content mismatch',
      () async {
    store.files['a.txt'] = utf8.encode('remote-aa');
    store.revs['a.txt'] = 3;
    store.staleOnce = {'a.txt'};
    w('a.txt', 'local-bbb');
    final eng = SyncEngine(api, pid, 'c1', Checkout(dir));
    final res = await eng.push();
    expect(res.pushed, 1);
    expect(res.conflicts, ['a.txt']);
    expect(utf8.decode(store.files['a.txt']!), 'local-bbb');
    expect(
      dir
          .listSync()
          .map((e) => e.path.split('/').last)
          .where((n) => n.contains('conflict')),
      isNotEmpty,
    );
  });

  test('push updates an untracked local file over the server rev', () async {
    store.files['a.txt'] = utf8.encode('remote-old');
    store.revs['a.txt'] = 2;
    w('a.txt', 'local-newer-content');
    final res = await SyncEngine(api, pid, 'c1', Checkout(dir)).push();
    expect(res.pushed, 1);
    expect(res.conflicts, isEmpty);
    expect(utf8.decode(store.files['a.txt']!), 'local-newer-content');
    expect(store.files.keys.where((n) => n.contains('conflict')), isEmpty);
  });

  test('conflict copies never upload back', () async {
    store.files['a.txt'] = utf8.encode('remote');
    store.revs['a.txt'] = 1;
    w('a (conflict 5).txt', 'server bytes kept aside');
    final res = await SyncEngine(api, pid, 'c1', Checkout(dir)).push();
    expect(res.pushed, 0);
    expect(store.uploads, 0);
    expect(store.files.containsKey('a (conflict 5).txt'), isFalse);
  });

  test('auto-save snapshots never upload', () async {
    w('Auto-Save/project-2026-01-01_00-00-00.fcproj', 'snapshot');
    final res = await SyncEngine(api, pid, 'c1', Checkout(dir)).push();
    expect(res.pushed, 0);
    expect(store.uploads, 0);
  });

  test('leftover render output never uploads back', () async {
    // Old client renders staged their mp4 under out/ inside the checkout.
    w('out/scene.mp4', 'render bytes');
    final res = await SyncEngine(api, pid, 'c1', Checkout(dir)).push();
    expect(res.pushed, 0);
    expect(store.uploads, 0);
    expect(store.files.containsKey('out/scene.mp4'), isFalse);
  });

  test('push recreates a file deleted server-side', () async {
    store.files['b.txt'] = utf8.encode('remote');
    store.revs['b.txt'] = 1;
    final co = Checkout(dir);
    await SyncEngine(api, pid, 'c1', co).pull();
    w('b.txt', 'local-new');
    store.files.remove('b.txt');
    store.revs.remove('b.txt');
    store.staleOnce = {'b.txt'};
    final res = await SyncEngine(api, pid, 'c1', co).push();
    expect(res.pushed, 1);
    expect(utf8.decode(store.files['b.txt']!), 'local-new');
  });

  test('delete conflict leaves the remote file to be pulled back', () async {
    store.files['c.txt'] = utf8.encode('remote');
    store.revs['c.txt'] = 1;
    final co = Checkout(dir);
    final eng = SyncEngine(api, pid, 'c1', co);
    await eng.pull();
    File('${dir.path}/c.txt').deleteSync();
    store.deleteStale = true;
    store.revs['c.txt'] = 2;
    await eng.push();
    expect(store.files.containsKey('c.txt'), isTrue);
    await eng.pull();
    expect(File('${dir.path}/c.txt').readAsStringSync(), 'remote');
  });

  test('prefetch stages remote media and records it clean', () async {
    store.files['project.fcproj'] = utf8.encode('{}');
    store.revs['project.fcproj'] = 1;
    store.files['Raw/a.png'] = utf8.encode('aaaa');
    store.revs['Raw/a.png'] = 2;
    store.files['Raw/b.png'] = utf8.encode('bbbb');
    store.revs['Raw/b.png'] = 1;
    store.files['Raw/c.mp4'] = utf8.encode('clip');
    store.revs['Raw/c.mp4'] = 1;
    // Finished renders are never staged: the editor cannot reference them.
    store.files['Exports/done.mp4'] = utf8.encode('render');
    store.revs['Exports/done.mp4'] = 1;
    final co = Checkout(dir);
    final eng = SyncEngine(api, pid, 'c1', co)
      ..prefetchGap = Duration.zero
      ..prefetchRate = 1 << 62;
    await eng.pull(docOnly: true);
    expect(await eng.prefetchMedia(), 2);
    expect(File('${dir.path}/Raw/a.png').readAsStringSync(), 'aaaa');
    expect(File('${dir.path}/Raw/b.png').readAsStringSync(), 'bbbb');
    expect(File('${dir.path}/Raw/c.mp4').existsSync(), isFalse);
    expect(File('${dir.path}/Exports/done.mp4').existsSync(), isFalse);
    expect(co.manifest['Raw/a.png']?.rev, 'r2');
    expect(File('${dir.path}/.wfm/prefetch.part').existsSync(), isFalse);
    // Staged files count as synced, not dirty.
    expect(await co.scan(), isEmpty);
  });

  test('prefetch leaves tracked and locally present files alone', () async {
    store.files['project.fcproj'] = utf8.encode('{}');
    store.revs['project.fcproj'] = 1;
    store.files['Raw/keep.png'] = utf8.encode('keep');
    store.revs['Raw/keep.png'] = 1;
    store.files['Raw/staged.png'] = utf8.encode('staged-remote');
    store.revs['Raw/staged.png'] = 1;
    final co = Checkout(dir);
    final eng = SyncEngine(api, pid, 'c1', co)
      ..prefetchGap = Duration.zero
      ..prefetchRate = 1 << 62;
    await eng.pull();
    // A tracked file the user deleted is not resurrected.
    File('${dir.path}/Raw/keep.png').deleteSync();
    // An untracked local copy belongs to the push flow.
    co.manifest.remove('Raw/staged.png');
    w('Raw/staged.png', 'staged-local');
    // Media that arrived on the server after the pull is what gets staged.
    store.files['Raw/gone.png'] = utf8.encode('new');
    store.revs['Raw/gone.png'] = 3;
    expect(await eng.prefetchMedia(), 1);
    expect(File('${dir.path}/Raw/keep.png').existsSync(), isFalse);
    expect(
      File('${dir.path}/Raw/staged.png').readAsStringSync(),
      'staged-local',
    );
    expect(File('${dir.path}/Raw/gone.png').readAsStringSync(), 'new');
    expect(co.manifest['Raw/gone.png']?.rev, 'r3');
  });

  test('prefetch keeps a file the user staged mid-download', () async {
    store.files['Raw/a.png'] = utf8.encode('remote');
    store.revs['Raw/a.png'] = 1;
    final api2 = Api(
      FakeClient({
        'GET /api/projects/$pid/manifest': (_) => [
              {
                'name': 'a.png',
                'path': 'Raw/a.png',
                'type': 'file',
                'rev': 'r1',
                'size': 6,
                'modified': 0,
              },
            ],
        'GET /api/projects/$pid/download': (req) {
          // The editor drops its own copy while the download is in flight.
          w('Raw/a.png', 'local-staged');
          return http.Response.bytes(utf8.encode('remote'), 200);
        },
      }),
    )..baseUrl = 'http://test';
    final eng = SyncEngine(api2, pid, 'c1', Checkout(dir))
      ..prefetchGap = Duration.zero
      ..prefetchRate = 1 << 62;
    expect(await eng.prefetchMedia(), 0);
    expect(File('${dir.path}/Raw/a.png').readAsStringSync(), 'local-staged');
    expect(File('${dir.path}/.wfm/prefetch.part').existsSync(), isFalse);
  });

  test('prefetch drops a torn partial and reports the failure', () async {
    store.files['Raw/a.png'] = utf8.encode('remote');
    store.revs['Raw/a.png'] = 1;
    store.failDownloads.add('Raw/a.png');
    final co = Checkout(dir);
    final eng = SyncEngine(api, pid, 'c1', co)
      ..prefetchGap = Duration.zero
      ..prefetchRate = 1 << 62;
    await expectLater(eng.prefetchMedia(), throwsA(isA<ApiException>()));
    expect(File('${dir.path}/.wfm/prefetch.part').existsSync(), isFalse);
    expect(File('${dir.path}/Raw/a.png').existsSync(), isFalse);
    expect(co.manifest.containsKey('Raw/a.png'), isFalse);
  });

  test('prefetch leaves a huge clip to the range reader', () async {
    final api2 = Api(
      FakeClient({
        'GET /api/projects/$pid/manifest': (_) => [
              {
                'name': 'huge.mp4',
                'path': 'Raw/huge.mp4',
                'type': 'file',
                'rev': 'r1',
                'size': 600 * 1024 * 1024,
                'modified': 0,
              },
              {
                'name': 'a.png',
                'path': 'Raw/a.png',
                'type': 'file',
                'rev': 'r1',
                'size': 4,
                'modified': 0,
              },
              {
                'name': 'fat.zip',
                'path': 'Raw/fat.zip',
                'type': 'file',
                'rev': 'r1',
                'size': 40 * 1024 * 1024,
                'modified': 0,
              },
            ],
        'GET /api/projects/$pid/download': (req) {
          final path = req.url.queryParameters['path']!;
          if (path.endsWith('huge.mp4') || path.endsWith('fat.zip')) {
            return http.Response('should not fetch', 500);
          }
          return http.Response.bytes(utf8.encode('aaaa'), 200);
        },
      }),
    )..baseUrl = 'http://test';
    final eng = SyncEngine(api2, pid, 'c1', Checkout(dir))
      ..prefetchGap = Duration.zero
      ..prefetchRate = 1 << 62;
    expect(await eng.prefetchMedia(), 1);
    expect(File('${dir.path}/Raw/huge.mp4').existsSync(), isFalse);
    expect(File('${dir.path}/Raw/fat.zip').existsSync(), isFalse);
    expect(File('${dir.path}/Raw/a.png').readAsStringSync(), 'aaaa');
  });

  test('prefetch stops on close and never runs twice', () async {
    store.files['Raw/a.png'] = utf8.encode('remote');
    store.revs['Raw/a.png'] = 1;
    final eng = SyncEngine(api, pid, 'c1', Checkout(dir))
      ..prefetchGap = Duration.zero
      ..prefetchRate = 1 << 62;
    eng.closed = true;
    expect(await eng.prefetchMedia(), 0);
    eng.closed = false;
    final first = eng.prefetchMedia();
    expect(await eng.prefetchMedia(), 0);
    expect(await first, 1);
  });

  test('preload stages the whole project tree', () async {
    store.files['project.fcproj'] = utf8.encode('{}');
    store.revs['project.fcproj'] = 1;
    store.files['Raw/clip.mp4'] = utf8.encode('clip');
    store.revs['Raw/clip.mp4'] = 2;
    store.files['Exports/done.mp4'] = utf8.encode('render');
    store.revs['Exports/done.mp4'] = 3;
    final co = Checkout(dir);
    final eng = SyncEngine(api, pid, 'c1', co);
    final progress = <String>[];
    eng.onProgress = (rel, done, total) => progress.add('$rel:$done/$total');
    final res = await eng.preload();
    expect(res.pulled, 3);
    expect(File('${dir.path}/project.fcproj').readAsStringSync(), '{}');
    expect(File('${dir.path}/Raw/clip.mp4').readAsStringSync(), 'clip');
    expect(File('${dir.path}/Exports/done.mp4').readAsStringSync(), 'render');
    expect(co.manifest['Raw/clip.mp4']?.rev, 'r2');
    expect(co.manifest['Exports/done.mp4']?.rev, 'r3');
    expect(await co.scan(), isEmpty);
    expect(progress, [
      'project.fcproj:1/3',
      'Raw/clip.mp4:2/3',
      'Exports/done.mp4:3/3',
    ]);
  });

  test('preload preserves local work and drops only clean deleted files',
      () async {
    for (final name in ['a.txt', 'c.txt', 'd.txt', 'e.txt', 'f.txt']) {
      store.files[name] = utf8.encode('$name-v1');
      store.revs[name] = 1;
    }
    final co = Checkout(dir);
    final eng = SyncEngine(api, pid, 'c1', co);
    await eng.pull();
    w('a.txt', 'local-edit');
    w('e.txt', 'deleted-local-edit');
    store.files['a.txt'] = utf8.encode('a.txt-v2');
    store.revs['a.txt'] = 2;
    store.files['c.txt'] = utf8.encode('c.txt-v2');
    store.revs['c.txt'] = 2;
    store.files.remove('d.txt');
    store.revs.remove('d.txt');
    store.files.remove('e.txt');
    store.revs.remove('e.txt');
    store.files['b.txt'] = utf8.encode('b-remote');
    store.revs['b.txt'] = 1;
    w('b.txt', 'b-local');
    final res = await eng.preload();
    expect(res.pulled, 1);
    expect(File('${dir.path}/a.txt').readAsStringSync(), 'local-edit');
    expect(File('${dir.path}/b.txt').readAsStringSync(), 'b-local');
    expect(File('${dir.path}/c.txt').readAsStringSync(), 'c.txt-v2');
    expect(File('${dir.path}/d.txt').existsSync(), isFalse);
    expect(File('${dir.path}/e.txt').readAsStringSync(), 'deleted-local-edit');
    expect(File('${dir.path}/f.txt').readAsStringSync(), 'f.txt-v1');
    expect(co.manifest.containsKey('d.txt'), isFalse);
  });

  test('preload keeps a file staged locally mid-download', () async {
    final api2 = Api(
      FakeClient({
        'GET /api/projects/$pid/manifest': (_) => [
              {
                'name': 'a.txt',
                'path': 'a.txt',
                'type': 'file',
                'rev': 'r1',
                'size': 6,
                'modified': 0,
              },
            ],
        'GET /api/projects/$pid/download': (_) {
          w('a.txt', 'local-staged');
          return http.Response.bytes(utf8.encode('remote'), 200);
        },
      }),
    )..baseUrl = 'http://test';
    final co = Checkout(dir);
    final eng = SyncEngine(api2, pid, 'c1', co);
    final res = await eng.preload();
    expect(res.pulled, 0);
    expect(File('${dir.path}/a.txt').readAsStringSync(), 'local-staged');
    expect(File('${dir.path}/.wfm/preload.part').existsSync(), isFalse);
    expect(co.manifest.containsKey('a.txt'), isFalse);
  });

  test('preload drops a torn partial and reports the failure', () async {
    store.files['a.txt'] = utf8.encode('remote');
    store.revs['a.txt'] = 1;
    store.failDownloads.add('a.txt');
    final co = Checkout(dir);
    final eng = SyncEngine(api, pid, 'c1', co);
    await expectLater(eng.preload(), throwsA(isA<ApiException>()));
    expect(File('${dir.path}/.wfm/preload.part').existsSync(), isFalse);
    expect(File('${dir.path}/a.txt').existsSync(), isFalse);
    expect(co.manifest.containsKey('a.txt'), isFalse);
  });

  test('conflictPath nests inside the parent folder', () {
    final co = Checkout(dir);
    expect(co.conflictPath('Raw/a.mp4', 5), 'Raw/a (conflict 5).mp4');
    expect(co.conflictPath('a.txt', 5), 'a (conflict 5).txt');
    expect(co.conflictPath('noext', 5), 'noext (conflict 5)');
  });

  test('scan reports only divergent files', () async {
    store.files['same.txt'] = utf8.encode('x');
    store.revs['same.txt'] = 1;
    final co = Checkout(dir);
    await SyncEngine(api, pid, 'c1', co).pull();
    expect(await co.scan(), isEmpty);
    w('same.txt', 'changed');
    w('extra.txt', 'untracked');
    expect((await co.scan()).toSet(), {'same.txt', 'extra.txt'});
    File('${dir.path}/extra.txt').deleteSync();
    File('${dir.path}/same.txt').deleteSync();
    expect((await co.scan()).toSet(), {'same.txt'});
  });

  group('runner', () {
    late File exe;
    late _Proc proc;
    late List<List<String>> spawned;
    late List<Map<String, String>> spawnEnvs;
    late CraftRunner runner;

    setUp(() {
      exe = File('${dir.path}/wfm-filmcraft')..createSync();
      spawned = [];
      spawnEnvs = [];
      proc = _Proc();
      runner = CraftRunner(
        api,
        spawn: (e, args, {workingDirectory, env}) async {
          spawned.add([e, ...args]);
          final spawnEnv = env!;
          spawnEnvs.add(Map.of(spawnEnv));
          File(spawnEnv['WFM_READY_FILE']!).createSync(recursive: true);
          return proc;
        },
        pushInterval: const Duration(milliseconds: 20),
        beatInterval: const Duration(milliseconds: 15),
        readyTimeout: const Duration(milliseconds: 20),
      );
    });

    test('open locks, pulls, spawns and releases on exit', () async {
      store.files['project.fcproj'] = utf8.encode('{}');
      store.revs['project.fcproj'] = 1;
      final run = await runner.open(
        'filmcraft',
        pid,
        dir,
        exe.path,
        takeOver: (_) async => false,
        lockLost: (_) {},
      );
      expect(spawned.single[1], endsWith('project.fcproj'));
      expect(spawned.single[2], '--control');
      expect(int.parse(spawned.single[3]), greaterThan(0));
      expect(spawnEnvs.single['WFM_FILMCRAFT_CONTROL_TOKEN'], hasLength(64));
      expect(spawnEnvs.single['WFM_AI_CONTROL_FILE'], endsWith('ai-control'));
      expect(run.clientId, startsWith('filmcraft:'));
      expect(run.lockKind, 'edit');
      w('project.fcproj', '{"edited":true}');
      proc.done.complete(0);
      await run.done.future;
      expect(utf8.decode(store.files['project.fcproj']!), '{"edited":true}');
      expect(run.released, isTrue);
      expect(runner.runs, isEmpty);
    });

    test('open can use an embedded spawn without a binary', () async {
      store.files['project.fcproj'] = utf8.encode('{}');
      store.revs['project.fcproj'] = 1;
      final embeddedProc = _Proc();
      String? exe;
      final run = await runner.open(
        'filmcraft',
        pid,
        dir,
        'embedded-filmcraft',
        exeRequired: false,
        spawn: (e, a, {workingDirectory, env}) async {
          exe = e;
          File(env!['WFM_READY_FILE']!).createSync(recursive: true);
          return embeddedProc;
        },
        takeOver: (_) async => false,
        lockLost: (_) {},
      );
      expect(exe, 'embedded-filmcraft');
      embeddedProc.done.complete(0);
      await run.done.future;
      expect(runner.runs, isEmpty);
    });

    test(
      'a push-requested marker uploads without waiting for the scanner',
      () async {
        store.files['project.fcproj'] = utf8.encode('{}');
        store.revs['project.fcproj'] = 1;
        final r2 = CraftRunner(
          api,
          spawn: (e, a, {workingDirectory, env}) async {
            File(env!['WFM_READY_FILE']!).createSync(recursive: true);
            return proc;
          },
          pushInterval: const Duration(hours: 1),
          readyTimeout: const Duration(milliseconds: 20),
        );
        final run = await r2.open(
          'filmcraft',
          pid,
          dir,
          exe.path,
          takeOver: (_) async => false,
          lockLost: (_) {},
        );
        w('project.fcproj', '{"saved":true}');
        final mark = File('${dir.path}/.wfm/push-requested')
          ..createSync(recursive: true);
        mark.writeAsStringSync('1');
        await until(
          () =>
              !mark.existsSync() &&
              utf8.decode(store.files['project.fcproj']!) == '{"saved":true}',
        );
        expect(mark.existsSync(), isFalse);
        expect(utf8.decode(store.files['project.fcproj']!), '{"saved":true}');
        proc.done.complete(0);
        await run.done.future;
        // A closed engine refuses new work instead of linking strays.
        expect(await run.engine.push(), isA<SyncResult>());
      },
    );

    test('a failing push-requested push lands on the run', () async {
      store.files['project.fcproj'] = utf8.encode('{}');
      store.revs['project.fcproj'] = 1;
      final r2 = CraftRunner(
        api,
        spawn: (e, a, {workingDirectory, env}) async {
          File(env!['WFM_READY_FILE']!).createSync(recursive: true);
          return proc;
        },
        pushInterval: const Duration(hours: 1),
        readyTimeout: const Duration(milliseconds: 20),
      );
      final run = await r2.open(
        'filmcraft',
        pid,
        dir,
        exe.path,
        takeOver: (_) async => false,
        lockLost: (_) {},
      );
      store.failUploads = true;
      w('project.fcproj', '{"saved":true}');
      File('${dir.path}/.wfm/push-requested')
        ..createSync(recursive: true)
        ..writeAsStringSync('1');
      await until(() => run.lastError != null);
      expect(run.lastError, isNotNull);
      proc.done.complete(0);
      await run.done.future;
    });

    test('refuses a second open of the same project', () async {
      await runner.open(
        'filmcraft',
        pid,
        dir,
        exe.path,
        takeOver: (_) async => false,
        lockLost: (_) {},
      );
      expect(
        runner.open(
          'filmcraft',
          pid,
          dir,
          exe.path,
          takeOver: (_) async => false,
          lockLost: (_) {},
        ),
        throwsA(isA<CraftOpenException>()),
      );
      proc.done.complete(0);
      await runner.runs.values.first.done.future;
    });

    test('a second open mid-flight is refused too', () async {
      final first = runner.open(
        'filmcraft',
        pid,
        dir,
        exe.path,
        takeOver: (_) async => false,
        lockLost: (_) {},
      );
      await expectLater(
        runner.open(
          'filmcraft',
          pid,
          dir,
          exe.path,
          takeOver: (_) async => false,
          lockLost: (_) {},
        ),
        throwsA(
          predicate((e) => e is CraftOpenException && e.kind == 'alreadyOpen'),
        ),
      );
      final run = await first;
      proc.done.complete(0);
      await run.done.future;
    });

    test('editor stdout lands in the run log', () async {
      final run = await runner.open(
        'filmcraft',
        pid,
        dir,
        exe.path,
        takeOver: (_) async => false,
        lockLost: (_) {},
      );
      proc.out.add(utf8.encode('hello\nworld\n'));
      proc.err.add(utf8.encode('oops\n'));
      await until(() => run.log.lines.any((l) => l.contains('err| oops')));
      expect(run.log.lines.any((l) => l.contains('out| hello')), isTrue);
      expect(run.log.lines.any((l) => l.contains('out| world')), isTrue);
      expect(run.log.lines.any((l) => l.contains('pid 4242')), isTrue);
      await run.log.close();
      final txt = await File('${dir.path}/.wfm/run.log').readAsString();
      expect(txt, contains('[filmcraft:p1]'));
      expect(txt, contains('out| hello'));
      proc.done.complete(0);
      await run.done.future;
    });

    test('heartbeat errors are logged, not swallowed', () async {
      final run = await runner.open(
        'filmcraft',
        pid,
        dir,
        exe.path,
        takeOver: (_) async => false,
        lockLost: (_) {},
      );
      store.failHeartbeat = true;
      await until(
        () => run.log.lines.any((l) => l.contains('heartbeat failed')),
      );
      expect(run.lockLost, isFalse);
      proc.done.complete(0);
      await run.done.future;
    });

    test('a lazy open prefetches remote media into the checkout', () async {
      store.files['project.fcproj'] = utf8.encode('{}');
      store.revs['project.fcproj'] = 1;
      store.files['Raw/clip.mp4'] = utf8.encode('media');
      store.revs['Raw/clip.mp4'] = 1;
      store.files['Raw/still.png'] = utf8.encode('still');
      store.revs['Raw/still.png'] = 1;
      final run = await runner.open(
        'filmcraft',
        pid,
        dir,
        exe.path,
        takeOver: (_) async => false,
        lockLost: (_) {},
        pullMedia: false,
      );
      await until(
        () => run.checkout.manifest['Raw/still.png']?.rev == 'r1',
      );
      expect(File('${dir.path}/Raw/still.png').readAsStringSync(), 'still');
      expect(File('${dir.path}/Raw/clip.mp4').existsSync(), isFalse);
      proc.done.complete(0);
      await run.done.future;
    });

    test('a failed prefetch logs on the run and never kills it', () async {
      store.files['project.fcproj'] = utf8.encode('{}');
      store.revs['project.fcproj'] = 1;
      store.files['Raw/still.png'] = utf8.encode('media');
      store.revs['Raw/still.png'] = 1;
      store.failDownloads.add('Raw/still.png');
      final run = await runner.open(
        'filmcraft',
        pid,
        dir,
        exe.path,
        takeOver: (_) async => false,
        lockLost: (_) {},
        pullMedia: false,
      );
      await until(
        () => run.log.lines.any((l) => l.contains('prefetch stopped')),
      );
      proc.done.complete(0);
      await run.done.future;
    });

    test('open stages the WFM key map and hands it to the editor', () async {
      store.files['project.fcproj'] = utf8.encode('{}');
      store.revs['project.fcproj'] = 1;
      store.shortcuts = {
        'edit.rippleDelete': 'Shift+Q',
        'file.newBin@Project': '',
        'sc.view.focusMode': 'F9',
        'dc.slide.next': 'N',
      };
      Map<String, String>? spawnEnv;
      final r2 = CraftRunner(
        api,
        spawn: (e, a, {workingDirectory, env}) async {
          spawnEnv = env;
          File(env!['WFM_READY_FILE']!).createSync(recursive: true);
          return proc;
        },
        readyTimeout: const Duration(milliseconds: 20),
      );
      final run = await r2.open(
        'filmcraft',
        pid,
        dir,
        exe.path,
        takeOver: (_) async => false,
        lockLost: (_) {},
      );
      final b = jsonDecode(
        await File(spawnEnv!['WFM_SHORTCUTS']!).readAsString(),
      )['b'] as Map;
      expect(b, {'edit.rippleDelete': 'Shift+Q', 'file.newBin@Project': ''});
      proc.done.complete(0);
      await run.done.future;
    });

    test('craftBindings picks each craft\'s share of the key map', () {
      final all = {'edit.undo': 'Alt+Q', 'sc.a': 'X', 'dc.b': 'Y'};
      expect(craftBindings('filmcraft', all), {'edit.undo': 'Alt+Q'});
      expect(craftBindings('scriptcraft', all), {'a': 'X'});
      expect(craftBindings('deckcraft', all), {'b': 'Y'});
    });

    test('status reports the open phases', () async {
      store.files['project.fcproj'] = utf8.encode('{}');
      store.revs['project.fcproj'] = 1;
      final phases = <String>[];
      final run = await runner.open(
        'filmcraft',
        pid,
        dir,
        exe.path,
        takeOver: (_) async => false,
        lockLost: (_) {},
        pullMedia: false,
        status: (phase, done, total) => phases.add(phase),
      );
      expect(phases, containsAllInOrder(['lock', 'pull', 'index', 'spawn']));
      proc.done.complete(0);
      await run.done.future;
    });

    test('missing binary refuses before locking', () {
      expect(
        runner.open(
          'filmcraft',
          pid,
          dir,
          '${dir.path}/nope',
          takeOver: (_) async => false,
          lockLost: (_) {},
        ),
        throwsA(
          predicate((e) => e is CraftOpenException && e.kind == 'missing'),
        ),
      );
    });

    test('declined take-over leaves the lock alone', () {
      store.locked = true;
      expect(
        runner.open(
          'filmcraft',
          pid,
          dir,
          exe.path,
          takeOver: (_) async => false,
          lockLost: (_) {},
        ),
        throwsA(
          predicate((e) => e is CraftOpenException && e.kind == 'declined'),
        ),
      );
    });

    test('forced take-over reacquires and continues', () async {
      var calls = 0;
      final api2 = Api(
        FakeClient({
          'POST /api/projects/p1/media-token': (_) => {'token': 'scoped'},
          'POST /api/projects/p1/locks': (_) {
            calls++;
            return calls == 1
                ? http.Response(
                    jsonEncode({
                      'acquired': false,
                      'lock': {'holder': 'ada', 'label': '', 'expiresAt': 0},
                    }),
                    409,
                  )
                : {'acquired': true, 'lock': {}};
          },
          'GET /api/projects/p1/manifest': (_) => [],
          'GET /api/projects/p1/download': (_) => http.Response.bytes([], 200),
        }),
      )..baseUrl = 'http://test';
      Map<String, String>? spawnEnv;
      final r2 = CraftRunner(
        api2,
        spawn: (e, a, {workingDirectory, env}) async {
          spawnEnv = env;
          File(env!['WFM_READY_FILE']!).createSync(recursive: true);
          return proc;
        },
        readyTimeout: const Duration(milliseconds: 20),
      );
      final run = await r2.open(
        'filmcraft',
        pid,
        dir,
        exe.path,
        takeOver: (holder) async {
          expect(holder, 'ada');
          return true;
        },
        lockLost: (_) {},
        pullMedia: false,
      );
      expect(calls, 2);
      expect(spawnEnv?['FILMCRAFT_REMOTE_URL'], 'http://test');
      expect(spawnEnv?['FILMCRAFT_REMOTE_PROJECT'], pid);
      expect(spawnEnv?['FILMCRAFT_REMOTE_ROOT'], dir.path);
      expect(spawnEnv?['FILMCRAFT_REMOTE_TOKEN'], 'scoped');
      proc.done.complete(0);
      await run.done.future;
    });

    test('lazy open writes the remote index for the editor', () async {
      final proc = _Proc();
      final api2 = Api(
        FakeClient({
          'POST /api/projects/p1/media-token': (_) => {'token': 'scoped'},
          'POST /api/projects/p1/locks': (_) => {'acquired': true},
          'GET /api/projects/p1/manifest': (_) => [
                {'name': 'Raw', 'path': 'Raw', 'type': 'dir'},
                {'name': 'A-Roll', 'path': 'Raw/A-Roll', 'type': 'dir'},
                {'name': 'Exports', 'path': 'Exports', 'type': 'dir'},
                {
                  'name': 'clip.wav',
                  'path': 'Raw/A-Roll/clip.wav',
                  'type': 'file',
                  'rev': 'r1',
                  'size': 10,
                  'modified': 0,
                },
                {
                  'name': 'project.fcproj',
                  'path': 'project.fcproj',
                  'type': 'file',
                  'rev': 'r2',
                  'size': 2,
                  'modified': 0,
                },
                {
                  'name': 'notes.txt',
                  'path': 'Raw/notes.txt',
                  'type': 'file',
                  'rev': 'r3',
                  'size': 3,
                  'modified': 0,
                },
                {
                  'name': 'out.mp4',
                  'path': 'Exports/out.mp4',
                  'type': 'file',
                  'rev': 'r4',
                  'size': 4,
                  'modified': 0,
                },
                {
                  'name': 'shot.PNG',
                  'path': 'Raw/shot.PNG',
                  'type': 'file',
                  'rev': 'r5',
                  'size': 5,
                  'modified': 0,
                },
              ],
          'GET /api/projects/p1/download': (_) => http.Response.bytes([], 200),
        }),
      )..baseUrl = 'http://test';
      // A file imported into the checkout but not yet pushed still belongs in
      // the index — the editor must resolve it on the next open.
      await Directory('${dir.path}/Raw/Staged').create(recursive: true);
      await File('${dir.path}/Raw/Staged/new.wav').writeAsBytes([0]);
      await File('${dir.path}/Raw/Staged/draft.fcproj').writeAsBytes([0]);
      await Directory('${dir.path}/Exports').create(recursive: true);
      await File('${dir.path}/Exports/out.mp4').writeAsBytes([0]);
      // A leftover render scratch dir is scratch, not index media.
      await Directory('${dir.path}/out').create(recursive: true);
      await File('${dir.path}/out/scene.mp4').writeAsBytes([0]);
      final r2 = CraftRunner(
        api2,
        spawn: (e, a, {workingDirectory, env}) async {
          File(env!['WFM_READY_FILE']!).createSync(recursive: true);
          return proc;
        },
        readyTimeout: const Duration(milliseconds: 20),
      );
      final run = await r2.open(
        'filmcraft',
        pid,
        dir,
        exe.path,
        takeOver: (_) async => false,
        lockLost: (_) {},
        pullMedia: false,
      );
      final ix = jsonDecode(
        await File('${dir.path}/.wfm/remote.json').readAsString(),
      );
      expect(ix['folders'], ['Raw', 'Raw/A-Roll', 'Raw/Staged']);
      expect(ix['media'], [
        'Raw/A-Roll/clip.wav',
        'Raw/Staged/new.wav',
        'Raw/shot.PNG',
      ]);
      proc.done.complete(0);
      await run.done.future;
    });

    test('force-fail when still locked reports locked', () {
      store.locked = true;
      expect(
        runner.open(
          'filmcraft',
          pid,
          dir,
          exe.path,
          takeOver: (_) async => true,
          lockLost: (_) {},
        ),
        throwsA(
          predicate((e) => e is CraftOpenException && e.kind == 'locked'),
        ),
      );
    });

    test('spawn failure releases the lock', () async {
      var releases = 0;
      final api2 = Api(
        FakeClient({
          'POST /api/projects/p1/media-token': (_) => {'token': 'scoped'},
          'POST /api/projects/p1/locks': (_) => {'acquired': true},
          'DELETE /api/projects/p1/locks': (_) {
            releases++;
            return {'ok': true};
          },
          'GET /api/projects/p1/manifest': (_) => [],
        }),
      )..baseUrl = 'http://test';
      final r2 = CraftRunner(
        api2,
        spawn: (e, a, {workingDirectory, env}) async =>
            throw StateError('no spawn'),
        readyTimeout: const Duration(milliseconds: 20),
      );
      await expectLater(
        r2.open(
          'filmcraft',
          pid,
          dir,
          exe.path,
          takeOver: (_) async => false,
          lockLost: (_) {},
        ),
        throwsStateError,
      );
      expect(releases, 1);
    });

    test('an editor that dies during startup releases the lock', () async {
      var releases = 0;
      final api2 = Api(
        FakeClient({
          'POST /api/projects/p1/media-token': (_) => {'token': 'scoped'},
          'POST /api/projects/p1/locks': (_) => {'acquired': true},
          'DELETE /api/projects/p1/locks': (_) {
            releases++;
            return {'ok': true};
          },
          'GET /api/projects/p1/manifest': (_) => [],
        }),
      )..baseUrl = 'http://test';
      final dead = _Proc()..done.complete(1);
      final r2 = CraftRunner(
        api2,
        spawn: (e, a, {workingDirectory, env}) async => dead,
        readyTimeout: const Duration(milliseconds: 50),
      );
      await expectLater(
        r2.open(
          'filmcraft',
          pid,
          dir,
          exe.path,
          takeOver: (_) async => false,
          lockLost: (_) {},
        ),
        throwsA(
            isA<CraftOpenException>().having((e) => e.kind, 'kind', 'exited')),
      );
      expect(releases, 1);
      expect(r2.runs, isEmpty);
    });

    test('a dead editor is noticed when its exit future never completes',
        () async {
      var releases = 0;
      final api2 = Api(
        FakeClient({
          'POST /api/projects/p1/media-token': (_) => {'token': 'scoped'},
          'POST /api/projects/p1/locks': (_) => {'acquired': true},
          'DELETE /api/projects/p1/locks': (_) {
            releases++;
            return {'ok': true};
          },
          'GET /api/projects/p1/manifest': (_) => [],
        }),
      )..baseUrl = 'http://test';
      final hung = _Proc()..running = false;
      final r2 = CraftRunner(
        api2,
        spawn: (e, a, {workingDirectory, env}) async => hung,
        readyTimeout: const Duration(seconds: 30),
      );
      await expectLater(
        r2.open(
          'filmcraft',
          pid,
          dir,
          exe.path,
          takeOver: (_) async => false,
          lockLost: (_) {},
        ),
        throwsA(
            isA<CraftOpenException>().having((e) => e.kind, 'kind', 'exited')),
      );
      expect(hung.killed, isFalse);
      expect(releases, 1);
      expect(r2.runs, isEmpty);
    });

    test('a real editor process that never readies is killed', () async {
      final script = File('${dir.path}/stay-open');
      script.writeAsStringSync('#!/bin/sh\nsleep 30\n');
      Process.runSync('chmod', ['755', script.path]);
      final r2 =
          CraftRunner(api, readyTimeout: const Duration(milliseconds: 80));
      await expectLater(
        r2.open(
          'filmcraft',
          pid,
          dir,
          script.path,
          takeOver: (_) async => false,
          lockLost: (_) {},
        ),
        throwsStateError,
      );
      expect(r2.runs, isEmpty);
    });

    test('an editor that never opens is killed at the ready timeout', () async {
      var releases = 0;
      final api2 = Api(
        FakeClient({
          'POST /api/projects/p1/media-token': (_) => {'token': 'scoped'},
          'POST /api/projects/p1/locks': (_) => {'acquired': true},
          'DELETE /api/projects/p1/locks': (_) {
            releases++;
            return {'ok': true};
          },
          'GET /api/projects/p1/manifest': (_) => [],
        }),
      )..baseUrl = 'http://test';
      final stuck = _Proc();
      File('${dir.path}/.wfm/editor-error')
        ..createSync(recursive: true)
        ..writeAsStringSync('stale');
      final embeddedState = File('${dir.path}/.wfm/editor-state')
        ..createSync(recursive: true)
        ..writeAsStringSync('stale');
      final openLog = CraftLog('filmcraft:p1');
      final r2 = CraftRunner(
        api2,
        spawn: (e, a, {workingDirectory, env}) async {
          embeddedState.writeAsStringSync('wake-sent');
          return stuck;
        },
        readyTimeout: const Duration(milliseconds: 50),
      );
      await expectLater(
        r2.open(
          'filmcraft',
          pid,
          dir,
          exe.path,
          takeOver: (_) async => false,
          lockLost: (_) {},
          log: openLog,
        ),
        throwsStateError,
      );
      await stuck.done.future.timeout(const Duration(seconds: 5));
      expect(stuck.killed, isTrue);
      expect(releases, 1);
      expect(r2.runs, isEmpty);
      expect(openLog.lines.any((l) => l.contains('embedded error:')), isFalse);
      expect(openLog.lines.any((l) => l.contains('embedded state: wake-sent')),
          isTrue);
    });

    test('an embedded editor error fails startup early', () async {
      var releases = 0;
      final api2 = Api(
        FakeClient({
          'POST /api/projects/p1/media-token': (_) => {'token': 'scoped'},
          'POST /api/projects/p1/locks': (_) => {'acquired': true},
          'DELETE /api/projects/p1/locks': (_) {
            releases++;
            return {'ok': true};
          },
          'GET /api/projects/p1/manifest': (_) => [],
        }),
      )..baseUrl = 'http://test';
      final stuck = _Proc();
      final embeddedError = File('${dir.path}/.wfm/editor-error');
      final embeddedState = File('${dir.path}/.wfm/editor-state');
      final openLog = CraftLog('filmcraft:p1');
      final r2 = CraftRunner(
        api2,
        spawn: (e, a, {workingDirectory, env}) async {
          embeddedError.writeAsStringSync('metal unavailable');
          embeddedState.writeAsStringSync('app-created');
          return stuck;
        },
        readyTimeout: const Duration(seconds: 5),
      );
      await expectLater(
        r2.open(
          'filmcraft',
          pid,
          dir,
          exe.path,
          takeOver: (_) async => false,
          lockLost: (_) {},
          log: openLog,
        ),
        throwsA(predicate((e) =>
            e is StateError &&
            e.message == 'embedded editor failed during startup')),
      );
      await stuck.done.future.timeout(const Duration(seconds: 5));
      expect(stuck.killed, isTrue);
      expect(releases, 1);
      expect(r2.runs, isEmpty);
      expect(
          openLog.lines
              .any((l) => l.contains('embedded error: metal unavailable')),
          isTrue);
      expect(
          openLog.lines.any((l) => l.contains('embedded state: app-created')),
          isTrue);
    });

    test('an editor that readies after spawn still opens', () async {
      final late = _Proc();
      final r2 = CraftRunner(
        api,
        spawn: (e, a, {workingDirectory, env}) async {
          Timer(const Duration(milliseconds: 80), () {
            File(env!['WFM_READY_FILE']!).createSync(recursive: true);
          });
          return late;
        },
        readyTimeout: const Duration(seconds: 2),
      );
      final run = await r2.open(
        'filmcraft',
        pid,
        dir,
        exe.path,
        takeOver: (_) async => false,
        lockLost: (_) {},
        dataDir: '${dir.path}/craftdata',
      );
      expect(r2.runs, isNotEmpty);
      late.done.complete(0);
      await run.done.future;
    });

    test('a project with no doc on the server names the new one', () async {
      Map<String, String>? spawnEnv;
      final r2 = CraftRunner(
        api,
        spawn: (e, a, {workingDirectory, env}) async {
          spawnEnv = Map.of(env!);
          File(env['WFM_READY_FILE']!).createSync(recursive: true);
          return proc;
        },
        readyTimeout: const Duration(milliseconds: 20),
      );
      final run = await r2.open(
        'filmcraft',
        pid,
        dir,
        exe.path,
        takeOver: (_) async => false,
        lockLost: (_) {},
        projectName: 'The Pico Neo 3 Pro',
      );
      final doc = File('${dir.path}/project.fcproj');
      expect(doc.existsSync(), isFalse);
      expect(spawnEnv!['WFM_PROJECT_NAME'], 'The Pico Neo 3 Pro');
      expect(spawned.isEmpty, isTrue);
      expect(run.log.lines.any((l) => l.contains('no project doc')), isTrue);
      proc.done.complete(0);
      await run.done.future;
    });

    test('heartbeat loss marks the run', () async {
      var lost = false;
      final run = await runner.open(
        'filmcraft',
        pid,
        dir,
        exe.path,
        takeOver: (_) async => false,
        lockLost: (_) => lost = true,
      );
      store.locked = true;
      await until(() => lost);
      expect(lost, isTrue);
      expect(run.lockLost, isTrue);
      proc.done.complete(0);
      await run.done.future;
    });

    test('scanner pushes dirty files while open', () async {
      await runner.open(
        'filmcraft',
        pid,
        dir,
        exe.path,
        takeOver: (_) async => false,
        lockLost: (_) {},
      );
      w('note.txt', 'sync-me');
      await until(() => store.files['note.txt'] != null);
      expect(store.files['note.txt'] != null, isTrue);
      proc.done.complete(0);
      await runner.runs.values.first.done.future;
    });

    test('sync status file reports pushes to the editor', () async {
      final run = await runner.open(
        'filmcraft',
        pid,
        dir,
        exe.path,
        takeOver: (_) async => false,
        lockLost: (_) {},
      );
      final f = File('${dir.path}/.wfm/sync.json');
      expect(jsonDecode(f.readAsStringSync())['state'], 'idle');
      w('note.txt', 'sync-me');
      Map<String, Object?>? st;
      await until(() {
        try {
          st = jsonDecode(f.readAsStringSync()) as Map<String, Object?>;
        } catch (_) {
          return false;
        }
        return st?['state'] == 'idle' && st?['file'] != null;
      });
      expect(st?['state'], 'idle');
      expect(['note.txt', 'wfm-filmcraft'].contains(st?['file']), isTrue);
      expect(st?['sent'], st?['bytes']);
      expect(run.syncInfo['phase'], 'push');
      proc.done.complete(0);
      await run.done.future;
    });

    test('shutdown kills children and releases', () async {
      await runner.open(
        'filmcraft',
        pid,
        dir,
        exe.path,
        takeOver: (_) async => false,
        lockLost: (_) {},
      );
      await runner.shutdown();
      expect(proc.killed, isTrue);
      expect(runner.runs, isEmpty);
    });

    test('media pull failure releases the lock and rethrows', () async {
      store.files['Raw/clip.mp4'] = utf8.encode('x');
      store.revs['Raw/clip.mp4'] = 1;
      store.failDownloads = {'Raw/clip.mp4'};
      await expectLater(
        runner.open(
          'filmcraft',
          pid,
          dir,
          exe.path,
          takeOver: (_) async => false,
          lockLost: (_) {},
        ),
        throwsA(anything),
      );
      expect(runner.runs, isEmpty);
    });

    test('scanner push failure lands on the run', () async {
      final run = await runner.open(
        'filmcraft',
        pid,
        dir,
        exe.path,
        takeOver: (_) async => false,
        lockLost: (_) {},
      );
      await Future.delayed(const Duration(milliseconds: 40));
      store.failManifest = true;
      for (var i = 0; i < 50 && run.lastError == null; i++) {
        await Future.delayed(const Duration(milliseconds: 10));
      }
      expect(run.lastError, isNotNull);
      proc.done.complete(0);
      await run.done.future;
    });

    test('default spawn runs a real binary and shutdown kills it', () async {
      final sh = File('${dir.path}/spawn.sh')
        ..writeAsStringSync('#!/bin/sh\ntouch "\$WFM_READY_FILE"\nsleep 60\n');
      Process.runSync('chmod', ['+x', sh.path]);
      final r = CraftRunner(api, readyTimeout: const Duration(seconds: 2));
      final run = await r.open(
        'filmcraft',
        pid,
        dir,
        sh.path,
        takeOver: (_) async => false,
        lockLost: (_) {},
        pullMedia: false,
      );
      await r.shutdown();
      await run.done.future;
      expect(run.released, isTrue);
    });

    test('lockKindOf maps the other crafts', () {
      expect(CraftRunner.lockKindOf('scriptcraft'), 'script');
      expect(CraftRunner.lockKindOf('deckcraft'), 'deck');
      expect(CraftRunner.lockKindOf('filmcraft'), 'edit');
      expect(newRunId().length, 32);
    });
  });

  group('craft log', () {
    tearDown(() => CraftLog.closeGlobal());

    test('lines are stamped, capped and mirrored to files', () async {
      final log = CraftLog('t');
      for (var i = 0; i < CraftLog.maxLines + 50; i++) {
        log.add('line $i');
      }
      expect(log.lines.length, CraftLog.maxLines);
      expect(log.lines.last, contains('line ${CraftLog.maxLines + 49}'));
      final g = await CraftLog.initGlobal(dir);
      expect((await CraftLog.initGlobal(dir)).path, g.path);
      log.add('after global');
      await log.attach(File('${dir.path}/.wfm/run.log'));
      log.add('after attach');
      expect(log.path, endsWith('run.log'));
      await log.close();
      final txt = await File('${dir.path}/.wfm/run.log').readAsString();
      expect(txt, contains('[t] '));
      expect(txt, contains('after attach'));
      await CraftLog.closeGlobal();
      expect((await g.readAsString()).contains('after global'), isTrue);
    });

    test('attach failure leaves the log usable', () async {
      w('block', 'x');
      final log = CraftLog('t');
      await log.attach(File('${dir.path}/block/run.log'));
      log.add('still works');
      expect(log.lines.last, contains('still works'));
      await log.close();
    });

    test('attachOutput folds process output into the log', () async {
      final log = CraftLog('x');
      final c = StreamController<List<int>>();
      log.attachOutput(c.stream, 'out');
      c.add(utf8.encode('hello\nworld\n'));
      await until(() => log.lines.any((l) => l.contains('out| world')));
      expect(log.lines.any((l) => l.contains('out| hello')), isTrue);
      await c.close();
    });
  });
}
