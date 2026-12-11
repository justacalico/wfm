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
  final List<ProviderAccount> youTubeAccounts;
  final Object? error;
  const _QueueState({
    this.jobs,
    this.uploads = const [],
    this.youTubeConfigured = false,
    this.youTubeAccounts = const [],
    this.error,
  });
}

class _RenderQueueButtonState extends State<RenderQueueButton> {
  final _link = LayerLink();
  final _state = ValueNotifier(const _QueueState());
  OverlayEntry? _overlay;
  void Function()? _closeSheet;
  Timer? _timer;
  bool _sheetOpen = false;
  bool _disposeStateWhenSheetCloses = false;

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
    if (_sheetOpen) {
      _disposeStateWhenSheetCloses = true;
    } else {
      _state.dispose();
    }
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
        jobs: jobs,
        uploads: uploads,
        youTubeConfigured: configured,
        youTubeAccounts: connection?.accounts ?? const [],
      );
    } catch (e) {
      if (!mounted) return;
      _state.value = _QueueState(error: e);
    }
  }

  void _close() {
    final e = _overlay;
    if (e != null) {
      _overlay = null;
      e.remove();
    }
    final closeSheet = _closeSheet;
    _closeSheet = null;
    closeSheet?.call();
  }

  Widget _panel(bool mobile) => _RenderQueueFlyout(
        state: _state,
        onRefresh: _load,
        onCancel: _cancel,
        onClear: _clear,
        onDownload: _download,
        onUpload: _uploadToYouTube,
        onEditUpload: _editYouTubeUpload,
        onReconnect: _connectYouTube,
        onOpen: _openProject,
        onOpenUpload: _openUpload,
        mobile: mobile,
      );

  void _openSheet() {
    if (_sheetOpen) return;
    _sheetOpen = true;
    void Function()? closeSheet;
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useRootNavigator: true,
        showDragHandle: true,
        builder: (sheetContext) {
          final navigator = Navigator.of(sheetContext);
          closeSheet = () {
            if (navigator.mounted) navigator.pop();
          };
          _closeSheet = closeSheet;
          return SafeArea(child: _panel(true));
        },
      ).whenComplete(() {
        _sheetOpen = false;
        if (identical(_closeSheet, closeSheet)) _closeSheet = null;
        if (_disposeStateWhenSheetCloses) _state.dispose();
      }),
    );
    _load();
  }

  void _toggle() {
    if (MediaQuery.sizeOf(context).width < 720) {
      _openSheet();
      return;
    }
    final wasOpen = _overlay != null;
    _close();
    if (!wasOpen) {
      _overlay = OverlayEntry(
        builder: (_) {
          return Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _close,
                  child: const ColoredBox(color: Color(0x73000000)),
                ),
              ),
              CompositedTransformFollower(
                link: _link,
                targetAnchor: Alignment.topRight,
                followerAnchor: Alignment.bottomLeft,
                offset: const Offset(8, 0),
                child: _panel(false),
              ),
            ],
          );
        },
      );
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
    final uploads = _state.value.uploads;
    final jobs = [
      for (final job in _state.value.jobs ?? const <RenderJob>[])
        if (!_jobActiveWithUploads(job, uploads)) job,
    ];
    _close();
    if (!await confirm(
      context,
      context.l10n.clearQueue,
      context.l10n.clearQueueBody(jobs.length),
    )) {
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
          .where(
            (e) =>
                !e.isDir &&
                (e.name == job.outputName ||
                    e.name.startsWith('${job.outputName}.')),
          )
          .toList();
      if (matches.isEmpty) throw StateError('not found');
      matches.sort((a, b) => b.size.compareTo(a.size));
      await openExternal(
        Api.i.downloadUrl(
          job.projectId,
          'Exports/${matches.first.name}',
          dl: true,
        ),
      );
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<void> _uploadToYouTube(RenderJob job) async {
    _close();
    final upload = await showDialog<YouTubeUpload>(
      context: context,
      builder: (_) => YouTubeUploadDialog(
        initialTitle: job.outputName.replaceFirst(RegExp(r'\.[^.]+$'), ''),
        projectId: job.projectId,
        accounts: _state.value.youTubeAccounts,
        onUpload:
            (title, description, privacy, showOnWfm, accountIds, thumbnail) =>
                dispatchAccountUploads(
          accounts: _state.value.youTubeAccounts,
          accountIds: accountIds,
          uploadYouTube: (accountId) => Api.i.createYouTubeUpload(
            job.id,
            title: title,
            description: description,
            privacy: privacy,
            showOnWfm: showOnWfm,
            accountId: accountId,
            thumbnail: thumbnail,
          ),
        ),
      ),
    );
    if (upload != null) await _load();
  }

  Future<void> _editYouTubeUpload(YouTubeUpload upload) async {
    _close();
    final related = [
      for (final other in _state.value.uploads)
        if (sameUploadedClip(upload, other)) other,
    ];
    final updated = await showDialog<YouTubeUpload>(
      context: context,
      builder: (_) => YouTubeEditDialog(
        upload: upload,
        targets: related,
        accounts: _state.value.youTubeAccounts,
        onSave: (id, title, description, privacy, showOnWfm, thumbnail) =>
            Api.i.updateYouTubeUpload(
          id,
          title: title,
          description: description,
          privacy: privacy,
          showOnWfm: showOnWfm,
          thumbnail: thumbnail,
        ),
      ),
    );
    if (updated != null) await _load();
  }

  Future<void> _connectYouTube() async {
    try {
      await openExternal(Api.i.youTubeConnectUrl());
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<void> _openProject(RenderJob job) =>
      _openProjectId(job.projectId, tab: 1);

  Future<void> _openUpload(YouTubeUpload upload) =>
      _openProjectId(upload.projectId, tab: 0);

  Future<void> _openProjectId(String projectId, {required int tab}) async {
    try {
      final project = await Api.i.project(projectId);
      if (!mounted) return;
      _close();
      context.findAncestorStateOfType<ShellState>()?.openProject(
            project,
            tab: tab,
          );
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
              final jobs = state.jobs;
              final active =
                  jobs == null ? 0 : _activeQueueCount(jobs, state.uploads);
              return ListTile(
                dense: true,
                leading: const Icon(Icons.rocket_launch_outlined, size: 20),
                title: Row(
                  children: [
                    Flexible(
                      child: Text(
                        l10n.renderQueue,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (active > 0) ...[
                      const SizedBox(width: 6),
                      Badge(label: Text('$active')),
                    ],
                  ],
                ),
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

String _uploadFileName(YouTubeUpload upload) =>
    upload.sourcePath.split('/').last;

bool _uploadMatchesJob(YouTubeUpload upload, RenderJob job) {
  if (upload.renderId.isNotEmpty) return upload.renderId == job.id;
  if (upload.projectId != job.projectId) return false;
  final name = _uploadFileName(upload);
  final stem =
      name.contains('.') ? name.substring(0, name.lastIndexOf('.')) : name;
  return job.outputName == name || job.outputName == stem;
}

int _jobActivity(RenderJob job, List<YouTubeUpload> uploads) {
  var activity = math.max(job.createdAt, job.finishedAt);
  for (final upload in uploads) {
    if (_uploadMatchesJob(upload, job)) {
      activity = math.max(activity, _youTubeActivity(upload));
    }
  }
  return activity;
}

bool _jobActiveWithUploads(RenderJob job, List<YouTubeUpload> uploads) =>
    job.active ||
    uploads.any((upload) => upload.active && _uploadMatchesJob(upload, job));

List<RenderJob> sortedQueueJobs(
  List<RenderJob> jobs,
  List<YouTubeUpload> uploads,
) {
  return [...jobs]..sort((a, b) {
      final byActivity = _jobActivity(
        b,
        uploads,
      ).compareTo(_jobActivity(a, uploads));
      if (byActivity != 0) return byActivity;
      final byCreated = b.createdAt.compareTo(a.createdAt);
      if (byCreated != 0) return byCreated;
      return a.id.compareTo(b.id);
    });
}

class _QueueEntry {
  final String id;
  final int activity;
  final RenderJob? job;
  final YouTubeUpload? upload;
  final List<YouTubeUpload> uploads;

  const _QueueEntry({
    required this.id,
    required this.activity,
    this.job,
    this.upload,
    this.uploads = const [],
  });
}

List<_QueueEntry> _queueEntries(
  List<RenderJob> jobs,
  List<YouTubeUpload> uploads,
) {
  final attached = <YouTubeUpload>{};
  final entries = <_QueueEntry>[];
  for (final job in sortedQueueJobs(jobs, uploads)) {
    final related = [
      for (final upload in uploads)
        if (_uploadMatchesJob(upload, job) && !attached.contains(upload))
          upload,
    ];
    attached.addAll(related);
    entries.add(
      _QueueEntry(
        id: job.id,
        activity: _jobActivity(job, uploads),
        job: job,
        uploads: related,
      ),
    );
  }
  for (final upload in uploads) {
    if (!attached.contains(upload) && upload.status != 'published') {
      entries.add(
        _QueueEntry(
          id: upload.id,
          activity: _youTubeActivity(upload),
          upload: upload,
        ),
      );
    }
  }
  entries.sort((a, b) {
    final byActivity = b.activity.compareTo(a.activity);
    if (byActivity != 0) return byActivity;
    return a.id.compareTo(b.id);
  });
  return entries;
}

bool _entryActive(_QueueEntry entry) {
  final job = entry.job;
  if (job != null) return _jobActiveWithUploads(job, entry.uploads);
  return entry.upload?.active ?? false;
}

int _activeQueueCount(List<RenderJob> jobs, List<YouTubeUpload> uploads) =>
    _queueEntries(jobs, uploads).where(_entryActive).length;

class _RenderQueueFlyout extends StatelessWidget {
  final ValueListenable<_QueueState> state;
  final Future<void> Function() onRefresh;
  final void Function(RenderJob) onCancel;
  final VoidCallback onClear;
  final void Function(RenderJob) onDownload;
  final void Function(RenderJob) onUpload;
  final void Function(YouTubeUpload) onEditUpload;
  final VoidCallback onReconnect;
  final void Function(RenderJob) onOpen;
  final void Function(YouTubeUpload) onOpenUpload;
  final bool mobile;

  const _RenderQueueFlyout({
    required this.state,
    required this.onRefresh,
    required this.onCancel,
    required this.onClear,
    required this.onDownload,
    required this.onUpload,
    required this.onEditUpload,
    required this.onReconnect,
    required this.onOpen,
    required this.onOpenUpload,
    required this.mobile,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final size = MediaQuery.sizeOf(context);
    return Material(
      color: cs.surfaceContainerHigh,
      elevation: 0,
      borderRadius: mobile ? null : BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: Container(
        width: mobile ? size.width : math.min(380, size.width - 24),
        constraints: BoxConstraints(
          maxHeight: mobile ? size.height * .72 : 420,
        ),
        decoration: mobile
            ? null
            : BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: cs.outline),
              ),
        child: ValueListenableBuilder<_QueueState>(
          valueListenable: state,
          builder: (context, value, _) {
            final jobs = value.jobs;
            final entries = jobs == null
                ? const <_QueueEntry>[]
                : _queueEntries(jobs, value.uploads);
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.renderQueue,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.clear_all, size: 20),
                        tooltip: l10n.clearQueue,
                        onPressed: jobs?.any(
                                  (job) => !_jobActiveWithUploads(
                                    job,
                                    value.uploads,
                                  ),
                                ) ??
                                false
                            ? onClear
                            : null,
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.refresh, size: 20),
                        tooltip: l10n.refresh,
                        onPressed: onRefresh,
                      ),
                    ],
                  ),
                ),
                if (value.error != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          l10n.renderQueueLoadError,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: onRefresh,
                          child: Text(l10n.retry),
                        ),
                      ],
                    ),
                  )
                else if (jobs == null)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (entries.isEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
                    child: Center(child: Text(l10n.renderQueueEmpty)),
                  )
                else
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                      child: Column(
                        children: [
                          for (final entry in entries)
                            if (entry.job != null)
                              _RenderJobRow(
                                job: entry.job!,
                                onCancel: onCancel,
                                onDownload: onDownload,
                                onUpload: onUpload,
                                onEditUpload: onEditUpload,
                                onReconnect: onReconnect,
                                youTubeConfigured: value.youTubeConfigured,
                                uploads: entry.uploads,
                                onOpen: onOpen,
                              )
                            else
                              _YouTubeUploadRow(
                                upload: entry.upload!,
                                onReconnect: onReconnect,
                                onOpen: onOpenUpload,
                              ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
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

class _YouTubeUploadRow extends StatelessWidget {
  final YouTubeUpload upload;
  final VoidCallback onReconnect;
  final void Function(YouTubeUpload) onOpen;

  const _YouTubeUploadRow({
    required this.upload,
    required this.onReconnect,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => onOpen(upload),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(Icons.smart_display_outlined, size: 20),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _uploadFileName(upload),
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    Text(
                      fmtAgo(l10n, upload.createdAt),
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    YouTubeUploadLine(upload: upload, onReconnect: onReconnect),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RenderJobRow extends StatelessWidget {
  final RenderJob job;
  final void Function(RenderJob) onCancel;
  final void Function(RenderJob) onDownload;
  final void Function(RenderJob) onUpload;
  final void Function(YouTubeUpload) onEditUpload;
  final VoidCallback onReconnect;
  final void Function(RenderJob) onOpen;
  final List<YouTubeUpload> uploads;
  final bool youTubeConfigured;

  const _RenderJobRow({
    required this.job,
    required this.onCancel,
    required this.onDownload,
    required this.onUpload,
    required this.onEditUpload,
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
    final published = firstPublishedYouTubeUpload(uploads);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => onOpen(job),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(
                  switch (job.status) {
                    'done' => Icons.check_circle_outline,
                    'failed' => Icons.error_outline,
                    'canceled' => Icons.cancel_outlined,
                    'queued' => Icons.schedule,
                    _ => Icons.timelapse,
                  },
                  size: 20,
                  color: job.status == 'failed'
                      ? cs.error
                      : job.status == 'done'
                          ? cs.primary
                          : null,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      job.outputName,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    Text(
                      project,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    Text.rich(
                      TextSpan(
                        style: Theme.of(context).textTheme.bodySmall,
                        children: [
                          TextSpan(
                            text: renderQueueStatus(l10n, job),
                            style: job.status == 'failed'
                                ? TextStyle(color: cs.error)
                                : null,
                          ),
                          TextSpan(text: '  ·  ${fmtAgo(l10n, job.createdAt)}'),
                        ],
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (job.status == 'running' || job.status == 'queued')
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: LinearProgressIndicator(
                          value: job.status == 'running' ? job.progress : 0,
                        ),
                      ),
                    if (job.error.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          job.error,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: cs.error, fontSize: 12),
                        ),
                      ),
                    if (uploads.isNotEmpty)
                      YouTubeUploadLine(
                        upload: uploads.first,
                        onReconnect: onReconnect,
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (job.status == 'done') ...[
                    if (youTubeConfigured) ...[
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(
                          Icons.cloud_upload_outlined,
                          size: 20,
                        ),
                        tooltip: l10n.upload,
                        onPressed: () => onUpload(job),
                      ),
                      if (published != null)
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.edit_outlined, size: 20),
                          tooltip: l10n.youTubeEditVideo,
                          onPressed: () => onEditUpload(published),
                        ),
                    ],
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
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
