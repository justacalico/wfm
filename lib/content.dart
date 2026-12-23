import 'dart:async';

import 'package:flutter/material.dart';

import 'api.dart';
import 'l10n/app_localizations.dart';
import 'main.dart';
import 'platform.dart';
import 'util.dart';
import 'videos.dart';
import 'youtube.dart';

String contentClipKey(YouTubeUpload upload) {
  if (upload.renderId.isNotEmpty) return 'render:${upload.renderId}';
  if (upload.projectId.isNotEmpty && upload.sourcePath.isNotEmpty) {
    return 'file:${upload.projectId}:${upload.sourcePath}';
  }
  return 'item:${upload.id}';
}

bool sameContentClip(YouTubeUpload a, YouTubeUpload b) {
  if (a.id == b.id) return true;
  if (a.parentId.isNotEmpty && a.parentId == b.id) return true;
  if (b.parentId.isNotEmpty && b.parentId == a.id) return true;
  if (a.parentId.isNotEmpty && a.parentId == b.parentId) return true;
  return contentClipKey(a) == contentClipKey(b);
}

int contentActivity(YouTubeUpload upload) {
  var activity = upload.createdAt;
  if (upload.updatedAt > activity) activity = upload.updatedAt;
  if (upload.finishedAt > activity) activity = upload.finishedAt;
  return activity;
}

class ContentRow {
  final ContentItem item;
  final int depth;
  const ContentRow(this.item, this.depth);
}

List<ContentRow> contentRows(List<ContentItem> items) {
  final groups = <String, List<ContentItem>>{};
  for (final item in items) {
    groups.putIfAbsent(contentClipKey(item), () => []).add(item);
  }
  final rows = <ContentRow>[];
  final orderedGroups = groups.values.toList();
  int groupActivity(List<ContentItem> group) {
    var activity = 0;
    for (final item in group) {
      if (contentActivity(item) > activity) activity = contentActivity(item);
    }
    return activity;
  }

  orderedGroups.sort((a, b) {
    final byActivity = groupActivity(b).compareTo(groupActivity(a));
    if (byActivity != 0) return byActivity;
    return contentClipKey(a.first).compareTo(contentClipKey(b.first));
  });
  for (final group in orderedGroups) {
    group.sort((a, b) {
      final byCreated = a.createdAt.compareTo(b.createdAt);
      if (byCreated != 0) return byCreated;
      return a.id.compareTo(b.id);
    });
    rows.add(ContentRow(group.first, 0));
    for (final item in group.skip(1)) {
      rows.add(ContentRow(item, 1));
    }
  }
  return rows;
}

List<ContentItem> filteredContent(
  List<ContentItem> items,
  Set<String> providers,
  Set<String> accounts,
) =>
    [
      for (final item in items)
        if ((providers.isEmpty || providers.contains(item.provider)) &&
            (accounts.isEmpty || accounts.contains(item.accountId)))
          item,
    ];

class ContentFilterMenu extends StatelessWidget {
  final String label, allLabel;
  final List<DestinationChoice> choices;
  final Set<String> selected;
  final ValueChanged<String> onToggle;
  const ContentFilterMenu({
    super.key,
    required this.label,
    required this.allLabel,
    required this.choices,
    required this.selected,
    required this.onToggle,
  });

  String _summary() {
    final names = [
      for (final choice in choices)
        if (selected.contains(choice.id)) choice.label,
    ];
    return names.isEmpty ? allLabel : names.join(', ');
  }

  @override
  Widget build(BuildContext context) {
    return MenuAnchor(
      menuChildren: [
        for (final choice in choices)
          MenuItemButton(
            closeOnActivate: false,
            onPressed: () => onToggle(choice.id),
            leadingIcon: Icon(
              selected.contains(choice.id)
                  ? Icons.check_box
                  : Icons.check_box_outline_blank,
              size: 18,
            ),
            child: Row(
              children: [
                destinationMark(choice),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(choice.label, overflow: TextOverflow.ellipsis),
                ),
              ],
            ),
          ),
      ],
      builder: (context, controller, _) => InkWell(
        onTap: () => controller.isOpen ? controller.close() : controller.open(),
        child: InputDecorator(
          decoration: dec(label),
          child: Row(
            children: [
              Expanded(
                child: Text(_summary(), overflow: TextOverflow.ellipsis),
              ),
              const Icon(Icons.arrow_drop_down),
            ],
          ),
        ),
      ),
    );
  }
}

