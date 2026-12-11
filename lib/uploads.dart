import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'l10n/app_localizations.dart';
import 'util.dart';

class UploadJob {
  final String pid, name;
  int total;
  int sent = 0;
  int state = 0;
  Object? error;
  final Future<void> Function(void Function(int sent, int total) onProgress)
      run;
  UploadJob(this.pid, this.name, this.total, this.run);
}

class UploadQueue extends ChangeNotifier {
  final jobs = <UploadJob>[];
  bool _draining = false;

  Future<void> enqueue(List<UploadJob> js) async {
    if (!_draining) {
      final pids = {for (final j in js) j.pid};
      jobs.removeWhere(
          (j) => pids.contains(j.pid) && (j.state == 2 || j.state == 3));
    }
    jobs.addAll(js);
    notifyListeners();
    if (_draining) return;
    _draining = true;
    try {
      while (true) {
        UploadJob? next;
        for (final j in jobs) {
          if (j.state == 0) {
            next = j;
            break;
          }
        }
        if (next == null) break;
        next.state = 1;
        notifyListeners();
        try {
          var lastProgress = DateTime.fromMillisecondsSinceEpoch(0);
          await next.run((s, t) {
            next!.sent = s;
            next.total = t;
            final now = DateTime.now();
            if (s >= t || now.difference(lastProgress).inMilliseconds >= 150) {
              lastProgress = now;
              notifyListeners();
            }
          });
          next.state = 2;
        } catch (e) {
          next.state = 3;
          next.error = e;
        }
        notifyListeners();
      }
    } finally {
      _draining = false;
    }
  }

  void dismiss(UploadJob j) {
    jobs.remove(j);
    notifyListeners();
  }
}

({
  int total,
  int done,
  int failed,
  int sentBytes,
  int totalBytes,
  double? progress,
}) uploadStats(Iterable<UploadJob> jobs) {
  var total = 0;
  var done = 0;
  var failed = 0;
  var sentBytes = 0;
  var totalBytes = 0;
  for (final j in jobs) {
    total++;
    totalBytes += math.max(j.total, 0);
    if (j.state == 2) {
      done++;
      sentBytes += math.max(j.total, 0);
    } else {
      if (j.state == 3) failed++;
      sentBytes += math.max(j.sent, 0);
    }
  }
  double? progress;
  if (totalBytes > 0) {
    progress = (sentBytes / totalBytes).clamp(0.0, 1.0).toDouble();
  } else if (total > 0) {
    progress = (done + failed) / total;
  }
  return (
    total: total,
    done: done,
    failed: failed,
    sentBytes: sentBytes,
    totalBytes: totalBytes,
    progress: progress,
  );
}

int _jobRank(UploadJob j) => switch (j.state) {
      1 => 0,
      3 => 1,
      0 => 2,
      _ => 3,
    };

String _jobStatus(AppLocalizations l10n, UploadJob j) => switch (j.state) {
      0 => l10n.uploadQueued,
      1 => j.total > 0
          ? '${fmtBytes(j.sent)} / ${fmtBytes(j.total)}'
          : fmtBytes(j.sent),
      2 => j.total > 0 ? '${l10n.done}  ·  ${fmtBytes(j.total)}' : l10n.done,
      _ => '${j.error ?? ''}',
    };

Widget _jobIcon(BuildContext context, UploadJob j) => switch (j.state) {
      0 => const Icon(Icons.schedule, size: 18),
      1 => const SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      2 => Icon(
          Icons.check_circle_outline,
          size: 18,
          color: Theme.of(context).colorScheme.primary,
        ),
      _ => Icon(
          Icons.error_outline,
          size: 18,
          color: Theme.of(context).colorScheme.error,
        ),
    };

