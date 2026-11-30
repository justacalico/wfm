import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wfm/ops.dart';
import 'helpers.dart';

void main() {
  Future<void> pumpBar(WidgetTester t, OpsQueue q) async {
    await t.pumpWidget(
        testApp(Scaffold(body: Builder(builder: (c) => opsBar(c, q)))));
  }

  testWidgets('ops bar shows progress, done and error states', (t) async {
    final q = OpsQueue();
    await pumpBar(t, q);
    expect(find.byType(LinearProgressIndicator), findsNothing);

    final gate = Completer<int>();
    final done = q.run('a', 'Working', 3, (op) async {
      op.bump();
      op.bump();
      return gate.future;
    });
    await t.pump();
    expect(q.busy('a'), isTrue);
    expect(find.text('Working'), findsOneWidget);
    expect(find.text('2 / 3'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    gate.complete(1);
    await done;
    await t.pump();
    expect(q.busy('a'), isFalse);
    expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);
    expect(find.byIcon(Icons.close), findsOneWidget);

    final failed =
        q.run('b', 'Broken', 0, (_) async => throw StateError('kaput'));
    expect(failed, throwsStateError);
    await t.pump();
    expect(find.text('Broken'), findsOneWidget);
    expect(find.textContaining('kaput'), findsOneWidget);
    expect(find.byIcon(Icons.error_outline), findsOneWidget);

    await t.tap(find.byIcon(Icons.close).first);
    await t.pump();
    expect(q.ops, hasLength(1));
    await t.tap(find.byIcon(Icons.close));
    await t.pump();
    expect(q.ops, isEmpty);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('ops bar clears finished ops on its own', (t) async {
    final q = OpsQueue();
    await pumpBar(t, q);
    await q.run('a', 'Working', 0, (_) async => 1);
    await t.pump();
    expect(find.text('Working'), findsOneWidget);
    await t.pump(const Duration(seconds: 4));
    expect(q.ops, isEmpty);
    expect(find.text('Working'), findsNothing);
  });
}
