import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'api.dart';
import 'l10n/app_localizations.dart';
import 'main.dart';
import 'platform.dart';
import 'privacy.dart';
import 'util.dart';
import 'youtube.dart';

class RenderQueueButton extends StatefulWidget {
  final VoidCallback? onNavigate;
  const RenderQueueButton({super.key, this.onNavigate});

  @override
  State<RenderQueueButton> createState() => _RenderQueueButtonState();
}

class _QueueState {
  final List<RenderJob>? jobs;
  final List<YouTubeUpload> uploads;
  final bool youTubeConfigured;
  final Object? error;
  const _QueueState(
      {this.jobs,
      this.uploads = const [],
      this.youTubeConfigured = false,
      this.error});
}

class _RenderQueueButtonState extends State<RenderQueueButton> {
  final _link = LayerLink();
  final _state = ValueNotifier(const _QueueState());
  OverlayEntry? _overlay;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _close();
    _state.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final jobs = await Api.i.myRenders();
      YouTubeConnection? connection;
      try {
        connection = await Api.i.youTubeConnection();
      } catch (_) {}
      final configured = connection?.configured ?? false;
      var uploads = const <YouTubeUpload>[];
      if (configured) {
        try {
          uploads = await Api.i.youTubeUploads();
        } catch (_) {}
      }
      if (!mounted) return;
      _state.value = _QueueState(
          jobs: jobs, uploads: uploads, youTubeConfigured: configured);
    } catch (e) {
      if (!mounted) return;
      _state.value = _QueueState(error: e);
    }
  }

  void _close() {
    final e = _overlay;
    if (e == null) return;
    _overlay = null;
    e.remove();
  }

  void _toggle() {
    final wasOpen = _overlay != null;
    _close();
    if (!wasOpen) {
      _overlay = OverlayEntry(builder: (_) {
        final narrow = MediaQuery.sizeOf(context).width < 720;
        final panel = _RenderQueueFlyout(
          state: _state,
          onRefresh: _load,
          onCancel: _cancel,
          onClear: _clear,
          onDownload: _download,
          onUpload: _uploadToYouTube,
          onReconnect: _connectYouTube,
          onOpen: _openProject,
        );
        return Stack(children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _close,
              child: const SizedBox.expand(),
            ),
          ),
          if (narrow)
            SafeArea(child: Center(child: panel))
          else
            CompositedTransformFollower(
              link: _link,
              targetAnchor: Alignment.topRight,
              followerAnchor: Alignment.bottomLeft,
              offset: const Offset(8, 0),
              child: panel,
            ),
        ]);
      });
      Overlay.of(context).insert(_overlay!);
      _load();
    }
  }

  Future<void> _cancel(RenderJob job) async {
    try {
      await Api.i.cancelRender(job.id);
      await _load();
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<void> _clear() async {
    final jobs = [
      for (final job in _state.value.jobs ?? const <RenderJob>[])
        if (!job.active) job,
    ];
    _close();
    if (!await confirm(context, context.l10n.clearQueue,
        context.l10n.clearQueueBody(jobs.length))) {
      return;
    }
    try {
      for (final job in jobs) {
        await Api.i.deleteRender(job.id);
      }
      await _load();
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<void> _download(RenderJob job) async {
    try {
      final files = await Api.i.files(job.projectId, 'Exports');
      final matches = files
          .where((e) =>
              !e.isDir &&
              (e.name == job.outputName ||
                  e.name.startsWith('${job.outputName}.')))
          .toList();
      if (matches.isEmpty) throw StateError('not found');
      matches.sort((a, b) => b.size.compareTo(a.size));
      await openExternal(Api.i.downloadUrl(
          job.projectId, 'Exports/${matches.first.name}',
          dl: true));
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<void> _uploadToYouTube(RenderJob job) async {
    _close();
    final upload = await showDialog<YouTubeUpload>(
        context: context,
        builder: (_) => YouTubeUploadDialog(
              initialTitle:
                  job.outputName.replaceFirst(RegExp(r'\.[^.]+$'), ''),
              onUpload: (title, description, privacy) => Api.i
                  .createYouTubeUpload(job.id,
                      title: title, description: description, privacy: privacy),
            ));
    if (upload != null) await _load();
  }

  Future<void> _connectYouTube() async {
    try {
      await openExternal(Api.i.youTubeConnectUrl());
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<void> _openProject(RenderJob job) async {
    try {
      final project = await Api.i.project(job.projectId);
      if (!mounted) return;
      _close();
      context
          .findAncestorStateOfType<ShellState>()
          ?.openProject(project, tab: 1);
      widget.onNavigate?.call();
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return CompositedTransformTarget(
      link: _link,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 1),
        child: Material(
          color: Colors.transparent,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: ValueListenableBuilder<_QueueState>(
            valueListenable: _state,
            builder: (context, state, _) {
              final active = state.jobs?.where((j) => j.active).length ?? 0;
              return ListTile(
                dense: true,
                leading: Badge(
                  isLabelVisible: active > 0,
                  label: Text('$active'),
                  child: const Icon(Icons.rocket_launch_outlined, size: 20),
                ),
                title: Text(l10n.renderQueue, overflow: TextOverflow.ellipsis),
                shape: const StadiumBorder(),
                onTap: _toggle,
              );
            },
          ),
        ),
      ),
    );
  }
}

int _youTubeActivity(YouTubeUpload upload) =>
    math.max(upload.createdAt, math.max(upload.updatedAt, upload.finishedAt));

List<RenderJob> sortedQueueJobs(
    List<RenderJob> jobs, List<YouTubeUpload> uploads) {
  final uploadActivity = <String, int>{};
  for (final upload in uploads) {
    if (upload.renderId.isEmpty) continue;
    uploadActivity[upload.renderId] = math.max(
        _youTubeActivity(upload), uploadActivity[upload.renderId] ?? 0);
  }

  int activity(RenderJob job) => math.max(
      math.max(job.createdAt, job.finishedAt), uploadActivity[job.id] ?? 0);

  return [...jobs]..sort((a, b) {
      final byActivity = activity(b).compareTo(activity(a));
      if (byActivity != 0) return byActivity;
      final byCreated = b.createdAt.compareTo(a.createdAt);
      if (byCreated != 0) return byCreated;
      return a.id.compareTo(b.id);
    });
}

class _RenderQueueFlyout extends StatelessWidget {
  final ValueListenable<_QueueState> state;
  final Future<void> Function() onRefresh;
  final void Function(RenderJob) onCancel;
  final VoidCallback onClear;
  final void Function(RenderJob) onDownload;
  final void Function(RenderJob) onUpload;
  final VoidCallback onReconnect;
  final void Function(RenderJob) onOpen;

  const _RenderQueueFlyout({
    required this.state,
    required this.onRefresh,
    required this.onCancel,
    required this.onClear,
    required this.onDownload,
    required this.onUpload,
    required this.onReconnect,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final oled = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: oled ? Colors.black : cs.surfaceContainerHigh,
      elevation: 8,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: Container(
        width: math.min(380, MediaQuery.sizeOf(context).width - 24),
        constraints: const BoxConstraints(maxHeight: 420),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: oled ? cs.outline : cs.outlineVariant),
        ),
        child: ValueListenableBuilder<_QueueState>(
          valueListenable: state,
          builder: (context, value, _) {
            final jobs = value.jobs;
            final sorted = jobs == null
                ? const <RenderJob>[]
                : sortedQueueJobs(jobs, value.uploads);
            return Column(mainAxisSize: MainAxisSize.min, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
                child: Row(children: [
                  Expanded(
                    child: Text(l10n.renderQueue,
                        style: Theme.of(context).textTheme.titleSmall),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.clear_all, size: 20),
                    tooltip: l10n.clearQueue,
                    onPressed: jobs?.any((job) => !job.active) ?? false
                        ? onClear
                        : null,
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.refresh, size: 20),
                    tooltip: l10n.refresh,
                    onPressed: onRefresh,
                  ),
                ]),
              ),
              if (value.error != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(l10n.renderQueueLoadError,
                        textAlign: TextAlign.center),
                    const SizedBox(height: 8),
                    TextButton(onPressed: onRefresh, child: Text(l10n.retry)),
                  ]),
                )
              else if (jobs == null)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (jobs.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
                  child: Center(child: Text(l10n.renderQueueEmpty)),
                )
              else
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                    child: Column(children: [
                      for (final job in sorted)
                        _RenderJobRow(
                          job: job,
                          onCancel: onCancel,
                          onDownload: onDownload,
                          onUpload: onUpload,
                          onReconnect: onReconnect,
                          youTubeConfigured: value.youTubeConfigured,
                          uploads: [
                            for (final upload in value.uploads)
                              if (upload.renderId == job.id) upload,
                          ],
                          onOpen: onOpen,
                        ),
                    ]),
                  ),
                ),
            ]);
          },
        ),
      ),
    );
  }
}