class ContentPage extends StatefulWidget {
  const ContentPage({super.key});

  @override
  State<ContentPage> createState() => _ContentPageState();
}

class _ContentPageState extends State<ContentPage> {
  ContentData? _content;
  String _err = '';
  bool _syncing = false;
  final _providerFilter = <String>{};
  final _accountFilter = <String>{};

  @override
  void initState() {
    super.initState();
    _load(sync: true);
  }

  Future<void> _load({bool sync = false}) async {
    if (sync && mounted) setState(() => _syncing = true);
    try {
      ContentData content;
      if (sync) {
        try {
          content = await Api.i.syncContent();
        } catch (e) {
          content = await Api.i.content();
          if (mounted) snack(context, e);
        }
      } else {
        content = await Api.i.content();
      }
      if (!mounted) return;
      setState(() {
        _content = content;
        _err = '';
        final accountIds = {for (final account in content.accounts) account.id};
        _accountFilter.removeWhere((id) => !accountIds.contains(id));
        final providerIds = _providerIds(content);
        _providerFilter.removeWhere((id) => !providerIds.contains(id));
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _err = '$e');
    } finally {
      if (sync && mounted) setState(() => _syncing = false);
    }
  }

  Set<String> _providerIds(ContentData content) {
    final ids = <String>{
      for (final provider in content.providers) provider.id,
      for (final account in content.accounts) account.provider,
      for (final item in content.items) item.provider,
    };
    ids.remove('');
    return ids;
  }

  List<DestinationChoice> _providerChoices(AppLocalizations l10n) {
    final content = _content;
    if (content == null) return const [];
    return [
      for (final provider in _providerIds(content))
        DestinationChoice(
          id: provider,
          provider: provider,
          label: providerLabel(l10n, provider),
        ),
    ];
  }

  List<DestinationChoice> _accountChoices(AppLocalizations l10n) {
    final accounts = [
      for (final account in _content?.accounts ?? const <ProviderAccount>[])
        if (_providerFilter.isEmpty ||
            _providerFilter.contains(account.provider))
          account,
    ];
    return [
      for (final account in accounts)
        DestinationChoice(
          id: account.id,
          provider: providerFor(account),
          label:
              '${providerLabel(l10n, providerFor(account))} · ${accountName(l10n, account, '')}',
          avatarUrl: account.avatarUrl,
        ),
    ];
  }

  void _toggleProvider(String id) {
    setState(() {
      if (!_providerFilter.add(id)) _providerFilter.remove(id);
      if (_providerFilter.isNotEmpty) {
        final accounts = _content?.accounts ?? const <ProviderAccount>[];
        _accountFilter.removeWhere((id) {
          final account = accountFor(accounts, id);
          return account != null && !_providerFilter.contains(account.provider);
        });
      }
    });
  }

  void _toggleAccount(String id) {
    setState(() {
      if (!_accountFilter.add(id)) _accountFilter.remove(id);
    });
  }

  List<ContentItem> _clipItems(ContentItem item) => [
        for (final other in _content?.items ?? const <ContentItem>[])
          if (sameContentClip(item, other)) other,
      ];

  List<ProviderAccount> _reuploadTargets(ContentItem item) {
    final content = _content;
    if (content == null ||
        item.external ||
        item.sourcePath.isEmpty ||
        item.projectId.isEmpty) {
      return const [];
    }
    final configured = {
      for (final provider in content.providers)
        if (provider.configured) provider.id,
    };
    if (configured.length < 2 || content.accounts.length < 2) return const [];
    final used = {for (final other in _clipItems(item)) other.accountId};
    return [
      for (final account in content.accounts)
        if (!used.contains(account.id)) account,
    ];
  }

  String _reuploadParent(ContentItem item) {
    if (item.parentId.isNotEmpty) return item.parentId;
    final clip = _clipItems(item);
    if (clip.isEmpty) return item.id;
    clip.sort((a, b) {
      final byCreated = a.createdAt.compareTo(b.createdAt);
      if (byCreated != 0) return byCreated;
      return a.id.compareTo(b.id);
    });
    return clip.first.id;
  }

  Future<void> _reupload(ContentItem item) async {
    final targets = _reuploadTargets(item);
    if (targets.isEmpty) return;
    final parentId = _reuploadParent(item);
    final accounts = _content?.accounts ?? const <ProviderAccount>[];
    final upload = await showDialog<YouTubeUpload>(
      context: context,
      builder: (_) => YouTubeMetadataDialog(
        heading: context.l10n.reuploadVideo,
        action: context.l10n.reupload,
        success: context.l10n.uploadStarted,
        initialTitle: item.title,
        initialDescription: item.description,
        initialPrivacy: item.privacy,
        initialShowOnWfm: item.showOnWfm,
        initialHasThumbnail: item.hasThumbnail,
        projectId: item.projectId,
        accounts: targets,
        onSubmit:
            (title, description, privacy, showOnWfm, ids, thumbnail) async {
          YouTubeUpload? last;
          for (final id in ids) {
            final account = accountFor(accounts, id);
            final provider = providerFor(account);
            if (provider != 'youtube' && provider != 'youtube_shorts') {
              throw ProviderUploadException(provider);
            }
            if (item.renderId.isNotEmpty) {
              last = await Api.i.createYouTubeUpload(
                item.renderId,
                title: title,
                description: description,
                privacy: privacy,
                showOnWfm: showOnWfm,
                accountId: id,
                parentId: parentId,
                thumbnail: thumbnail,
              );
            } else {
              last = await Api.i.createYouTubeFileUpload(
                item.projectId,
                item.sourcePath,
                title: title,
                description: description,
                privacy: privacy,
                showOnWfm: showOnWfm,
                accountId: id,
                parentId: parentId,
                thumbnail: thumbnail,
              );
            }
          }
          return last!;
        },
      ),
    );
    if (upload != null) await _load();
  }

  Future<void> _edit(ContentItem item) async {
    if (item.provider != 'youtube' && item.provider != 'youtube_shorts') {
      snack(
        context,
        context.l10n
            .providerNotReady(providerLabel(context.l10n, item.provider)),
      );
      return;
    }
    final updated = await showDialog<YouTubeUpload>(
      context: context,
      builder: (_) => YouTubeEditDialog(
        upload: item,
        targets: _clipItems(item),
        accounts: _content?.accounts ?? const [],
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

  Future<void> _setShown(ContentItem item, bool shown) async {
    if (item.provider != 'youtube' && item.provider != 'youtube_shorts') {
      snack(
        context,
        context.l10n
            .providerNotReady(providerLabel(context.l10n, item.provider)),
      );
      return;
    }
    try {
      await Api.i.updateYouTubeUpload(
        item.id,
        title: item.title,
        description: item.description,
        privacy: item.privacy,
        showOnWfm: shown,
      );
      if (!mounted) return;
      snack(context, context.l10n.videoVisibilityUpdated, good: true);
      await _load();
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Widget _filters(AppLocalizations l10n) {
    final width = MediaQuery.sizeOf(context).width;
    final filterWidth = width < 560 ? width - 32 : 250.0;
    return SizedBox(
      width: double.infinity,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: filterWidth,
              child: ContentFilterMenu(
                label: l10n.contentProvider,
                allLabel: l10n.contentAllProviders,
                choices: _providerChoices(l10n),
                selected: _providerFilter,
                onToggle: _toggleProvider,
              ),
            ),
            SizedBox(
              width: filterWidth,
              child: ContentFilterMenu(
                label: l10n.account,
                allLabel: l10n.contentAllAccounts,
                choices: _accountChoices(l10n),
                selected: _accountFilter,
                onToggle: _toggleAccount,
              ),
            ),
            IconButton(
              icon: const Icon(Icons.refresh, size: 20),
              tooltip: l10n.refresh,
              onPressed: _syncing ? null : () => unawaited(_load(sync: true)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body(AppLocalizations l10n) {
    if (_err.isNotEmpty) {
      return errorView(context, _err, () => _load(sync: true));
    }
    final content = _content;
    if (content == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final items =
        filteredContent(content.items, _providerFilter, _accountFilter);
    if (items.isEmpty) {
      final filtering = _providerFilter.isNotEmpty || _accountFilter.isNotEmpty;
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.video_library_outlined, size: 34),
              const SizedBox(height: 10),
              Text(
                filtering ? l10n.contentNoMatches : l10n.contentEmpty,
                textAlign: TextAlign.center,
              ),
              if (!filtering) ...[
                const SizedBox(height: 6),
                Text(
                  l10n.contentEmptyHint,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ],
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      children: [
        for (final row in contentRows(items))
          ContentTile(
            row: row,
            canReupload: _reuploadTargets(row.item).isNotEmpty,
            onView: row.item.platformUrl.isEmpty
                ? null
                : () => unawaited(openExternal(row.item.platformUrl)),
            onReupload: () => unawaited(_reupload(row.item)),
            onEdit: youTubeVideoLinkAvailable(row.item)
                ? () => unawaited(_edit(row.item))
                : null,
            onShown: (v) => unawaited(_setShown(row.item, v)),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tight = MediaQuery.sizeOf(context).width < 720;
    return Scaffold(
      appBar: tight ? null : AppBar(title: Text(l10n.navPublishing)),
      body: Column(
        children: [
          _filters(l10n),
          if (_syncing) const LinearProgressIndicator(minHeight: 2),
          Expanded(child: _body(l10n)),
        ],
      ),
    );
  }
}

class ContentTile extends StatelessWidget {
  final ContentRow row;
  final bool canReupload;
  final VoidCallback? onView;
  final VoidCallback onReupload;
  final VoidCallback? onEdit;
  final ValueChanged<bool> onShown;
  const ContentTile({
    super.key,
    required this.row,
    required this.canReupload,
    required this.onView,
    required this.onReupload,
    required this.onEdit,
    required this.onShown,
  });

  Widget _thumbnail() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: 112,
        height: 63,
        child: ColoredBox(
          color: Colors.black,
          child: videoThumbnail(row.item),
        ),
      ),
    );
  }

  Widget _actions(BuildContext context) {
    final l10n = context.l10n;
    final item = row.item;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.open_in_new, size: 20),
          tooltip: l10n.viewOnPlatform,
          onPressed: onView,
        ),
        if (canReupload)
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.file_upload_outlined, size: 20),
            tooltip: l10n.reupload,
            onPressed: onReupload,
          ),
        Tooltip(
          message: l10n.showOnWfm,
          child: Switch(
            value: item.showOnWfm,
            onChanged: item.privacy == 'private' ? null : onShown,
          ),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.edit_outlined, size: 20),
          tooltip: l10n.youTubeEditVideo,
          onPressed: onEdit,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final item = row.item;
    final status = youTubeUploadStatusLabel(l10n, item.status);
    final privacy = youTubePrivacyLabel(l10n, item.privacy);
    final when = fmtAgo(
      l10n,
      item.finishedAt > 0 ? item.finishedAt : item.createdAt,
    );
    final details = [
      item.accountTitle.isEmpty ? l10n.account : item.accountTitle,
      status,
      privacy,
      when,
      if (item.external) l10n.contentExternal,
    ].join('  ·  ');
    return Padding(
      padding: EdgeInsets.only(left: row.depth * 36, bottom: 8),
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: LayoutBuilder(
          builder: (context, box) {
            final narrow = box.maxWidth < 560;
            final info = Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    details,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  if (item.active)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: LinearProgressIndicator(
                        value: item.progress == 0 ? null : item.progress,
                        minHeight: 3,
                      ),
                    ),
                  if (item.error.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        youTubeUploadErrorLabel(l10n, item.error),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                          fontSize: 12,
                        ),
                      ),
                    ),
                ],
              ),
            );
            return Padding(
              padding: const EdgeInsets.all(10),
              child: narrow
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _thumbnail(),
                            const SizedBox(width: 12),
                            info,
                          ],
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: _actions(context),
                        ),
                      ],
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        _thumbnail(),
                        const SizedBox(width: 12),
                        info,
                        const SizedBox(width: 8),
                        _actions(context),
                      ],
                    ),
            );
          },
        ),
      ),
    );
  }
}
