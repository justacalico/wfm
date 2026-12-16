import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:wfm/api.dart';
import 'package:wfm/craft/client_render.dart';
import 'package:wfm/craft/log.dart';
import 'package:wfm/craft/runner.dart';
import 'package:wfm/craft/sync.dart';
import 'package:wfm/platform_io.dart';
import 'helpers.dart';

class _Proc implements CraftProcess {
  final done = Completer<int>();
  bool killed = false;
  bool running = true;
  @override
  int get pid => 777;
  @override
  Future<int> get exit => done.future;
  @override
  Stream<List<int>> get stdout => const Stream.empty();
  @override
  Stream<List<int>> get stderr => const Stream.empty();
  @override
  void kill() {
    killed = true;
    running = false;
    if (!done.isCompleted) done.complete(0);
  }

  @override
  bool get alive => running;
}

class _CtlError {
  _CtlError(this.msg);
  final String msg;
}

void main() {
  late Directory dir;
  late Api api;
  late _Proc proc;
  late ServerSocket server;
  late List<Map<String, dynamic>> envs;
  late List<String> controlTokens;
  late List<String> statuses;
  late List<String> uploads;
  late List<Map<String, dynamic>> exportParams;
  late String? finishError;
  var canceled = false;
  var neverUp = false;
  var chunked = 0;
  var jobPolls = 0;
  dynamic jobsReply = () => [
        {'id': 7, 'progress': 1.0, 'status': 'muxing'}
      ];
  const pid = 'p1';
  final job = RenderJob.fromJson({
    'id': 'r1',
    'status': 'running',
    'outputName': 'scene',
    'mode': 'client',
    'spec': jsonEncode({
      'params': {'format': 'h264'},
      'sequence': 21,
    }),
  });

  Future<ServerSocket> fakeControl(
      dynamic Function(String method, Map<String, dynamic> params, String token)
          handle) async {
    final s = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    s.listen((sock) {
      unawaited(sock.done.catchError((_) {}));
      sock
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen((line) {
        Map<String, dynamic> j;
        try {
          j = jsonDecode(line) as Map<String, dynamic>;
        } catch (_) {
          return;
        }
        final r = handle('${j['method']}',
            Map<String, dynamic>.from(j['params'] ?? {}), '${j['wfmToken']}');
        if (r is _CtlError) {
          sock.write(jsonEncode({'id': j['id'], 'ok': false, 'error': r.msg}));
        } else {
          sock.write(jsonEncode({'id': j['id'], 'ok': true, 'result': r}));
        }
        sock.write('\n');
      }, onError: (_) {});
    });
    return s;
  }

  dynamic handler(String method, Map<String, dynamic> params, String token) {
    controlTokens.add(token);
    switch (method) {
      case 'engine.execute':
        if (params['command'] == 'file.exportMedia') {
          exportParams.add(Map<String, dynamic>.from(params['params'] as Map));
          File('${(params['params'] as Map)['path']}')
              .writeAsBytesSync([1, 2, 3]);
          return {'job': 7};
        }
        if (params['command'] == 'jobs.cancel') return {'ok': true};
        return jobsReply();
      case 'ui.set':
      case 'app.quit':
        return {};
      default:
        return _CtlError('unknown $method');
    }
  }

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('client_render_test');
    proc = _Proc();
    envs = [];
    controlTokens = [];
    statuses = [];
    uploads = [];
    exportParams = [];
    finishError = null;
    canceled = false;
    neverUp = false;
    chunked = 0;
    jobPolls = 0;
    jobsReply = () {
      jobPolls++;
      return [
        if (jobPolls < 2)
          {'id': 7, 'progress': 1.0, 'status': 'muxing'}
        else
          {'id': 7, 'progress': 1.0, 'status': 'done', 'finished': true}
      ];
    };
    clientRenderHooks = ClientRenderHooks()..xvfbRun = '';
    api = Api(FakeClient({
      ...apiRoutes({
        'GET /api/projects/$pid/manifest': [
          {
            'name': 'project.fcproj',
            'path': 'project.fcproj',
            'type': 'file',
            'rev': 'r1',
            'size': 5,
            'modified': 0
          }
        ],
        'POST /api/renders/r1/finish': {'ok': true},
        'POST /api/projects/$pid/mkdir': {'ok': true},
        'POST /api/projects/$pid/media-token': {'token': 'scoped'},
      }),
      'GET /api/projects/$pid/download': (req) =>
          http.Response.bytes(utf8.encode('{}'), 200),
      'PUT /api/projects/$pid/files': (req) {
        uploads.add(req.url.queryParameters['path']!);
        return {'ok': true};
      },
      'POST /api/projects/$pid/files/upload': (req) => {'id': 'u1'},
      'PUT /api/uploads/u1/chunk': (req) => {'ok': true},
      'POST /api/uploads/u1/complete': (req) {
        chunked++;
        return {'ok': true};
      },
      'POST /api/renders/r1/progress': (req) {
        statuses.add('${jsonDecode(req.body)['status']}');
        return {'canceled': canceled};
      },
      'POST /api/renders/r1/finish': (req) {
        finishError = jsonDecode(req.body)['error'];
        return {'ok': true};
      },
    }));
    Api.i = api;
    clientRenderHooks.spawn = (exe, args, {workingDirectory, env}) async {
      envs.add({'exe': exe, 'args': args, 'env': env});
      return proc;
    };
    clientRenderHooks.connect = (host, port) {
      if (neverUp) return Future.error(const SocketException('down'));
      return Socket.connect('127.0.0.1', server.port);
    };
    server = await fakeControl(handler);
  });

  tearDown(() async {
    await server.close();
    await dir.delete(recursive: true);
  });

  test('export, upload and finish', () async {
    final log = CraftLog('t');
    await runClientRender(api, pid, job, CraftRunner(api), dir, 'fc-bin',
        log0: log, onStatus: statuses.add);
    expect(envs.single['exe'], 'fc-bin');
    expect((envs.single['args'] as List).join(' '),
        contains('--control-input-only'));
    expect((envs.single['env'] as Map)['FILMCRAFT_REMOTE_PROJECT'], pid);
    expect((envs.single['env'] as Map)['FILMCRAFT_REMOTE_TOKEN'], 'scoped');
    final token = (envs.single['env'] as Map)['WFM_FILMCRAFT_CONTROL_TOKEN'];
    expect(token, isNotEmpty);
    expect(controlTokens, contains(token));
    expect(controlTokens, isNot(contains('null')));
    expect(jobPolls, greaterThan(1));
    expect(statuses, containsAll(['rendering', 'uploading']));
    expect(
        statuses,
        containsAll(
            ['uploading output · 0 B / 3 B', 'uploading output · 3 B / 3 B']));
    expect(uploads.single, 'Exports/scene.mp4');
    expect(exportParams.single.containsKey('clientLowImpact'), isFalse);
    expect(exportParams.single.containsKey('maxThreads'), isFalse);
    expect(finishError, '');
    expect(proc.killed, isTrue);
    // Nothing rendered stays behind to look like a push candidate.
    expect(Directory('${dir.path}/.wfm/render').existsSync(), isFalse);
    final co = Checkout(dir);
    await co.load();
    expect(await co.scan(), isEmpty);
  });

  test('low impact caps threads without leaking the switch to FilmCraft',
      () async {
    final lowJob = RenderJob.fromJson({
      'id': 'r1',
      'status': 'running',
      'outputName': 'scene',
      'mode': 'client',
      'spec': jsonEncode({
        'params': {'format': 'h264', 'clientLowImpact': true},
      }),
    });
    await runClientRender(api, pid, lowJob, CraftRunner(api), dir, 'fc-bin');
    expect(exportParams.single.containsKey('clientLowImpact'), isFalse);
    expect(exportParams.single['maxThreads'],
        clientLowImpactThreads(Platform.numberOfProcessors));
  });

  test('an explicit thread cap wins over low impact mode', () async {
    final lowJob = RenderJob.fromJson({
      'id': 'r1',
      'status': 'running',
      'outputName': 'scene',
      'mode': 'client',
      'spec': jsonEncode({
        'params': {
          'format': 'h264',
          'clientLowImpact': true,
          'maxThreads': 3,
        },
      }),
    });
    await runClientRender(api, pid, lowJob, CraftRunner(api), dir, 'fc-bin');
    expect(exportParams.single['maxThreads'], 3);
  });

  test('low impact thread counts halve the machine down to one core', () {
    expect(clientLowImpactThreads(1), 1);
    expect(clientLowImpactThreads(2), 1);
    expect(clientLowImpactThreads(3), 1);
    expect(clientLowImpactThreads(4), 2);
    expect(clientLowImpactThreads(9), 4);
  });

  test('server cancel aborts the export', () async {
    canceled = true;
    await expectLater(
        runClientRender(api, pid, job, CraftRunner(api), dir, 'fc-bin'),
        throwsStateError);
    expect(finishError, 'canceled');
    expect(proc.killed, isTrue);
  });

  test('control channel failure finishes the job with an error', () async {
    server = await fakeControl((m, p, t) => _CtlError('dead'));
    await expectLater(
        runClientRender(api, pid, job, CraftRunner(api), dir, 'fc-bin'),
        throwsStateError);
    expect(finishError, contains('dead'));
  });

  test('still starting replies are retried until FilmCraft is ready', () async {
    var starting = 3;
    server = await fakeControl((m, p, t) => starting-- > 0
        ? _CtlError('FilmCraft is still starting; send the request again')
        : handler(m, p, t));
    await runClientRender(api, pid, job, CraftRunner(api), dir, 'fc-bin');
    expect(uploads.single, 'Exports/scene.mp4');
    expect(finishError, '');
  });

  test('FilmCraft that never becomes ready fails the job', () async {
    server = await fakeControl((m, p, t) =>
        _CtlError('FilmCraft is still starting; send the request again'));
    clientRenderHooks.deadline = const Duration(milliseconds: 300);
    await expectLater(
        runClientRender(api, pid, job, CraftRunner(api), dir, 'fc-bin'),
        throwsStateError);
    expect(finishError, contains('still starting'));
  });

  test('FilmCraft exiting while starting fails the render', () async {
    server = await fakeControl((m, p, t) =>
        _CtlError('FilmCraft is still starting; send the request again'));
    Future.delayed(const Duration(milliseconds: 100), proc.kill);
    await expectLater(
        runClientRender(api, pid, job, CraftRunner(api), dir, 'fc-bin'),
        throwsStateError);
    expect(finishError, 'FilmCraft exited');
  });

  test('FilmCraft exiting before the control channel comes up', () async {
    neverUp = true;
    Future.delayed(const Duration(milliseconds: 50), proc.kill);
    await expectLater(
        runClientRender(api, pid, job, CraftRunner(api), dir, 'fc-bin'),
        throwsA(predicate((e) => '$e'.contains('exited during startup'))));
  });

  test('a failed upload finishes the job with the api error', () async {
    api = Api(FakeClient({
      ...apiRoutes({
        'GET /api/projects/$pid/manifest': [
          {
            'name': 'project.fcproj',
            'path': 'project.fcproj',
            'type': 'file',
            'rev': 'r1',
            'size': 5,
            'modified': 0
          }
        ],
        'POST /api/renders/r1/progress': {'canceled': false},
        'PUT /api/projects/$pid/files': 500,
        'POST /api/projects/$pid/media-token': {'token': 'scoped'},
      }),
      'POST /api/renders/r1/finish': (req) {
        finishError = jsonDecode(req.body)['error'];
        return {'ok': true};
      },
      'GET /api/projects/$pid/download': (req) =>
          http.Response.bytes(utf8.encode('{}'), 200),
    }));
    await expectLater(
        runClientRender(api, pid, job, CraftRunner(api), dir, 'fc-bin'),
        throwsStateError);
    expect(finishError, 'forced');
  });

  test('missing project doc fails before spawning', () async {
    api = Api(FakeClient({
      'GET /api/projects/$pid/manifest': (req) => [],
      'POST /api/renders/r1/finish': (req) => {'ok': true},
    }));
    await expectLater(
        runClientRender(api, pid, job, CraftRunner(api), dir, 'fc-bin',
            onStatus: statuses.add),
        throwsStateError);
    expect(envs, isEmpty);
  });

  test('control channel never coming up kills the process', () async {
    neverUp = true;
    clientRenderHooks.deadline = const Duration(milliseconds: 300);
    await expectLater(
        runClientRender(api, pid, job, CraftRunner(api), dir, 'fc-bin'),
        throwsStateError);
    expect(proc.killed, isTrue);
    expect(envs, isNotEmpty);
  });

  test('launchClientRender uses its test hook', () async {
    var called = false;
    launchClientRenderForTesting = (api, pid, job) async {
      called = true;
    };
    addTearDown(() => launchClientRenderForTesting = null);
    await launchClientRender(api, pid, job);
    expect(called, isTrue);
    expect(envs, isEmpty);
  });

  test('launchClientRender resolves the bundled binary and dirs', () async {
    craftDirForTesting = dir.path;
    appSupportForTesting = dir.path;
    addTearDown(() {
      craftDirForTesting = null;
      appSupportForTesting = null;
    });
    await launchClientRender(api, pid, job);
    expect((envs.single['exe'] as String), contains('wfm-filmcraft'));
    expect((envs.single['env'] as Map)['FILMCRAFT_DATA_DIR'], isNotEmpty);
  });
  test('mismatched job id falls back to the last running job', () async {
    api.chunkSize = 2;
    jobsReply = () {
      jobPolls++;
      return [
        if (jobPolls < 2)
          {'id': 9, 'progress': 1.0}
        else
          {'id': 9, 'progress': 1.0, 'finished': true}
      ];
    };
    await runClientRender(api, pid, job, CraftRunner(api), dir, 'fc-bin');
    expect(uploads, isEmpty);
    expect(chunked, 1);
    expect(
        statuses,
        containsAll(
            ['uploading output · 0 B / 3 B', 'uploading output · 3 B / 3 B']));
    expect(finishError, '');
  });

  test('xvfb-run wraps the render spawn when set', () async {
    clientRenderHooks.xvfbRun = '/x/xvfb-run';
    await runClientRender(api, pid, job, CraftRunner(api), dir, 'fc-bin');
    expect(envs.single['exe'], '/x/xvfb-run');
    expect((envs.single['args'] as List).join(' '), startsWith('-a fc-bin'));
  });

  test('xvfb auto-detect wraps the spawn or leaves it direct', () async {
    clientRenderHooks.xvfbRun = null;
    await runClientRender(api, pid, job, CraftRunner(api), dir, 'fc-bin');
    final exe = '${envs.single['exe']}';
    expect(exe == 'fc-bin' || exe.endsWith('xvfb-run'), isTrue);
  });

  test('default spawn wraps a real process', () async {
    final p = await ClientRenderHooks().spawn('/bin/cat', const []);
    expect(p.pid, greaterThan(0));
    expect(p.alive, isTrue);
    expect(processAlive(0), isFalse);
    expect(processAlive(1 << 30), isFalse);
    unawaited(p.stdout.drain());
    unawaited(p.stderr.drain());
    p.kill();
    expect(await p.exit, isNotNull);
    expect(p.alive, isFalse);
  });

  test('ControlClient close errors pending calls', () async {
    final dead = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final sock = await Socket.connect('127.0.0.1', dead.port);
    final ctl = ControlClient(sock, 't');
    var err = '';
    ctl
        .call('never.answered')
        .then((_) => err = 'ok', onError: (Object e) => err = '$e');
    await Future.delayed(const Duration(milliseconds: 50));
    ctl.close();
    await Future.delayed(Duration.zero);
    expect(err, contains('control channel closed'));
    await dead.close();
  });
}
