import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../api.dart';
import '../util.dart';
import 'log.dart';
import 'runner.dart';
import 'sync.dart';

typedef ClientRenderSpawn = Future<CraftProcess> Function(
    String exe, List<String> args,
    {String? workingDirectory, Map<String, String>? env});

typedef ClientRenderConnect = Future<Socket> Function(String host, int port);

class ClientRenderHooks {
  ClientRenderSpawn spawn = _spawnProcess;
  ClientRenderConnect connect = Socket.connect;
  Duration deadline = const Duration(seconds: 60);

  /// '' disables the xvfb wrap; null auto-detects `xvfb-run` on Linux.
  String? xvfbRun;
}

ClientRenderHooks clientRenderHooks = ClientRenderHooks();

int clientLowImpactThreads(int cores) => cores <= 2 ? 1 : cores ~/ 2;

Future<CraftProcess> _spawnProcess(String exe, List<String> args,
        {String? workingDirectory, Map<String, String>? env}) async =>
    _Proc(await Process.start(exe, args,
        workingDirectory: workingDirectory, environment: env));

class _Proc implements CraftProcess {
  _Proc(this.p);
  final Process p;
  @override
  int get pid => p.pid;
  @override
  Future<int> get exit => p.exitCode;
  @override
  Stream<List<int>> get stdout => p.stdout;
  @override
  Stream<List<int>> get stderr => p.stderr;
  @override
  void kill() => p.kill();
  @override
  bool get alive => processAlive(p.pid);
}

const _fmtExt = {
  'h264': '.mp4',
  'hevc': '.mp4',
  'prores': '.mov',
  'dnxhr': '.mov',
  'apv': '.mp4',
  'mjpeg': '.avi',
  'mxf-op1a': '.mxf',
  'mxf-opatom': '.mxf',
  'png': '.png',
  'tiff': '.tiff',
  'bmp': '.bmp',
  'jpg': '.jpg',
  'tga': '.tga',
  'dpx': '.dpx',
  'exr': '.exr',
  'gif': '.gif',
  'wav': '.wav',
  'aiff': '.aiff',
  'aac': '.m4a',
  'mp3': '.mp3',
  'flac': '.flac',
};

/// A JSON-lines client for the `--control` channel of a running FilmCraft:
/// one request per line, one reply per line, replies matched by id.
class ControlClient {
  ControlClient(this.socket, this.token)
      : lines = socket
            .cast<List<int>>()
            .transform(utf8.decoder)
            .transform(const LineSplitter());
  final Socket socket;
  final String token;
  final Stream<String> lines;
  final _pending = <int, Completer<Map<String, dynamic>>>{};
  int _next = 0;
  var _pumping = false;

  void _pump() {
    if (_pumping) return;
    _pumping = true;
    lines.listen((line) {
      Map<String, dynamic> j;
      try {
        j = jsonDecode(line);
      } catch (_) {
        return;
      }
      final c = _pending.remove((j['id'] as num?)?.toInt());
      c?.complete(j);
    });
  }

  Future<dynamic> call(String method, [Map<String, dynamic>? params]) async {
    _pump();
    final id = ++_next;
    final c = Completer<Map<String, dynamic>>();
    _pending[id] = c;
    final response = c.future.timeout(const Duration(seconds: 60));
    socket.add(utf8.encode(jsonEncode({
      'id': id,
      'wfmToken': token,
      'method': method,
      'params': params ?? {},
    })));
    socket.add(utf8.encode('\n'));
    await socket.flush();
    final r = await response;
    if (r['ok'] != true) throw StateError('${r['error'] ?? method}');
    return r['result'];
  }

  void close() {
    for (final c in _pending.values) {
      if (!c.isCompleted) {
        c.complete({'ok': false, 'error': 'control channel closed'});
      }
    }
    socket.destroy();
  }
}

Future<String> _which(String exe) async {
  final r = await Process.run('which', [exe]);
  return r.exitCode == 0 ? '${r.stdout}'.trim() : '';
}

