import 'dart:async';

import 'package:flutter/services.dart';

import 'runner.dart';

typedef EmbeddedFilmcraftCall = Future<bool> Function(
  String method,
  Map<String, Object?> message,
);

class EmbeddedFilmcraftBridge {
  EmbeddedFilmcraftBridge({EmbeddedFilmcraftCall? call})
      : _call = call ?? _platformCall;

  static const _channel = MethodChannel('wfm/filmcraft');
  final EmbeddedFilmcraftCall _call;

  static Future<bool> _platformCall(
    String method,
    Map<String, Object?> message,
  ) async {
    try {
      final value = await _channel.invokeMethod<bool>(method, message);
      return value ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> start(Map<String, String> env, List<String> args) =>
      _call('start', {'env': env, 'args': args});
  Future<bool> stop() => _call('stop', const {});
  Future<bool> isOpen() => _call('isOpen', const {});
}

class EmbeddedFilmcraftProcess implements CraftProcess {
  EmbeddedFilmcraftProcess._(this._bridge, Duration pollInterval) {
    _poll = Timer.periodic(pollInterval, (_) => unawaited(_probe()));
  }

  static Future<EmbeddedFilmcraftProcess> launch(
    Map<String, String> env,
    List<String> args, {
    EmbeddedFilmcraftBridge? bridge,
    Duration pollInterval = const Duration(milliseconds: 300),
  }) async {
    final b = bridge ?? EmbeddedFilmcraftBridge();
    if (!await b.start(env, args)) {
      throw StateError('embedded FilmCraft did not start');
    }
    return EmbeddedFilmcraftProcess._(b, pollInterval);
  }

  final EmbeddedFilmcraftBridge _bridge;
  final _exit = Completer<int>();
  Timer? _poll;

  Future<void> _probe() async {
    if (_exit.isCompleted) return;
    if (!await _bridge.isOpen()) finish(0);
  }

  void finish(int code) {
    if (_exit.isCompleted) return;
    _poll?.cancel();
    _exit.complete(code);
  }

  @override
  int get pid => 0;

  @override
  Future<int> get exit => _exit.future;

  @override
  Stream<List<int>> get stdout => const Stream.empty();

  @override
  Stream<List<int>> get stderr => const Stream.empty();

  @override
  void kill() {
    unawaited(_bridge.stop());
  }

  @override
  bool get alive => !_exit.isCompleted;
}

CraftSpawn? embeddedFilmcraftSpawnForTesting;

Future<CraftProcess> embeddedFilmcraftSpawn(
  String exe,
  List<String> args, {
  String? workingDirectory,
  Map<String, String>? env,
}) {
  final test = embeddedFilmcraftSpawnForTesting;
  if (test != null) {
    return test(exe, args, workingDirectory: workingDirectory, env: env);
  }
  return EmbeddedFilmcraftProcess.launch({...?env}, args);
}
