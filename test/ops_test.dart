import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:wfm/ops.dart';

void main() {
  test('tracks an operation while it is running', () async {
    final q = OpsQueue();
    final gate = Completer<int>();
    final done = q.run('a', () => gate.future);

    expect(q.busy('a'), isTrue);
    gate.complete(1);

    expect(await done, 1);
    expect(q.busy('a'), isFalse);
  });

  test('clears an operation when it fails', () async {
    final q = OpsQueue();
    final failed = q.run('a', () async => throw StateError('kaput'));

    await expectLater(failed, throwsStateError);
    expect(q.busy('a'), isFalse);
  });
}
