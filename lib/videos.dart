import 'dart:async';

import 'package:flutter/material.dart';

import 'api.dart';
import 'l10n/app_localizations.dart';
import 'main.dart';
import 'platform.dart';
import 'privacy.dart';
import 'util.dart';
import 'youtube.dart';

class VideosPage extends StatelessWidget {
  const VideosPage({super.key});

  TabBar _tabs(AppLocalizations l10n) => TabBar(
        isScrollable: true,
        tabAlignment: TabAlignment.start,
        tabs: [
          Tab(text: l10n.videosBrowse),
          Tab(text: l10n.videosManage),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tight = MediaQuery.sizeOf(context).width < 720;
    return DefaultTabController(
      length: 2,
      child: Builder(
        builder: (context) => Scaffold(
          appBar: tight
              ? null
              : AppBar(title: Text(l10n.navVideos), bottom: _tabs(l10n)),
          body: Column(
            children: [
              if (tight)
                Material(
                  color: Theme.of(context).colorScheme.surface,
                  child: _tabs(l10n),
                ),
              const Expanded(
                child: TabBarView(
                  children: [VideoBrowseTab(), VideoManageTab()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class VideoBrowseTab extends StatefulWidget {
  const VideoBrowseTab({super.key});

  @override
  State<VideoBrowseTab> createState() => _VideoBrowseTabState();
}

class _VideoBrowseTabState extends State<VideoBrowseTab> {
  static const _pageSize = 50;

  final _search = TextEditingController();
  final _scroll = ScrollController();
  Timer? _debounce;
  List<Video>? _videos;
  String _err = '';
  bool _hasMore = false;
  bool _loadingMore = false;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_loadMoreAtEnd);
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final request = ++_request;
    final search = _search.text.trim();
    try {
      final videos = await Api.i.videos(search: search, limit: _pageSize);
      if (!mounted || request != _request) return;
      setState(() {
        _videos = videos;
        _err = '';
        _hasMore = videos.length == _pageSize;
      });
    } catch (e) {
      if (!mounted || request != _request) return;
      setState(() => _err = '$e');
    }
  }

  void _loadMoreAtEnd() {
    if (_loadingMore || !_hasMore || _videos == null || !_scroll.hasClients) {
      return;
    }
    final position = _scroll.position;
    if (position.pixels >= position.maxScrollExtent - 240) {
      unawaited(_loadMore());
    }
  }

  Future<void> _loadMore() async {
    _loadingMore = true;
    final request = _request;
    final search = _search.text.trim();
    final offset = _videos!.length;
    try {
      final videos = await Api.i.videos(
        search: search,
        offset: offset,
        limit: _pageSize,
      );
      if (!mounted || request != _request) return;
      setState(() {
        _videos!.addAll(videos);
        _hasMore = videos.length == _pageSize;
      });
    } catch (e) {
      if (mounted && request == _request) snack(context, e);
    } finally {
      _loadingMore = false;
    }
  }

  void _searchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), _load);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (_err.isNotEmpty) return errorView(context, _err, _load);
    final videos = _videos;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: TextField(
            controller: _search,
            onChanged: _searchChanged,
            decoration: InputDecoration(
              hintText: l10n.searchVideos,
              prefixIcon: const Icon(Icons.search, size: 20),
              suffixIcon: IconButton(
                icon: const Icon(Icons.refresh, size: 20),
                tooltip: l10n.refresh,
                onPressed: _load,
              ),
              isDense: true,
              border: const OutlineInputBorder(),
            ),
          ),
        ),
        Expanded(
          child: videos == null
              ? const Center(child: CircularProgressIndicator())
              : videos.isEmpty
                  ? Center(
                      child: Text(
                        _search.text.trim().isEmpty
                            ? l10n.noVideos
                            : l10n.noVideosFound,
                      ),
                    )
                  : GridView.builder(
                      controller: _scroll,
                      padding: const EdgeInsets.all(16),
                      gridDelegate:
                          const SliverGridDelegateWithMaxCrossAxisExtent(
                        maxCrossAxisExtent: 360,
                        mainAxisExtent: 266,
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 12,
                      ),
                      itemCount: videos.length,
                      itemBuilder: (context, i) {
                        final video = videos[i];
                        return VideoCard(
                          video: video,
                          onWatch: () => showVideoWatchDialog(
                            context,
                            video,
                            owner: Privacy.person(
                              l10n,
                              video.userId,
                              video.ownerUsername,
                              video.ownerName,
                            ),
                          ),
                        );
                      },
                    ),
        ),
      ],
    );
  }
}

Widget Function(Video video)? videoThumbnailForTesting;

Widget videoThumbnailError(
  BuildContext context,
  Object error,
  StackTrace? stackTrace,
) =>
    const VideoThumbnailFallback();

Widget videoThumbnail(Video video) {
  final test = videoThumbnailForTesting;
  if (test != null) return test(video);
  return Image.network(
    'https://i.ytimg.com/vi/${video.videoId}/hqdefault.jpg',
    fit: BoxFit.cover,
    errorBuilder: videoThumbnailError,
  );
}

class VideoThumbnailFallback extends StatelessWidget {
  const VideoThumbnailFallback({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
        color: Colors.black,
        child: Center(
          child: Icon(
            Icons.smart_display_outlined,
            color: Colors.white70,
            size: 42,
          ),
        ),
      );
}

class VideoCard extends StatelessWidget {
  final Video video;
  final VoidCallback onWatch;
  const VideoCard({super.key, required this.video, required this.onWatch});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final owner = Privacy.person(
      l10n,
      video.userId,
      video.ownerUsername,
      video.ownerName,
    );
    final when = fmtAgo(
      l10n,
      video.finishedAt > 0 ? video.finishedAt : video.createdAt,
    );
    return Card(
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: onWatch,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: ColoredBox(
                color: Colors.black,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    videoThumbnail(video),
                    const Center(
                      child: Icon(
                        Icons.play_circle_fill,
                        color: Colors.white70,
                        size: 48,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    video.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    owner,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  Text(
                    '${video.projectName}  ·  $when',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showVideoWatchDialog(
  BuildContext context,
  YouTubeUpload video, {
  String owner = '',
}) =>
    showDialog(
      context: context,
      builder: (_) => VideoWatchDialog(video: video, owner: owner),
    );

class VideoWatchDialog extends StatelessWidget {
  final YouTubeUpload video;
  final String owner;
  const VideoWatchDialog({super.key, required this.video, this.owner = ''});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final inline = youTubeInlinePlayer(video.videoId);
    return Dialog(
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        video.title,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      tooltip: l10n.close,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
              AspectRatio(
                aspectRatio: 16 / 9,
                child: inline ??
                    ExternalVideoPlayerPrompt(
                      videoId: video.videoId,
                      title: video.title,
                    ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (owner.isNotEmpty)
                      Text(owner, style: Theme.of(context).textTheme.bodySmall),
                    if (video.description.isNotEmpty) ...[
                      if (owner.isNotEmpty) const SizedBox(height: 6),
                      Text(video.description),
                      const SizedBox(height: 6),
                    ],
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: () =>
                            unawaited(openExternal(youTubeVideoUrl(video))),
                        icon: const Icon(Icons.open_in_new, size: 18),
                        label: Text(l10n.openInYouTube),
                      ),
                    ),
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

class ExternalVideoPlayerPrompt extends StatelessWidget {
  final String videoId, title;
  const ExternalVideoPlayerPrompt({
    super.key,
    required this.videoId,
    required this.title,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.smart_display_outlined,
              color: Colors.white70,
              size: 44,
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                l10n.videoPlaybackExternal,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70),
              ),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: () =>
                  unawaited(openYouTubeEmbedWindow(videoId, title)),
              icon: const Icon(Icons.play_arrow),
              label: Text(l10n.watchVideo),
            ),
          ],
        ),
      ),
    );
  }
}

class VideoManageTab extends StatefulWidget {
  const VideoManageTab({super.key});

  @override
  State<VideoManageTab> createState() => _VideoManageTabState();
}

class _VideoManageTabState extends State<VideoManageTab> {
  static const _pageSize = 100;

  final _scroll = ScrollController();
  List<YouTubeUpload>? _uploads;
  String _err = '';
  bool _hasMore = false;
  bool _loadingMore = false;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_loadMoreAtEnd);
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final request = ++_request;
    try {
      final uploads = await Api.i.youTubeUploads(limit: _pageSize);
      if (!mounted || request != _request) return;
      setState(() {
        _uploads = uploads;
        _err = '';
        _hasMore = uploads.length == _pageSize;
      });
    } catch (e) {
      if (!mounted || request != _request) return;
      setState(() => _err = '$e');
    }
  }

  void _loadMoreAtEnd() {
    if (_loadingMore || !_hasMore || _uploads == null || !_scroll.hasClients) {
      return;
    }
    final position = _scroll.position;
    if (position.pixels >= position.maxScrollExtent - 240) {
      unawaited(_loadMore());
    }
  }

  Future<void> _loadMore() async {
    _loadingMore = true;
    final request = _request;
    final offset = _uploads!.length;
    try {
      final uploads = await Api.i.youTubeUploads(
        offset: offset,
        limit: _pageSize,
      );
      if (!mounted || request != _request) return;
      setState(() {
        _uploads!.addAll(uploads);
        _hasMore = uploads.length == _pageSize;
      });
    } catch (e) {
      if (mounted && request == _request) snack(context, e);
    } finally {
      _loadingMore = false;
    }
  }

  Future<void> _edit(YouTubeUpload upload) async {
    final related = [
      for (final other in _uploads ?? const <YouTubeUpload>[])
        if (sameUploadedClip(upload, other)) other,
    ];
    final updated = await showDialog<YouTubeUpload>(
      context: context,
      builder: (_) => YouTubeEditDialog(
        upload: upload,
        targets: related,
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
    if (updated != null) _load();
  }

  Future<void> _setShown(YouTubeUpload upload, bool shown) async {
    try {
      await Api.i.updateYouTubeUpload(
        upload.id,
        title: upload.title,
        description: upload.description,
        privacy: upload.privacy,
        showOnWfm: shown,
      );
      if (!mounted) return;
      snack(context, context.l10n.videoVisibilityUpdated, good: true);
      _load();
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  IconData _icon(String status) => switch (status) {
        'published' => Icons.smart_display_outlined,
        'failed' || 'auth_required' => Icons.error_outline,
        'processing' => Icons.hourglass_top_outlined,
        _ => Icons.cloud_upload_outlined,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (_err.isNotEmpty) return errorView(context, _err, _load);
    final uploads = _uploads;
    if (uploads == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (uploads.isEmpty) return Center(child: Text(l10n.noYourVideos));
    return ListView(
      controller: _scroll,
      padding: const EdgeInsets.all(16),
      children: [
        for (final upload in uploads)
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                ListTile(
                  leading: Icon(_icon(upload.status)),
                  title: Text(
                    upload.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    [
                      youTubeUploadStatusLabel(l10n, upload.status),
                      youTubePrivacyLabel(l10n, upload.privacy),
                      fmtAgo(
                        l10n,
                        upload.finishedAt > 0
                            ? upload.finishedAt
                            : upload.createdAt,
                      ),
                    ].join('  ·  '),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (youTubeVideoLinkAvailable(upload))
                        IconButton(
                          icon: const Icon(Icons.play_circle_outline),
                          tooltip: l10n.watchVideo,
                          onPressed: () =>
                              showVideoWatchDialog(context, upload),
                        ),
                      IconButton(
                        icon: const Icon(Icons.edit_outlined),
                        tooltip: l10n.youTubeEditVideo,
                        onPressed: youTubeVideoLinkAvailable(upload)
                            ? () => _edit(upload)
                            : null,
                      ),
                      if (youTubeVideoLinkAvailable(upload))
                        IconButton(
                          icon: const Icon(Icons.link),
                          tooltip: l10n.youTubeCopyLink,
                          onPressed: () =>
                              copyYouTubeVideoLink(context, upload),
                        ),
                    ],
                  ),
                ),
                if (upload.active)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: LinearProgressIndicator(
                      value: upload.progress == 0 ? null : upload.progress,
                    ),
                  ),
                if (upload.error.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        youTubeUploadErrorLabel(l10n, upload.error),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
                SwitchListTile(
                  value: upload.showOnWfm,
                  title: Text(l10n.showOnWfm),
                  subtitle: Text(
                    upload.privacy == 'private'
                        ? l10n.videoPrivateShareHint
                        : upload.showOnWfm
                            ? l10n.videoShownOnWfm
                            : l10n.videoHiddenOnWfm,
                  ),
                  onChanged: upload.privacy == 'private'
                      ? null
                      : (v) => _setShown(upload, v),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
