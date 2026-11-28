import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;

import '../api.dart';
import 'sync.dart';

class CraftOpenException implements Exception {
  CraftOpenException(this.kind);
  final String kind; // alreadyOpen | declined | locked | missing
}

String newRunId() => List.generate(16,
        (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'))
    .join();

/// The part of a spawned craft process the runner needs; real builds hand
/// back a [Process], tests a fake.
abstract class CraftProcess {
  Future<int> get exit;
  void kill();
}

class _SpawnedProcess implements CraftProcess {
  _SpawnedProcess(this.p);
  final Process p;
  @override
  Future<int> get exit => p.exitCode;
  @override
  void kill() => p.kill();
}

typedef CraftSpawn = Future<CraftProcess> Function(
    String exe, List<String> args,
    {String? workingDirectory, Map<String, String>? env});

Future<CraftProcess> _start(String exe, List<String> args,
        {String? workingDirectory, Map<String, String>? env}) async =>
    _SpawnedProcess(await Process.start(exe, args,
        workingDirectory: workingDirectory,
        environment: env,
        mode: ProcessStartMode.normal));

/// One open native craft window: a spawned upstream binary pointed at a
/// local checkout, a heartbeat on its write lock, and a periodic diff-push
/// back to the server. The process never talks to the server itself.
class CraftRun {
  CraftRun(this.craft, this.projectId, this.runId, this.proc, this.engine,
      this.checkout);

  final String craft, projectId, runId;
  final CraftProcess proc;
  final SyncEngine engine;
  final Checkout checkout;
  final done = Completer<void>();
  Timer? heartbeat, scanner;
  StreamSubscription<FileSystemEvent>? pushWatcher;
  bool lockLost = false, released = false;
  Object? lastError;

  /// Last reported sync state, mirrored to `<checkout>/.wfm/sync.json` so a
  /// craft editor window can show what the shell is uploading.
  Map<String, Object?> syncInfo = {'state': 'idle'};

  File get _syncFile => File(p.join(checkout.dir.path, '.wfm', 'sync.json'));

  Future<void> _flushSync() => _writeSyncJson(_syncFile, syncInfo);

  /// A push that reports itself to the status file while it runs.
  Future<SyncResult> pushTracked() async {
    if (engine.closed) return SyncResult();
    syncInfo['state'] = 'syncing';
    syncInfo['phase'] = 'push';
    unawaited(_flushSync());
    try {
      final r = await engine.push();
      syncInfo['state'] = 'idle';
      syncInfo.remove('error');
      return r;
    } catch (e) {
      syncInfo['state'] = 'error';
      syncInfo['error'] = '$e';
      rethrow;
    } finally {
      unawaited(_flushSync());
    }
  }

  String get lockKind => CraftRunner.lockKindOf(craft);

  String get clientId => '$craft:$runId';
}

typedef LockLost = void Function(CraftRun run);
typedef SyncStatus = void Function(String phase, int done, int total);

/// Writes the editor-facing sync record atomically (tmp + rename): readers in
/// the craft window can never see a torn file from two in-flight writes.
Future<void> _writeSyncJson(File f, Map<String, Object?> info) async {
  try {
    // A torn-down checkout must not be resurrected by a late status write.
    if (!f.parent.parent.existsSync()) return;
    f.parent.createSync(recursive: true);
    final tmp = File('${f.path}.tmp');
    tmp.writeAsStringSync(jsonEncode({
      ...info,
      'updated': DateTime.now().millisecondsSinceEpoch,
    }));
    tmp.renameSync(f.path);
  } catch (_) {}
}

/// The extensions the web host treats as importable media; the remote index
/// lists the same set so the bundled FilmCraft restores the same clips.
final _mediaName = RegExp(
    r'\.(mp4|mov|mkv|webm|avi|mts|m2ts|mxf|mp3|wav|aac|flac|ogg|oga|m4a|opus|png|jpe?g|webp|gif|tiff?|bmp|srt|vtt|dng|exr|hdr)$',
    caseSensitive: false);

/// Owns all live native craft sessions. One run per (craft, project); a
/// second open of the same pair is refused, everything else runs side by
/// side.
class CraftRunner {
  CraftRunner(this.api,
      {CraftSpawn? spawn,
      this.pushInterval = const Duration(seconds: 5),
      this.beatInterval = const Duration(seconds: 20)})
      : _spawn = spawn ?? _start;

  final Api api;
  final CraftSpawn _spawn;
  final Duration pushInterval, beatInterval;
  final runs = <String, CraftRun>{};

  static String lockKindOf(String craft) =>
      const {
        'scriptcraft': 'script',
        'deckcraft': 'deck',
      }[craft] ??
      'edit';

  /// Acquiring the lock, pulling the doc eagerly, spawning the binary and
  /// arming sync. [takeOver] decides whether a held lock is forced; it gets
  /// the conflict detail from the server.
  Future<CraftRun> open(
    String craft,
    String projectId,
    Directory checkoutDir,
    String exe, {
    required Future<bool> Function(String detail) takeOver,
    required LockLost lockLost,
    SyncStatus? status,
    String? dataDir,
    bool pullMedia = true,
  }) async {
    final key = '$craft:$projectId';
    if (runs.containsKey(key)) throw CraftOpenException('alreadyOpen');
    if (!File(exe).existsSync()) throw CraftOpenException('missing');
    final runId = newRunId();
    final clientId = '$craft:$runId';
    final kind = lockKindOf(craft);
    var (ok, detail) = await api.lockAcquire(projectId, kind, clientId);
    if (!ok) {
      if (!await takeOver(detail)) throw CraftOpenException('declined');
      (ok, detail) =
          await api.lockAcquire(projectId, kind, clientId, force: true);
      if (!ok) throw CraftOpenException('locked');
    }
    final checkout = Checkout(checkoutDir);
    await checkoutDir.create(recursive: true);
    final syncFile = File(p.join(checkoutDir.path, '.wfm', 'sync.json'));
    final syncInfo = <String, Object?>{'state': 'idle'};
    Future<void> flushSync() => _writeSyncJson(syncFile, syncInfo);
    final engine = SyncEngine(api, projectId, clientId, checkout);
    engine.onProgress = (rel, done, total) {
      status?.call(engine.phase, done, total);
      syncInfo.addAll({
        'state': 'syncing',
        'phase': engine.phase,
        'file': rel,
        'done': done,
        'total': total,
      });
      unawaited(flushSync());
    };
    engine.onFileProgress = (rel, sent, total) {
      syncInfo.addAll({
        'state': 'syncing',
        'phase': engine.phase,
        'file': rel,
        'sent': sent,
        'bytes': total,
      });
      unawaited(flushSync());
    };
    CraftProcess proc;
    late CraftRun run;
    try {
      await engine.pull(docOnly: !pullMedia);
      if (!pullMedia) await _writeRemoteIndex(projectId, checkout);
      syncInfo['state'] = 'idle';
      await flushSync();
      final doc = '${checkoutDir.path}/project.fcproj';
      proc = await _spawn(exe, [doc],
          workingDirectory: checkoutDir.path,
          env: {
            if (dataDir != null) 'FILMCRAFT_DATA_DIR': dataDir,
            'WFM_SYNC_STATUS': syncFile.path,
            if (!pullMedia) ...{
              'FILMCRAFT_REMOTE_URL': api.baseUrl,
              'FILMCRAFT_REMOTE_TOKEN': api.sessionToken,
              'FILMCRAFT_REMOTE_PROJECT': projectId,
              'FILMCRAFT_REMOTE_ROOT': checkoutDir.path,
            },
          });
    } catch (_) {
      try {
        await api.lockRelease(projectId, kind, clientId);
      } catch (_) {}
      rethrow;
    }
    run = CraftRun(craft, projectId, runId, proc, engine, checkout)
      ..syncInfo = syncInfo;
    run.heartbeat = Timer.periodic(beatInterval, (_) async {
      try {
        if (!await api.lockHeartbeat(projectId, kind, clientId)) {
          run.lockLost = true;
          lockLost(run);
        }
      } catch (_) {}
    });
    run.scanner = Timer.periodic(pushInterval, (_) {
      if (engine.busy) return;
      unawaited(run.pushTracked().onError((e, _) {
        run.lastError = e;
        return SyncResult();
      }));
    });
    // The editor drops `.wfm/push-requested` after a save or an import: the
    // push starts on that marker instead of waiting for the next scan.
    final mark = p.join(checkoutDir.path, '.wfm', 'push-requested');
    await Directory(p.dirname(mark)).create(recursive: true);
    run.pushWatcher = Directory(p.dirname(mark)).watch().listen((e) {
      if (e.path != mark || engine.closed) return;
      unawaited(File(mark).delete().catchError((_) => File(mark)));
      unawaited(run.pushTracked().onError((e, _) {
        run.lastError = e;
        return SyncResult();
      }));
    });
    runs[key] = run;
    unawaited(proc.exit.then((_) async {
      run.heartbeat?.cancel();
      run.scanner?.cancel();
      run.pushWatcher?.cancel();
      // The last push links into the ops chain before `closed` stops new work,
      // so awaiting it drains every sync the run still owes the server.
      final last = run.pushTracked();
      engine.closed = true;
      try {
        await last;
      } catch (e) {
        run.lastError = e;
      }
      try {
        await api.lockRelease(projectId, kind, clientId);
        run.released = true;
      } catch (_) {}
      runs.remove(key);
      run.done.complete();
    }));
    return run;
  }

  /// The index the bundled FilmCraft reads for a lazy open
  /// (`<checkout>/.wfm/remote.json`): every folder and media path on the
  /// server, so the editor can rebuild the bins and reference media that was
  /// never downloaded. Mirrors the folder/media-ref messages the web host
  /// sends — same folder set, same media filter. Media staged in the checkout
  /// that the shell has not pushed yet is listed too: an index holding only
  /// the server's files would mark it missing on the next open.
  Future<void> _writeRemoteIndex(String projectId, Checkout checkout) async {
    final folders = <String>{};
    final media = <String>{};
    for (final e in await api.manifest(projectId)) {
      if (e.path == 'Exports' || e.path.startsWith('Exports/')) continue;
      if (e.isDir) {
        folders.add(e.path);
      } else if (!e.name.endsWith('.fcproj') && _mediaName.hasMatch(e.name)) {
        media.add(e.path);
      }
    }
    final root = checkout.dir.path;
    for (final e in checkout.dir.listSync(recursive: true)) {
      final rel = p.relative(e.path, from: root).replaceAll('\\', '/');
      if (rel == '.wfm' ||
          rel.startsWith('.wfm/') ||
          rel == 'Exports' ||
          rel.startsWith('Exports/')) {
        continue;
      }
      if (e is Directory) {
        folders.add(rel);
      } else if (e is File &&
          !rel.endsWith('.fcproj') &&
          _mediaName.hasMatch(p.basename(rel))) {
        media.add(rel);
      }
    }
    // A media file's parent folders exist implicitly; list them so every bin
    // the media belongs to is rebuilt even when the manifest skips directories.
    for (final m in media) {
      var d = p.dirname(m);
      while (d != '.' && d.isNotEmpty) {
        folders.add(d);
        d = p.dirname(d);
      }
    }
    final f = File(p.join(checkout.dir.path, '.wfm', 'remote.json'));
    if (!checkout.dir.existsSync()) return;
    await f.parent.create(recursive: true);
    await f.writeAsString(jsonEncode({
      'folders': folders.toList()..sort(),
      'media': media.toList()..sort(),
    }));
  }

  /// Best-effort shutdown for app exit: kill children, push, release.
  Future<void> shutdown() async {
    for (final run in runs.values.toList()) {
      run.heartbeat?.cancel();
      run.scanner?.cancel();
      run.pushWatcher?.cancel();
      final last = run.pushTracked();
      run.engine.closed = true;
      run.proc.kill();
      try {
        await last;
      } catch (_) {}
      try {
        await api.lockRelease(run.projectId, run.lockKind, run.clientId);
      } catch (_) {}
      runs.remove('${run.craft}:${run.projectId}');
      // The exit handler finishes the run once its final push lands; waiting
      // for it keeps no writer alive past shutdown.
      await run.done.future;
    }
  }
}
