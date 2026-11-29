import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

/// One craft open/run's live log. Lines land in [lines] (listened to by the
/// opening dialog through [changed]) and are mirrored to
/// `<checkout>/.wfm/run.log` once [attach] runs, plus the app-wide
/// `logs/craft.log` so a run that died before its checkout existed still
/// leaves a trail.
class CraftLog {
  CraftLog(this.tag);

  /// Prefix for this run's lines in the shared file, e.g. `filmcraft:p1`.
  final String tag;
  final lines = <String>[];
  final changed = ValueNotifier<int>(0);

  /// The buffer feeds the live dialog, so it stays small; the files get
  /// every line regardless.
  static const maxLines = 400;

  IOSink? _sink;
  String? _path;
  static IOSink? _global;

  String? get path => _path;

  static String _stamp() {
    final n = DateTime.now();
    String pad(int v, [int w = 2]) => v.toString().padLeft(w, '0');
    return '${pad(n.hour)}:${pad(n.minute)}:${pad(n.second)}.${pad(n.millisecond, 3)}';
  }

  /// Open the shared debug file under app support. Idempotent: later calls
  /// just report where the log lives.
  static Future<File> initGlobal(Directory dir) async {
    final f = File(p.join(dir.path, 'logs', 'craft.log'));
    if (_global == null) {
      await f.parent.create(recursive: true);
      _global = f.openWrite(mode: FileMode.append);
      _global!.writeln('--- ${DateTime.now().toIso8601String()} ---');
    }
    return f;
  }

  /// Drop the shared sink. The close is not awaited: a sink still draining
  /// queued writes must not stall whoever asks for a fresh file.
  static Future<void> closeGlobal() async {
    final g = _global;
    _global = null;
    unawaited(g?.close().catchError((_) {}));
  }

  void add(String line) {
    final stamped = '${_stamp()}  $line';
    lines.add(stamped);
    if (lines.length > maxLines) lines.removeAt(0);
    changed.value++;
    final tagged = '[$tag] $stamped';
    try {
      _sink?.writeln(tagged);
      _global?.writeln(tagged);
    } catch (_) {}
  }

  /// Start appending to [f]; everything buffered so far is flushed first so
  /// the file shows the whole open, not just what came after the checkout.
  Future<void> attach(File f) async {
    _path = f.path;
    try {
      await f.parent.create(recursive: true);
      _sink = f.openWrite(mode: FileMode.append);
      for (final l in lines) {
        _sink!.writeln('[$tag] $l');
      }
    } catch (_) {}
    changed.value++;
  }

  /// Fold a byte stream (editor stdout/stderr) into the log. A spawned
  /// process whose pipes go unread stalls once the pipe buffer fills, so
  /// draining them here is also what keeps a chatty editor alive.
  void attachOutput(Stream<List<int>> stream, String name) {
    stream
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((l) => add('$name| $l'), onError: (_) {});
  }

  Future<void> close() async {
    try {
      await _sink?.flush();
      await _sink?.close();
    } catch (_) {}
    _sink = null;
  }
}
