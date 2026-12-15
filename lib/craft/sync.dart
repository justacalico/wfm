import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../api.dart';
import '../hash.dart';

class SyncEntry {
  SyncEntry({required this.rev, required this.size, required this.mtime});
  String rev;
  int size, mtime;

  SyncEntry.fromJson(Map<String, dynamic> j)
      : rev = j['rev'] ?? '',
        size = j['size'] ?? 0,
        mtime = j['mtime'] ?? 0;

  Map<String, dynamic> toJson() => {'rev': rev, 'size': size, 'mtime': mtime};
}

class SyncResult {
  int pulled = 0, pushed = 0;
  final conflicts = <String>[];
}

final _streamedExt = RegExp(
  r'\.(mp4|mov|mkv|webm|avi|mts|m2ts|mxf|mp3|wav|aac|flac|ogg|oga|m4a|opus)$',
  caseSensitive: false,
);

bool _editorStreams(String rel) => _streamedExt.hasMatch(rel);

/// A local mirror of one server project plus `.wfm/manifest.json` recording
/// what the server tree looked like at the last sync, so diffs need no
/// hashing.
class Checkout {
  Checkout(this.dir);
  final Directory dir;

  final manifest = <String, SyncEntry>{};

  /// Files a craft editor needs before it may launch; the rest of the tree
  /// (mostly media) streams in behind it.
  static bool docPath(String rel) =>
      rel == 'project.fcproj' ||
      rel == 'project.wfm.json' ||
      rel.startsWith('Script/') ||
      rel.startsWith('Boards/');

  File file(String rel) => File(p.joinAll([dir.path, ...rel.split('/')]));

  File get _manifestFile => File(p.join(dir.path, '.wfm', 'manifest.json'));

  Future<void> load() async {
    manifest.clear();
    final f = _manifestFile;
    if (!f.existsSync()) return;
    for (final e
        in (jsonDecode(await f.readAsString())['entries'] as Map).entries) {
      manifest[e.key] = SyncEntry.fromJson(e.value);
    }
  }

  Future<void> save() async {
    final f = _manifestFile;
    // A torn-down checkout must not be resurrected by a late manifest write.
    if (!dir.existsSync()) return;
    await f.parent.create(recursive: true);
    await f.writeAsString(
      jsonEncode({
        'entries': {for (final e in manifest.entries) e.key: e.value.toJson()},
      }),
    );
  }

  Future<FileStat?> stat(String rel) async {
    final st = await file(rel).stat();
    return st.type == FileSystemEntityType.file ? st : null;
  }

  bool dirty(String rel, FileStat st) {
    final known = manifest[rel];
    return known == null ||
        known.size != st.size ||
        known.mtime != st.modified.millisecondsSinceEpoch;
  }

  /// Local files differing from the synced baseline; the baseline itself is
  /// never reported.
  Future<List<String>> scan() async {
    final out = <String>[];
    final seen = <String>{};
    await for (final f in dir.list(recursive: true, followLinks: false)) {
      if (f is! File) continue;
      final rel = p
          .relative(f.path, from: dir.path)
          .replaceAll(Platform.pathSeparator, '/');
      if (rel == '.wfm' || rel.startsWith('.wfm/')) continue;
      if (rel == 'Auto-Save' || rel.startsWith('Auto-Save/')) continue;
      // Older renders staged their output under `out/`; it is scratch, not
      // project content, and the server would refuse the push anyway.
      if (rel == 'out' || rel.startsWith('out/')) continue;
      seen.add(rel);
      final st = await f.stat();
      if (dirty(rel, st)) out.add(rel);
    }
    for (final rel in manifest.keys) {
      if (!seen.contains(rel)) out.add(rel);
    }
    return out;
  }

  String conflictPath(String rel, int ts) {
    final dir = p.posix.dirname(rel), base = p.posix.basename(rel);
    final dot = base.lastIndexOf('.');
    final stem = dot > 0 ? base.substring(0, dot) : base;
    final ext = dot > 0 ? base.substring(dot) : '';
    final name = '$stem (conflict $ts)$ext';
    return dir == '.' ? name : '$dir/$name';
  }
}