Widget _jobTile(BuildContext context, UploadQueue queue, UploadJob j) {
  final l10n = AppLocalizations.of(context);
  final failed = j.state == 3;
  final active = j.state == 1;
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: _jobIcon(context, j),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(j.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 2),
              Text(
                _jobStatus(l10n, j),
                maxLines: failed ? 2 : 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color:
                          failed ? Theme.of(context).colorScheme.error : null,
                    ),
              ),
              if (active) ...[
                const SizedBox(height: 5),
                LinearProgressIndicator(
                  value:
                      j.total > 0 ? (j.sent / j.total).clamp(0.0, 1.0) : null,
                  minHeight: 3,
                ),
              ],
            ],
          ),
        ),
        if (failed)
          IconButton(
            tooltip: l10n.close,
            visualDensity: VisualDensity.compact,
            iconSize: 18,
            onPressed: () {
              queue.dismiss(j);
              if (!queue.jobs.any((x) => x.pid == j.pid)) {
                Navigator.of(context).maybePop();
              }
            },
            icon: const Icon(Icons.close),
          ),
      ],
    ),
  );
}

class UploadsPanel extends StatelessWidget {
  final UploadQueue queue;
  final String pid;
  const UploadsPanel({super.key, required this.queue, required this.pid});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: queue,
      builder: (context, _) {
        final l10n = AppLocalizations.of(context);
        final jobs = queue.jobs.where((j) => j.pid == pid).toList();
        final stats = uploadStats(jobs);
        final running = jobs.any((j) => j.state == 0 || j.state == 1);
        final complete = jobs.isNotEmpty && !running;
        final ordered = jobs.asMap().entries.toList()
          ..sort((a, b) {
            final rank = _jobRank(a.value).compareTo(_jobRank(b.value));
            return rank == 0 ? a.key.compareTo(b.key) : rank;
          });
        final percent = stats.progress == null
            ? null
            : '${(stats.progress! * 100).floor()}%';
        final countDetails = <String>[
          l10n.uploadProgress(stats.done, stats.total),
          if (percent != null) percent,
        ].join('  ·  ');
        final byteLine = stats.totalBytes > 0
            ? '${fmtBytes(stats.sentBytes)} / ${fmtBytes(stats.totalBytes)}'
            : '';
        final title = running
            ? l10n.uploadingFiles
            : stats.failed > 0
                ? l10n.uploadFinishedWithErrors
                : l10n.uploadFinished;
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 8, 12),
            child: Column(
              children: [
                Row(
                  children: [
                    Icon(
                      running
                          ? Icons.cloud_upload_outlined
                          : stats.failed > 0
                              ? Icons.error_outline
                              : Icons.check_circle_outline,
                      color: stats.failed > 0
                          ? Theme.of(context).colorScheme.error
                          : Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          Text(
                            countDetails,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          if (byteLine.isNotEmpty || stats.failed > 0)
                            Text.rich(
                              TextSpan(
                                style: Theme.of(context).textTheme.bodySmall,
                                children: [
                                  if (byteLine.isNotEmpty)
                                    TextSpan(text: byteLine),
                                  if (byteLine.isNotEmpty && stats.failed > 0)
                                    const TextSpan(text: '  ·  '),
                                  if (stats.failed > 0)
                                    TextSpan(
                                      text: l10n.uploadsFailed(stats.failed),
                                      style: TextStyle(
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.error,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: complete ? l10n.done : l10n.close,
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                LinearProgressIndicator(
                  value: stats.progress ?? 0,
                  minHeight: 5,
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: Scrollbar(
                    thumbVisibility: true,
                    child: ListView.separated(
                      padding: EdgeInsets.zero,
                      itemCount: ordered.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, i) =>
                          _jobTile(context, queue, ordered[i].value),
                    ),
                  ),
                ),
                if (running) ...[
                  const Divider(height: 16),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      l10n.uploadsContinue,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

Future<void> showUploadsPanel(
  BuildContext context,
  UploadQueue queue,
  String pid,
) {
  final narrow = MediaQuery.sizeOf(context).width < 640;
  if (narrow) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (sheetContext) => SizedBox(
        height: MediaQuery.sizeOf(sheetContext).height * 0.78,
        child: UploadsPanel(queue: queue, pid: pid),
      ),
    );
  }
  final size = MediaQuery.sizeOf(context);
  return showDialog<void>(
    context: context,
    builder: (_) => Dialog(
      child: SizedBox(
        width: 560,
        height: math.min(560, size.height * 0.74),
        child: UploadsPanel(queue: queue, pid: pid),
      ),
    ),
  );
}