String renderQueueStatus(AppLocalizations l10n, RenderJob job) {
  if (job.active && job.statusText.isNotEmpty) return job.statusText;
  return switch (job.status) {
    'queued' => l10n.renderStatusQueued,
    'running' => l10n.renderStatusRunning,
    'done' => l10n.renderStatusDone,
    'failed' => l10n.renderStatusFailed,
    'canceled' => l10n.renderStatusCanceled,
    _ => job.status,
  };
}

class _RenderJobRow extends StatelessWidget {
  final RenderJob job;
  final void Function(RenderJob) onCancel;
  final void Function(RenderJob) onDownload;
  final void Function(RenderJob) onUpload;
  final VoidCallback onReconnect;
  final void Function(RenderJob) onOpen;
  final List<YouTubeUpload> uploads;
  final bool youTubeConfigured;

  const _RenderJobRow({
    required this.job,
    required this.onCancel,
    required this.onDownload,
    required this.onUpload,
    required this.onReconnect,
    required this.onOpen,
    required this.uploads,
    required this.youTubeConfigured,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final project = job.projectName.isEmpty
        ? job.projectId
        : Privacy.project(l10n, job.projectId, job.projectName);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => onOpen(job),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(
                  switch (job.status) {
                    'done' => Icons.check_circle_outline,
                    'failed' => Icons.error_outline,
                    'canceled' => Icons.cancel_outlined,
                    _ => Icons.timelapse,
                  },
                  size: 20),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(job.outputName,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    Text(project,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall),
                    Text(
                        [
                          renderQueueStatus(l10n, job),
                          fmtAgo(l10n, job.createdAt),
                        ].join('  ·  '),
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall),
                    if (job.active)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: LinearProgressIndicator(
                            value:
                                job.status == 'running' ? job.progress : null),
                      ),
                    if (job.error.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(job.error,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: cs.error, fontSize: 12)),
                      ),
                    if (uploads.isNotEmpty)
                      YouTubeUploadLine(
                          upload: uploads.first, onReconnect: onReconnect),
                  ]),
            ),
            const SizedBox(width: 4),
            Column(mainAxisSize: MainAxisSize.min, children: [
              if (job.status == 'done') ...[
                if (youTubeConfigured)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.cloud_upload_outlined, size: 20),
                    tooltip: l10n.youTubeUpload,
                    onPressed: () => onUpload(job),
                  ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.download, size: 20),
                  tooltip: l10n.download,
                  onPressed: () => onDownload(job),
                ),
              ],
              if (job.active)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.stop, size: 20),
                  tooltip: l10n.cancel,
                  onPressed: () => onCancel(job),
                ),
            ]),
          ]),
        ),
      ),
    );
  }
}