/// Pulls/pushes between the server project tree and a [Checkout]. The caller
/// holds the write lock, so a rev change on the server means someone raced
/// us: both versions are kept as `(conflict ts)` files, never silently
/// overwritten.
class SyncEngine {
  SyncEngine(this.api, this.projectId, this.clientId, this.checkout);

  final Api api;
  final String projectId, clientId;
  final Checkout checkout;
  Future<void> _ops = Future.value();
  bool _busy = false;

  /// Idle time between staged files: the pipe stays mostly free for playback.
  Duration prefetchGap = const Duration(milliseconds: 250);

  /// Extra pause per staged byte, as a bytes-per-second budget.
  int prefetchRate = 8 * 1024 * 1024;

  bool _prefetching = false;

  void Function(String rel, int done, int total)? onProgress;
  void Function(String rel, int sent, int total)? onFileProgress;

  /// Which direction the current operation reports progress for.
  String phase = 'pull';

  int _ts() => DateTime.now().millisecondsSinceEpoch;

  /// Set when the owning run is closing: queued strays from timers and watch
  /// events stop linking into the ops chain, so awaiting the last operation
  /// drains every writer the run will ever have.
  bool closed = false;

  Future<SyncResult> _enqueue(Future<SyncResult> Function() op) {
    if (closed) {
      return _ops.then((_) => SyncResult(), onError: (_) => SyncResult());
    }
    final res = _ops.then((_) {
      _busy = true;
      return op();
    }).whenComplete(() => _busy = false);
    _ops = res.then((_) {}, onError: (_) {});
    return res;
  }

  bool get busy => _busy;

  Future<SyncResult> pull({bool docOnly = false}) =>
      _enqueue(() => _pull(docOnly: docOnly));

  Future<SyncResult> preload() => _enqueue(_preload);

  Future<SyncResult> _preload() async {
    phase = 'pull';
    final res = SyncResult();
    await checkout.load();
    final remote = {
      for (final e in await api.manifest(projectId))
        if (!e.isDir) e.path: e,
    };
    for (final rel in checkout.manifest.keys.toList()) {
      if (remote.containsKey(rel)) continue;
      final st = await checkout.stat(rel);
      if (st == null || !checkout.dirty(rel, st)) {
        if (st != null) await checkout.file(rel).delete();
        checkout.manifest.remove(rel);
      }
    }

    var done = 0;
    final total = remote.length;
    for (final e in remote.values) {
      done++;
      final known = checkout.manifest[e.path];
      final st = await checkout.stat(e.path);
      final clean = known != null &&
          st != null &&
          known.rev == e.rev &&
          !checkout.dirty(e.path, st);
      final replaceable =
          known != null && (st == null || !checkout.dirty(e.path, st));
      final fetch = !clean && (replaceable || (known == null && st == null));
      if (fetch) {
        if (await _preloadOne(e)) res.pulled++;
      }
      onProgress?.call(e.path, done, total);
    }
    await checkout.save();
    return res;
  }

  Future<bool> _preloadOne(FileEntry e) async {
    const tmp = '.wfm/preload.part';
    try {
      await _fetch(e, tmp);
      checkout.manifest.remove(tmp);
      final known = checkout.manifest[e.path];
      final st = await checkout.stat(e.path);
      if (st != null && (known == null || checkout.dirty(e.path, st))) {
        await checkout.file(tmp).delete();
        return false;
      }
      if (st != null) await checkout.file(e.path).delete();
      final dest = checkout.file(e.path);
      await dest.parent.create(recursive: true);
      final landed =
          await checkout.file(tmp).rename(dest.path).then((f) => f.stat());
      checkout.manifest[e.path] = SyncEntry(
        rev: e.rev,
        size: landed.size,
        mtime: landed.modified.millisecondsSinceEpoch,
      );
      await checkout.save();
      return true;
    } catch (_) {
      final f = checkout.file(tmp);
      if (f.existsSync()) await f.delete();
      rethrow;
    }
  }

