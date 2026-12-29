import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wfm/craft/embedded.dart';
import 'package:wfm/craft/runner.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    embeddedFilmcraftSpawnForTesting = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('wfm/filmcraft'), null);
  });

  test('bridge forwards launch messages and maps platform failures', () async {
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('wfm/filmcraft'),
            (call) async {
      calls.add(call);
      return switch (call.method) {
        'start' => true,
        'stop' => null,
        'isOpen' => true,
        _ => false,
      };
    });
    final bridge = EmbeddedFilmcraftBridge();
    expect(await bridge.start({'A': 'b'}, ['doc.fcproj']), isTrue);
    expect(await bridge.stop(), isFalse);
    expect(await bridge.isOpen(), isTrue);
    expect(calls, hasLength(3));
    expect(calls.first.method, 'start');
    expect(calls.first.arguments, {
      'env': {'A': 'b'},
      'args': ['doc.fcproj'],
    });

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('wfm/filmcraft'),
            (call) async => throw PlatformException(code: 'native'));
    expect(await bridge.start(const {}, const []), isFalse);
  });

  test('embedded process exits when the native window closes', () async {
    var open = true;
    Map<String, Object?>? startMessage;
    final bridge = EmbeddedFilmcraftBridge(call: (method, message) async {
      if (method == 'start') {
        startMessage = message;
        return true;
      }
      if (method == 'isOpen') return open;
      return false;
    });
    final proc = await EmbeddedFilmcraftProcess.launch(
      {'WFM_PROJECT_NAME': 'Film'},
      ['project.fcproj'],
      bridge: bridge,
      pollInterval: const Duration(milliseconds: 1),
    );
    expect(startMessage, {
      'env': {'WFM_PROJECT_NAME': 'Film'},
      'args': ['project.fcproj'],
    });
    expect(proc.pid, 0);
    expect(proc.alive, isTrue);
    expect(await proc.stdout.isEmpty, isTrue);
    expect(await proc.stderr.isEmpty, isTrue);
    open = false;
    await proc.exit.timeout(const Duration(seconds: 2));
    expect(proc.alive, isFalse);
  });

  test('embedded process kill stops the native window', () async {
    var stopped = false;
    var open = true;
    final bridge = EmbeddedFilmcraftBridge(call: (method, message) async {
      if (method == 'stop') {
        stopped = true;
        open = false;
        return true;
      }
      if (method == 'isOpen') return open;
      return method == 'start';
    });
    final proc = await EmbeddedFilmcraftProcess.launch(
      const {},
      const [],
      bridge: bridge,
      pollInterval: const Duration(milliseconds: 1),
    );
    proc.kill();
    expect(stopped, isTrue);
    expect(proc.alive, isTrue);
    await proc.exit.timeout(const Duration(seconds: 2));
    expect(proc.alive, isFalse);
  });

  test('embedded launch failure is reported', () async {
    final bridge = EmbeddedFilmcraftBridge(call: (_, __) async => false);
    await expectLater(
      EmbeddedFilmcraftProcess.launch(const {}, const [], bridge: bridge),
      throwsStateError,
    );
  });

  test('spawn uses the test hook and otherwise starts the bridge', () async {
    String? exe;
    List<String>? args;
    String? seenWorkingDirectory;
    Map<String, String>? seenEnv;
    embeddedFilmcraftSpawnForTesting = (e, a, {workingDirectory, env}) async {
      exe = e;
      args = a;
      seenWorkingDirectory = workingDirectory;
      seenEnv = env;
      throw StateError('stop here');
    };
    await expectLater(
      embeddedFilmcraftSpawn('embedded-filmcraft', ['doc'],
          workingDirectory: 'checkout', env: {'A': 'b'}),
      throwsStateError,
    );
    expect(exe, 'embedded-filmcraft');
    expect(args, ['doc']);
    expect(seenWorkingDirectory, 'checkout');
    expect(seenEnv, {'A': 'b'});

    embeddedFilmcraftSpawnForTesting = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('wfm/filmcraft'), (call) async => true);
    final proc = await embeddedFilmcraftSpawn('embedded-filmcraft', const []);
    expect(proc, isA<CraftProcess>());
    proc.kill();
  });
}