/// Runs a `client`-mode render job: pull the doc, spawn the bundled
/// FilmCraft with remote media and a locked-down control channel, drive
/// file.exportMedia over it, report progress to the server, upload the
/// output to Exports/ and finish the job.
Future<void> runClientRender(
  Api api,
  String projectId,
  RenderJob job,
  CraftRunner runner,
  Directory checkoutDir,
  String exe, {
  String? dataDir,
  CraftLog? log0,
  void Function(String status)? onStatus,
}) async {
  final log = log0 ?? CraftLog('render:$projectId');
  final checkout = Checkout(checkoutDir);
  await checkoutDir.create(recursive: true);
  final engine = SyncEngine(api, projectId, 'render:${job.id}', checkout);
  await engine.pull(docOnly: true);
  final idx = await runner.writeRemoteIndex(projectId, checkout);
  log.add('remote index: ${idx.folders} folders, ${idx.media} media');
  final doc = File(p.join(checkoutDir.path, 'project.fcproj'));
  if (!doc.existsSync()) {
    throw StateError('no project doc');
  }
  final spec = jsonDecode(job.spec.isEmpty ? '{}' : job.spec);
  final params = Map<String, dynamic>.from(spec['params'] ?? {});
  final lowImpact = params.remove('clientLowImpact') == true;
  if (lowImpact) {
    params.putIfAbsent('maxThreads',
        () => clientLowImpactThreads(Platform.numberOfProcessors));
  }
  final fmt =
      '${params['format'] ?? (params['settings'] is Map ? params['settings']['format'] : '') ?? ''}';
  // Under `.wfm/` the output stays invisible to Checkout.scan and the remote
  // index: a leftover render must never look like a file to push back.
  final outDir = p.join(checkoutDir.path, '.wfm', 'render');
  // A killed render can leave its output behind; a later job's produced-file
  // scan must not pick the strays up and upload them a second time.
  try {
    await Directory(outDir).delete(recursive: true);
  } catch (_) {}
  await Directory(outDir).create(recursive: true);
  final outBase = p.join(outDir, '${job.outputName}${_fmtExt[fmt] ?? '.mp4'}');

  final ls = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = ls.port;
  await ls.close();
  final token = newControlToken();
  // A client render never needs a screen: under `xvfb-run` the window opens
  // on a private virtual display instead of the user's.
  final xvfb = clientRenderHooks.xvfbRun ??
      (Platform.isLinux ? await _which('xvfb-run') : '');
  final cmd = xvfb.isEmpty ? exe : xvfb;
  final args = [
    if (xvfb.isNotEmpty) ...['-a', exe],
    doc.path,
    '--control',
    '$port',
    '--control-input-only',
  ];
  final remoteToken = await api.mediaToken(projectId);
  final proc = await clientRenderHooks
      .spawn(cmd, args, workingDirectory: checkoutDir.path, env: {
    'WFM_FILMCRAFT_CONTROL_TOKEN': token,
    if (dataDir != null) 'FILMCRAFT_DATA_DIR': dataDir,
    'FILMCRAFT_REMOTE_URL': api.baseUrl,
    'FILMCRAFT_REMOTE_TOKEN': remoteToken,
    'FILMCRAFT_REMOTE_PROJECT': projectId,
    'FILMCRAFT_REMOTE_ROOT': checkoutDir.path,
  });
  log.add('spawned ${args.join(' ')} pid=${proc.pid}');

  Socket? sock;
  final deadline = DateTime.now().add(clientRenderHooks.deadline);
  while (sock == null) {
    try {
      sock = await clientRenderHooks
          .connect(InternetAddress.loopbackIPv4.address, port)
          .timeout(const Duration(seconds: 3));
    } catch (_) {
      final died = await Future.any<Object?>([
        proc.exit.then<Object?>((c) => 'exit $c'),
        Future<Object?>.delayed(const Duration(milliseconds: 250)),
      ]);
      if (died is String) {
        throw StateError('FilmCraft exited during startup ($died)');
      }
      if (DateTime.now().isAfter(deadline)) {
        proc.kill();
        throw StateError('control channel never came up');
      }
    }
  }
  final ctl = ControlClient(sock, token);
  // Until the app can drain its control queue it answers every request with
  // "still starting"; retry those replies up to a fresh deadline, bailing
  // early if the process dies first.
  final readyDeadline = DateTime.now().add(clientRenderHooks.deadline);
  Future<dynamic> call(String method, [Map<String, dynamic>? params]) async {
    for (;;) {
      final req = ctl.call(method, params);
      unawaited(req.catchError((_) => null));
      try {
        return await Future.any<dynamic>([
          req,
          proc.exit.then<dynamic>((c) => throw StateError('FilmCraft exited')),
        ]);
      } on StateError catch (e) {
        if (!'$e'.contains('still starting') ||
            DateTime.now().isAfter(readyDeadline)) {
          rethrow;
        }
        await Future.delayed(const Duration(milliseconds: 250));
      }
    }
  }

  var error = '';
  var finishSent = false;
  try {
    await call('ui.set', {'mode': 'export'});
    params['path'] = outBase;
    params['wait'] = false;
    if ((spec['sequence'] ?? 0) != 0) params['sequence'] = spec['sequence'];
    onStatus?.call('rendering');
    final started = await call(
        'engine.execute', {'command': 'file.exportMedia', 'params': params});
    var exportJob =
        (started is Map ? (started['job'] as num?)?.toInt() : null) ?? 0;
    var canceled = false;
    for (;;) {
      await Future.delayed(const Duration(seconds: 1));
      final list = await call('engine.execute', {'command': 'jobs.list'});
      final jobs = list is List ? list : (list is Map ? list['jobs'] : null);
      final running = <Map<String, dynamic>>[
        for (final j in (jobs is List ? jobs : const []))
          if (j is Map && j['finished'] != true) j.cast<String, dynamic>(),
      ];
      Map<String, dynamic>? j;
      for (final c in running) {
        if (((c['id'] as num?)?.toInt() ?? 0) == exportJob) {
          j = c;
          break;
        }
      }
      j ??= running.isEmpty ? null : running.last;
      if (j == null) break;
      exportJob = (j['id'] as num?)?.toInt() ?? exportJob;
      final progress = ((j['progress'] ?? 0) as num).toDouble();
      final status = '${j['status'] ?? ''}';
      if (await api.renderProgress(job.id, progress, status)) {
        canceled = true;
        try {
          await call('engine.execute', {
            'command': 'jobs.cancel',
            'params': {'job': exportJob}
          });
        } catch (_) {}
        error = 'canceled';
        break;
      }
    }
    if (error.isEmpty) {
      onStatus?.call('uploading');
      final produced = <File>[
        for (final e in Directory(outDir).listSync())
          if (e is File) e
      ];
      if (produced.isEmpty) {
        error = 'export produced no output';
      } else {
        var upTotal = 0;
        for (final f in produced) {
          upTotal += await f.length();
        }
        var upSent = 0;
        var lastUp = DateTime.fromMillisecondsSinceEpoch(0);
        final upStart = DateTime.now();
        var upPosts = Future<void>.value();
        void upReport(int n) {
          final now = DateTime.now();
          var status =
              'uploading output · ${fmtBytes(n)} / ${fmtBytes(upTotal)}';
          if (n > 0 && n < upTotal) {
            final left = Duration(
                milliseconds: now.difference(upStart).inMilliseconds *
                    (upTotal - n) ~/
                    n);
            status += ' · ~${fmtDur(left.inSeconds)} left';
          }
          if (n < upTotal &&
              now.difference(lastUp) < const Duration(seconds: 1)) {
            return;
          }
          lastUp = now;
          upPosts = upPosts.then((_) => api
              .renderProgress(job.id, upTotal == 0 ? 1 : n / upTotal, status)
              .catchError((_) => false));
        }

        upReport(0);
        await api.mkdir(projectId, 'Exports').catchError((_) {});
        for (final f in produced) {
          final len = await f.length();
          if (len <= Api.i.chunkSize) {
            await api.uploadStream(
                projectId, 'Exports/${p.basename(f.path)}', f.openRead(), len,
                onBytes: (n) => upReport(upSent + n));
            upReport(upSent += len);
          } else {
            await api.uploadChunkedStream(
                projectId,
                'Exports/${p.basename(f.path)}',
                len,
                (a, b) => f.openRead(a, b),
                (s, t) => upReport(upSent + s),
                'render:${job.id}',
                '');
            upSent += len;
          }
        }
        await upPosts;
        try {
          await api.renderFinish(job.id, '');
          finishSent = true;
        } catch (_) {}
      }
    } else if (canceled) {
      error = 'canceled';
    }
  } catch (e) {
    error = e is StateError ? e.message : '$e';
  } finally {
    try {
      await call('app.quit');
    } catch (_) {}
    ctl.close();
    proc.kill();
    try {
      await Directory(outDir).delete(recursive: true);
    } catch (_) {}
  }
  if (!finishSent) await api.renderFinish(job.id, error);
  if (error.isNotEmpty) throw StateError(error);
}