  Future<SyncResult> _pull({bool docOnly = false}) async {
    phase = 'pull';
    final res = SyncResult();
    await checkout.load();
    final remote = {
      for (final e in await api.manifest(projectId))
        if (!e.isDir) e.path: e,
    };

    for (final rel in checkout.manifest.keys.toList()) {
      if (remote.containsKey(rel)) continue;
      final st = await checkout.stat(rel);
      if (st == null || !checkout.dirty(rel, st)) {
        if (st != null) await checkout.file(rel).delete();
        checkout.manifest.remove(rel);
      } else {
        await checkout
            .file(rel)
            .rename(checkout.file(checkout.conflictPath(rel, _ts())).path);
        checkout.manifest.remove(rel);
        res.conflicts.add(rel);
      }
    }

    var i = 0;
    final total =
        remote.values.where((e) => !docOnly || Checkout.docPath(e.path)).length;
    for (final e in remote.values) {
      if (docOnly && !Checkout.docPath(e.path)) continue;
      i++;
      final known = checkout.manifest[e.path];
      if (known?.rev == e.rev) continue;
      final st = await checkout.stat(e.path);
      if (st != null && checkout.dirty(e.path, st)) {
        await checkout
            .file(e.path)
            .rename(checkout.file(checkout.conflictPath(e.path, _ts())).path);
        res.conflicts.add(e.path);
      }
      await _fetch(e);
      res.pulled++;
      onProgress?.call(e.path, i, total);
    }
    await checkout.save();
    return res;
  }

  /// Stage remote media into the checkout in the background after a lazy
  /// open: one file at a time through the ops queue, so pushes interleave,
  /// and only while the file is absent locally; a file the user staged or
  /// the tracker already knows is never touched. Each fetch goes through a
  /// `.wfm/` temp name and lands by rename, so the editor's local resolution
  /// can never see a partial file. Returns the count staged.
  Future<int> prefetchMedia() async {
    if (_prefetching) return 0;
    _prefetching = true;
    var pulled = 0;
    try {
      // Exports/ holds finished renders: the remote index never lists them,
      // so the editor can never reference one and staging it just drags a
      // big output back into the checkout.
      final remote = [
        for (final e in await api.manifest(projectId))
          if (!e.isDir &&
              !Checkout.docPath(e.path) &&
              !e.path.startsWith('Exports/'))
            e,
      ];
      for (final e in remote) {
        if (closed || !checkout.dir.existsSync()) break;
        // Video and audio belong to the editor's playhead reader. A whole-file
        // pull here takes the link, so playback cannot start on the first chunks.
        if (_editorStreams(e.path) || e.size > 32 * 1024 * 1024) continue;
        pulled += (await _enqueue(() => _prefetchOne(e))).pulled;
        if (closed || !checkout.dir.existsSync()) break;
        await Future.delayed(
          prefetchGap +
              Duration(microseconds: e.size * 1000000 ~/ prefetchRate),
        );
      }
      return pulled;
    } finally {
      _prefetching = false;
    }
  }

  Future<SyncResult> _prefetchOne(FileEntry e) async {
    final res = SyncResult();
    // Already tracked (synced, deleted or edited locally) or an untracked
    // local copy: either way the file belongs to the normal pull/push flow.
    if (checkout.manifest.containsKey(e.path)) return res;
    if (await checkout.stat(e.path) != null) return res;
    const tmp = '.wfm/prefetch.part';
    try {
      await _fetch(e, tmp);
      checkout.manifest.remove(tmp);
      final dest = checkout.file(e.path);
      if (dest.existsSync()) {
        // The user staged the same path mid-fetch; theirs wins.
        await checkout.file(tmp).delete();
        return res;
      }
      await dest.parent.create(recursive: true);
      final st =
          await checkout.file(tmp).rename(dest.path).then((f) => f.stat());
      checkout.manifest[e.path] = SyncEntry(
        rev: e.rev,
        size: st.size,
        mtime: st.modified.millisecondsSinceEpoch,
      );
      await checkout.save();
      res.pulled = 1;
    } catch (_) {
      // A torn partial under `.wfm/` is invisible to scans; drop it anyway.
      final f = checkout.file(tmp);
      if (f.existsSync()) await f.delete();
      rethrow;
    }
    return res;
  }

  Future<void> _fetch(FileEntry e, [String? toRel]) async {
    // A torn-down checkout must not be resurrected by a late pull.
    if (!checkout.dir.existsSync()) return;
    final dest = toRel ?? e.path;
    final f = checkout.file(dest);
    await f.parent.create(recursive: true);
    final sink = f.openWrite();
    try {
      await api.downloadInto(projectId, e.path, sink);
    } finally {
      await sink.close();
    }
    final st = await f.stat();
    checkout.manifest[dest] = SyncEntry(
      rev: e.rev,
      size: st.size,
      mtime: st.modified.millisecondsSinceEpoch,
    );
  }

