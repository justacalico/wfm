import 'dart:async';

import 'package:flutter/material.dart';

import 'theme.dart';

class Op {
  final String id;
  final String label;
  int done = 0;
  int total;
  int state = 0;
  Object? error;
  final void Function() poke;
  Op(this.id, this.label, this.total, this.poke);

  void bump() {
    done++;
    poke();
  }

  void setProgress(int done, int total) {
    this.done = done;
    this.total = total;
    poke();
  }
}

class OpsQueue extends ChangeNotifier {
  final ops = <Op>[];

  bool busy(String id) => ops.any((o) => o.id == id && o.state == 0);

  Future<T> run<T>(String id, String label, int total,
      Future<T> Function(Op op) work) async {
    final op = Op(id, label, total, notifyListeners);
    ops.add(op);
    notifyListeners();
    try {
      final r = await work(op);
      op.state = 1;
      notifyListeners();
      return r;
    } catch (e) {
      op.state = 2;
      op.error = e;
      notifyListeners();
      rethrow;
    }
  }

  void dismiss(Op o) {
    ops.remove(o);
    notifyListeners();
  }
}

class _AutoDismiss extends StatefulWidget {
  final Op op;
  final OpsQueue queue;
  final Widget child;
  const _AutoDismiss(
      {super.key, required this.op, required this.queue, required this.child});

  @override
  State<_AutoDismiss> createState() => _AutoDismissState();
}

class _AutoDismissState extends State<_AutoDismiss> {
  Timer? _timer;

  @override
  Widget build(BuildContext context) {
    if (widget.op.state == 1) {
      _timer ??= Timer(
          const Duration(seconds: 4), () => widget.queue.dismiss(widget.op));
    }
    return widget.child;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

Widget opsBar(BuildContext context, OpsQueue queue) => AnimatedBuilder(
      animation: queue,
      builder: (c, _) {
        if (queue.ops.isEmpty) return const SizedBox.shrink();
        return Material(
          color: Theme.of(c).colorScheme.surfaceContainerHigh,
          shape: Border(
            top: surfaceBorderSide(c),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                for (final o in queue.ops)
                  _AutoDismiss(
                    key: ValueKey(o),
                    op: o,
                    queue: queue,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(children: [
                        switch (o.state) {
                          1 => const Icon(Icons.check_circle_outline, size: 16),
                          2 => const Icon(Icons.error_outline, size: 16),
                          _ => const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2)),
                        },
                        const SizedBox(width: 8),
                        Expanded(
                            child:
                                Text(o.label, overflow: TextOverflow.ellipsis)),
                        const SizedBox(width: 8),
                        if (o.state == 0 && o.total > 0)
                          Text('${o.done} / ${o.total}',
                              style: Theme.of(c).textTheme.labelSmall),
                        if (o.state == 2)
                          Expanded(
                              child: Text(o.error?.toString() ?? '',
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontSize: 11,
                                      color: Theme.of(c).colorScheme.error))),
                        if (o.state != 0) ...[
                          const SizedBox(width: 4),
                          InkWell(
                              onTap: () => queue.dismiss(o),
                              child: const Icon(Icons.close, size: 16)),
                        ],
                        if (o.state == 0)
                          SizedBox(
                              width: 120,
                              child: LinearProgressIndicator(
                                  value:
                                      o.total > 0 ? o.done / o.total : null)),
                      ]),
                    ),
                  ),
              ]),
            ),
          ),
        );
      },
    );