  /// Push local changes: new files create with base "none", modified files
  /// update with their last-synced rev, and files deleted locally delete
  /// remotely. An untracked local copy of a file the server already has is
  /// adopted by size, never re-uploaded; `(conflict)` copies stay local and
  /// never upload at all. A 409 mid-push means the server moved; its bytes
  /// are kept as a conflict file and ours is retried over the fresh rev.
  Future<SyncResult> push() => _enqueue(_push);

  Future<SyncResult> _push() async {
    phase = 'push';
    final res = SyncResult();
    await checkout.load();
    final changed = await checkout.scan();
    final remote = {
      for (final e in await api.manifest(projectId))
        if (!e.isDir) e.path: e,
    };
    final uploaded = <String>{};
    var i = 0;
    for (final rel in changed) {
      i++;
      onProgress?.call(rel, i, changed.length);
      final f = checkout.file(rel);
      if (!f.existsSync()) {
        final base = checkout.manifest[rel]?.rev;
        if (base == null) continue;
        try {
          await api.deleteFile(projectId, rel, clientId: clientId, base: base);
          res.pushed++;
        } on ApiException catch (e) {
          if (e.status != 409) rethrow;
          // Remote changed under us: untrack so the next pull brings the
          // server's version back instead of losing it.
        }
        checkout.manifest.remove(rel);
        continue;
      }
      // `(conflict N)` copies are sync artifacts: the bytes the server had
      // when a push raced. Re-uploading them nests them under yet another
      // conflict name on every scan, so they never leave the checkout.
      if (p.posix.basename(rel).contains('(conflict ')) continue;
      var base = checkout.manifest[rel]?.rev;
      final e = remote[rel];
      if (base == null && e != null) {
        // An untracked local copy of a file the server already holds can only
        // be adopted after proving the bytes are identical. Otherwise leave the
        // base as "none" so the normal 409 path keeps the server copy aside.
        final st0 = await f.stat();
        if (st0.size == e.size &&
            e.sha256.isNotEmpty &&
            await sha256Stream(f.openRead()) == e.sha256) {
          checkout.manifest[rel] = SyncEntry(
            rev: e.rev,
            size: st0.size,
            mtime: st0.modified.millisecondsSinceEpoch,
          );
          continue;
        }
      }
      await _put(rel, f, base ?? 'none', res.conflicts);
      uploaded.add(rel);
      final st = await f.stat();
      checkout.manifest[rel] = SyncEntry(
        rev: '',
        size: st.size,
        mtime: st.modified.millisecondsSinceEpoch,
      );
      res.pushed++;
    }
    final remoteNow = {
      for (final e in await api.manifest(projectId))
        if (!e.isDir) e.path: e,
    };
    for (final e in remoteNow.values) {
      final known = checkout.manifest[e.path];
      if (known != null && uploaded.contains(e.path)) known.rev = e.rev;
    }
    await checkout.save();
    return res;
  }

  Future<void> _put(
    String rel,
    File f,
    String base,
    List<String> conflicts,
  ) async {
    try {
      return await _upload(rel, f, base);
    } on ApiException catch (e) {
      if (e.status != 409) rethrow;
      final fresh = e.rev;
      if (fresh == null) {
        // Deleted on the server while we edited: ours becomes the file.
        return _upload(rel, f, 'none');
      }
      final other = checkout.conflictPath(rel, _ts());
      await _fetch(
        FileEntry.fromJson({
          'name': p.posix.basename(rel),
          'path': rel,
          'rev': fresh,
        }),
        other,
      );
      checkout.manifest.remove(other);
      conflicts.add(rel);
      return _upload(rel, f, fresh);
    }
  }

  Future<void> _upload(String rel, File f, String base) async {
    final size = await f.length();
    await api.uploadChunkedStream(
      projectId,
      rel,
      size,
      (a, b) => f.openRead(a, b),
      (sent, total) => onFileProgress?.call(rel, sent, total),
      clientId,
      base,
    );
  }
}
