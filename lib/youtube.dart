import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'l10n/app_localizations.dart';
import 'main.dart';
import 'platform.dart';
import 'privacy.dart';

class ProviderUploadException implements Exception {
  final String provider;
  ProviderUploadException(this.provider);
}

class DestinationChoice {
  final String id, provider, label, avatarUrl;
  final bool group;
  const DestinationChoice({
    required this.id,
    required this.provider,
    required this.label,
    this.avatarUrl = '',
    this.group = false,
  });
}

Widget providerIcon(String provider, {double size = 18}) {
  return switch (provider) {
    'youtube' || 'youtube_shorts' => Icon(
        Icons.smart_display,
        size: size,
        color: const Color(0xFFFF0000),
      ),
    'tiktok' => Icon(Icons.music_note, size: size),
    'instagram' => Icon(Icons.photo_camera_outlined, size: size),
    _ => Icon(Icons.cloud_outlined, size: size),
  };
}

String providerLabel(AppLocalizations l10n, String provider) =>
    switch (provider) {
      'youtube' => l10n.youTube,
      'youtube_shorts' => l10n.youTubeShorts,
      'tiktok' => l10n.tikTok,
      'instagram' => l10n.instagram,
      _ => provider,
    };

String accountName(
  AppLocalizations l10n,
  ProviderAccount? account,
  String fallbackId,
) {
  if (account != null && account.title.isNotEmpty) return account.title;
  if (account == null && fallbackId.isNotEmpty) return fallbackId;
  final provider = account?.provider ?? 'youtube';
  if (provider == 'youtube' || provider == 'youtube_shorts') {
    return l10n.youTubeUnnamedAccount;
  }
  return l10n.account;
}

List<DestinationChoice> groupedChoices(
  AppLocalizations l10n,
  List<DestinationChoice> items,
) {
  final providers = <String>[];
  for (final item in items) {
    if (!providers.contains(item.provider)) providers.add(item.provider);
  }
  final out = <DestinationChoice>[];
  for (final provider in providers) {
    final group = [
      for (final item in items)
        if (item.provider == provider) item,
    ];
    final many = group.length > 1;
    if (many) {
      out.add(
        DestinationChoice(
          id: 'provider:$provider',
          provider: provider,
          label: providerLabel(l10n, provider),
          group: true,
        ),
      );
    }
    for (final item in group) {
      out.add(
        DestinationChoice(
          id: item.id,
          provider: provider,
          label: many
              ? item.label
              : '${providerLabel(l10n, provider)} · ${item.label}',
          avatarUrl: item.avatarUrl,
        ),
      );
    }
  }
  return out;
}

bool sameUploadedClip(YouTubeUpload current, YouTubeUpload other) =>
    (current.renderId.isNotEmpty && other.renderId == current.renderId) ||
    (current.sourcePath.isNotEmpty &&
        other.projectId == current.projectId &&
        other.sourcePath == current.sourcePath);

List<YouTubeUpload> destinationsFor(
  YouTubeUpload current,
  List<YouTubeUpload> related,
) {
  final rows = related.isEmpty ? [current] : related;
  final byKey = <String, YouTubeUpload>{};
  for (final upload in rows) {
    final key = upload.accountId.isEmpty ? '' : upload.accountId;
    if (!byKey.containsKey(key) || upload.id == current.id) {
      byKey[key] = upload;
    }
  }
  return byKey.values.toList();
}

bool? destinationGroupValue(
  DestinationChoice choice,
  List<DestinationChoice> choices,
  Set<String> selected,
) {
  var total = 0;
  var picked = 0;
  for (final other in choices) {
    if (other.group || other.provider != choice.provider) continue;
    total++;
    if (selected.contains(other.id)) picked++;
  }
  if (picked == 0) return false;
  if (picked == total) return true;
  return null;
}

void toggleDestination(
  Set<String> selected,
  DestinationChoice choice,
  List<DestinationChoice> choices,
) {
  if (choice.group) {
    final ids = [
      for (final other in choices)
        if (!other.group && other.provider == choice.provider) other.id,
    ];
    if (ids.every(selected.contains)) {
      selected.removeAll(ids);
    } else {
      selected.addAll(ids);
    }
    return;
  }
  if (!selected.add(choice.id)) selected.remove(choice.id);
}

String destinationSummary(
  AppLocalizations l10n,
  List<DestinationChoice> choices,
  Set<String> selected,
) {
  final names = [
    for (final choice in choices)
      if (!choice.group && selected.contains(choice.id)) choice.label,
  ];
  if (names.isEmpty) return l10n.chooseDestinations;
  return names.join(', ');
}

Widget destinationMark(DestinationChoice choice) {
  final hide = Privacy.enabled || choice.avatarUrl.isEmpty;
  if (hide) return providerIcon(choice.provider, size: 18);
  return CircleAvatar(
    radius: 12,
    backgroundImage: NetworkImage(choice.avatarUrl),
    onBackgroundImageError: (_, __) {},
  );
}

Future<YouTubeUpload> dispatchAccountUploads({
  required List<ProviderAccount> accounts,
  required List<String> accountIds,
  required Future<YouTubeUpload> Function(String accountId) uploadYouTube,
}) async {
  final ids = accountIds.isEmpty ? const <String>[''] : accountIds;
  YouTubeUpload? last;
  for (final id in ids) {
    var provider = 'youtube';
    for (final account in accounts) {
      if (account.id == id) {
        provider = account.provider.isEmpty ? 'youtube' : account.provider;
        break;
      }
    }
    if (provider == 'youtube' || provider == 'youtube_shorts') {
      last = await uploadYouTube(id);
    } else {
      throw ProviderUploadException(provider);
    }
  }
  return last!;
}

class DestinationField extends StatelessWidget {
  final String label;
  final bool dropdown;
  final List<DestinationChoice> choices;
  final Set<String> selected;
  final ValueChanged<String> onToggle;
  const DestinationField({
    super.key,
    required this.label,
    required this.dropdown,
    required this.choices,
    required this.selected,
    required this.onToggle,
  });

  IconData _box(DestinationChoice choice) {
    final checked = choice.group
        ? destinationGroupValue(choice, choices, selected)
        : selected.contains(choice.id);
    return switch (checked) {
      true => Icons.check_box,
      null => Icons.indeterminate_check_box,
      false => Icons.check_box_outline_blank,
    };
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: streamerModeCtl,
      builder: (context, _, __) {
        final l10n = context.l10n;
        if (!dropdown) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final choice in choices)
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.only(left: choice.group ? 0 : 16),
                  tristate: choice.group,
                  value: choice.group
                      ? destinationGroupValue(choice, choices, selected)
                      : selected.contains(choice.id),
                  secondary: destinationMark(choice),
                  title: Text(choice.label, overflow: TextOverflow.ellipsis),
                  onChanged: (_) => onToggle(choice.id),
                ),
            ],
          );
        }
        return MenuAnchor(
          menuChildren: [
            for (final choice in choices)
              MenuItemButton(
                closeOnActivate: false,
                onPressed: () => onToggle(choice.id),
                leadingIcon: Icon(_box(choice), size: 18),
                child: Row(
                  children: [
                    destinationMark(choice),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        choice.label,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
          ],
          builder: (context, controller, _) => InkWell(
            key: const Key('destinations'),
            onTap: () =>
                controller.isOpen ? controller.close() : controller.open(),
            child: InputDecorator(
              decoration: dec(label),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      destinationSummary(l10n, choices, selected),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const Icon(Icons.arrow_drop_down),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class YouTubeSettingsTile extends StatefulWidget {
  const YouTubeSettingsTile({super.key});

  @override
  State<YouTubeSettingsTile> createState() => _YouTubeSettingsTileState();
}

class _YouTubeSettingsTileState extends State<YouTubeSettingsTile> {
  YouTubeConnection? _conn;
  bool _failed = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      try {
        await Api.i.refreshProviderAccounts('youtube');
      } catch (_) {}
      final conn = await Api.i.youTubeConnection();
      if (mounted) {
        setState(() {
          _conn = conn;
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _conn = null;
          _failed = true;
        });
      }
    }
  }

  Future<void> _connect() async {
    try {
      await openExternal(Api.i.youTubeConnectUrl());
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<void> _disconnect(ProviderAccount account) async {
    setState(() => _busy = true);
    try {
      await Api.i.disconnectProviderAccount(account.provider, account.id);
      await _load();
    } catch (e) {
      if (mounted) snack(context, e);
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _accountAvatar(ProviderAccount account) {
    return ValueListenableBuilder(
      valueListenable: streamerModeCtl,
      builder: (context, _, __) {
        final hide = Privacy.enabled || account.avatarUrl.isEmpty;
        return SizedBox(
          width: 28,
          height: 28,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              CircleAvatar(
                radius: 14,
                backgroundImage: hide ? null : NetworkImage(account.avatarUrl),
                onBackgroundImageError: hide ? null : (_, __) {},
                child: hide ? providerIcon(account.provider, size: 16) : null,
              ),
              if (!hide)
                Positioned(
                  right: -4,
                  bottom: -4,
                  child: providerIcon(account.provider, size: 12),
                ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final conn = _conn;
    if (conn == null) {
      return ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        leading: providerIcon('youtube'),
        title: Text(l10n.youTube),
        subtitle: _failed ? Text(l10n.youTubeLoadError) : null,
        trailing: _failed
            ? IconButton(
                icon: const Icon(Icons.refresh, size: 18),
                tooltip: l10n.retry,
                onPressed: _load,
              )
            : const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
      );
    }
    final subtitle = !conn.configured
        ? l10n.youTubeNotConfigured
        : conn.accounts.length > 1
            ? l10n.youTubeAccountsConnected(conn.accounts.length)
            : conn.connected
                ? (conn.channelTitle.isEmpty
                    ? l10n.youTubeConnected
                    : l10n.youTubeConnectedAs(conn.channelTitle))
                : l10n.youTubeNotConnected;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          leading: providerIcon('youtube'),
          title: Text(l10n.youTube),
          subtitle: Text(subtitle),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.refresh, size: 18),
                tooltip: l10n.refresh,
                onPressed: _busy ? null : _load,
              ),
              if (conn.configured)
                TextButton(
                  onPressed: _busy ? null : _connect,
                  child: Text(
                    conn.connected ? l10n.youTubeAddAccount : l10n.connect,
                  ),
                ),
            ],
          ),
        ),
        for (final account in conn.accounts)
          ListTile(
            dense: true,
            contentPadding: const EdgeInsets.only(left: 32),
            leading: _accountAvatar(account),
            title: Text(
              account.title.isEmpty
                  ? l10n.youTubeUnnamedAccount
                  : account.title,
            ),
            trailing: TextButton(
              onPressed: _busy ? null : () => _disconnect(account),
              child: Text(l10n.youTubeDisconnect),
            ),
          ),
      ],
    );
  }
}

const youTubeThumbnailExtensions = ['png', 'jpg', 'jpeg'];
const youTubeThumbnailMaxBytes = 2 * 1024 * 1024;

bool youTubeThumbnailFile(String path) {
  final ext = path.contains('.') ? path.split('.').last.toLowerCase() : '';
  return youTubeThumbnailExtensions.contains(ext);
}

bool validYouTubeThumbnailBytes(Uint8List bytes) {
  if (bytes.length < 4 || bytes.length > youTubeThumbnailMaxBytes) return false;
  final png = bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4e &&
      bytes[3] == 0x47 &&
      bytes[4] == 0x0d &&
      bytes[5] == 0x0a &&
      bytes[6] == 0x1a &&
      bytes[7] == 0x0a;
  final jpeg = bytes[0] == 0xff && bytes[1] == 0xd8 && bytes[2] == 0xff;
  return png || jpeg;
}

class YouTubeProjectThumbnailPicker extends StatefulWidget {
  final String projectId;
  const YouTubeProjectThumbnailPicker({super.key, required this.projectId});

  @override
  State<YouTubeProjectThumbnailPicker> createState() =>
      _YouTubeProjectThumbnailPickerState();
}

class _YouTubeProjectThumbnailPickerState
    extends State<YouTubeProjectThumbnailPicker> {
  List<FileEntry>? _files;
  String _err = '';
  String _search = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _files = null;
      _err = '';
    });
    try {
      final files = await Api.i.manifest(widget.projectId);
      if (mounted) {
        setState(
          () => _files = [
            for (final e in files)
              if (!e.isDir &&
                  youTubeThumbnailFile(e.path) &&
                  e.size >= 4 &&
                  e.size <= youTubeThumbnailMaxBytes)
                e,
          ],
        );
      }
    } catch (e) {
      if (mounted) setState(() => _err = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final files = _files;
    final needle = _search.trim().toLowerCase();
    final shown = [
      for (final e in files ?? const <FileEntry>[])
        if (needle.isEmpty || e.path.toLowerCase().contains(needle)) e,
    ];
    return AlertDialog(
      title: Text(l10n.youTubeThumbnailPickerTitle),
      content: SizedBox(
        width: 420,
        height: 420,
        child: Column(
          children: [
            TextField(
              decoration: dec(l10n.youTubeThumbnailSearch),
              onChanged: (v) => setState(() => _search = v),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: _err.isNotEmpty
                  ? errorView(context, _err, _load)
                  : files == null
                      ? const Center(child: CircularProgressIndicator())
                      : shown.isEmpty
                          ? Center(child: Text(l10n.youTubeThumbnailEmpty))
                          : ListView.builder(
                              itemCount: shown.length,
                              itemBuilder: (c, i) {
                                final e = shown[i];
                                final dir = e.path.contains('/')
                                    ? e.path
                                        .substring(0, e.path.lastIndexOf('/'))
                                    : '';
                                return ListTile(
                                  dense: true,
                                  leading: const Icon(Icons.image_outlined,
                                      size: 20),
                                  title: Text(e.name,
                                      overflow: TextOverflow.ellipsis),
                                  subtitle: dir.isEmpty
                                      ? null
                                      : Text(dir,
                                          overflow: TextOverflow.ellipsis),
                                  onTap: () => Navigator.of(c).pop(e.path),
                                );
                              },
                            ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
      ],
    );
  }
}

ProviderAccount? accountFor(List<ProviderAccount> accounts, String id) {
  for (final account in accounts) {
    if (account.id == id) return account;
  }
  return null;
}

String providerFor(ProviderAccount? account) {
  final name = account?.provider ?? '';
  return name.isEmpty ? 'youtube' : name;
}

List<DestinationChoice> accountChoices(
  AppLocalizations l10n,
  List<ProviderAccount> accounts,
) =>
    groupedChoices(l10n, [
      for (final account in accounts)
        DestinationChoice(
          id: account.id,
          provider: providerFor(account),
          label: accountName(l10n, account, ''),
          avatarUrl: account.avatarUrl,
        ),
    ]);

List<DestinationChoice> uploadChoices(
  AppLocalizations l10n,
  List<YouTubeUpload> uploads,
  List<ProviderAccount> accounts,
) {
  final items = <DestinationChoice>[];
  for (final upload in uploads) {
    final account = accountFor(accounts, upload.accountId);
    items.add(
      DestinationChoice(
        id: upload.id,
        provider: providerFor(account),
        label: accountName(l10n, account, upload.accountId),
        avatarUrl: account?.avatarUrl ?? '',
      ),
    );
  }
  return groupedChoices(l10n, items);
}

class YouTubeUploadDialog extends StatelessWidget {
  final String initialTitle;
  final String projectId;
  final List<ProviderAccount> accounts;
  final Future<YouTubeUpload> Function(
    String title,
    String description,
    String privacy,
    bool showOnWfm,
    List<String> accountIds,
    YouTubeThumbnailInput? thumbnail,
  ) onUpload;
  const YouTubeUploadDialog({
    super.key,
    required this.initialTitle,
    this.projectId = '',
    this.accounts = const [],
    required this.onUpload,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return YouTubeMetadataDialog(
      heading: l10n.uploadWhere,
      action: l10n.upload,
      success: l10n.uploadStarted,
      initialTitle: initialTitle,
      projectId: projectId,
      accounts: accounts,
      onSubmit: onUpload,
    );
  }
}

class YouTubeEditDialog extends StatelessWidget {
  final YouTubeUpload upload;
  final List<YouTubeUpload> targets;
  final List<ProviderAccount> accounts;
  final Future<YouTubeUpload> Function(
    String uploadId,
    String title,
    String description,
    String privacy,
    bool showOnWfm,
    YouTubeThumbnailInput? thumbnail,
  ) onSave;
  const YouTubeEditDialog({
    super.key,
    required this.upload,
    this.targets = const [],
    this.accounts = const [],
    required this.onSave,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return YouTubeMetadataDialog(
      heading: l10n.youTubeEditVideo,
      action: l10n.save,
      success: l10n.videoUpdated,
      initialTitle: upload.title,
      initialDescription: upload.description,
      initialPrivacy: upload.privacy,
      initialShowOnWfm: upload.showOnWfm,
      initialHasThumbnail: upload.hasThumbnail,
      projectId: upload.projectId,
      accounts: accounts,
      editUploads: destinationsFor(upload, targets),
      onSubmit: (
        title,
        description,
        privacy,
        showOnWfm,
        ids,
        thumbnail,
      ) async {
        YouTubeUpload? last;
        for (final id in ids) {
          last = await onSave(
              id, title, description, privacy, showOnWfm, thumbnail);
        }
        return last!;
      },
    );
  }
}

class YouTubeMetadataDialog extends StatefulWidget {
  final String heading,
      action,
      success,
      initialTitle,
      initialDescription,
      initialPrivacy,
      projectId;
  final bool initialShowOnWfm, initialHasThumbnail;
  final List<ProviderAccount> accounts;
  final List<YouTubeUpload> editUploads;
  final Future<YouTubeUpload> Function(
    String title,
    String description,
    String privacy,
    bool showOnWfm,
    List<String> ids,
    YouTubeThumbnailInput? thumbnail,
  ) onSubmit;
  const YouTubeMetadataDialog({
    super.key,
    required this.heading,
    required this.action,
    required this.success,
    required this.initialTitle,
    this.initialDescription = '',
    this.initialPrivacy = 'private',
    this.initialShowOnWfm = false,
    this.initialHasThumbnail = false,
    this.projectId = '',
    this.accounts = const [],
    this.editUploads = const [],
    required this.onSubmit,
  });

  @override
  State<YouTubeMetadataDialog> createState() => _YouTubeMetadataDialogState();
}

class _YouTubeMetadataDialogState extends State<YouTubeMetadataDialog> {
  late final TextEditingController _titleCtl;
  late final TextEditingController _descriptionCtl;
  late String _privacy;
  late bool _showOnWfm;
  final _selected = <String>{};
  YouTubeThumbnailInput? _thumbnail;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _titleCtl = TextEditingController(text: widget.initialTitle);
    _descriptionCtl = TextEditingController(text: widget.initialDescription);
    _privacy = widget.initialPrivacy;
    _showOnWfm = widget.initialShowOnWfm;
    if (widget.editUploads.isNotEmpty) {
      for (final upload in widget.editUploads) {
        _selected.add(upload.id);
      }
    } else if (widget.accounts.length == 1) {
      _selected.add(widget.accounts.first.id);
    }
  }

  @override
  void dispose() {
    _titleCtl.dispose();
    _descriptionCtl.dispose();
    super.dispose();
  }

  Future<void> _pickLocalThumbnail() async {
    final l10n = context.l10n;
    try {
      final files = await pickFiles(exts: youTubeThumbnailExtensions);
      if (files.isEmpty || !mounted) return;
      final picked = files.first;
      final bytes = await pickedFileBytes(picked);
      if (!mounted) return;
      if (!validYouTubeThumbnailBytes(bytes)) {
        snack(context, l10n.youTubeThumbnailInvalid);
        return;
      }
      setState(
        () => _thumbnail = YouTubeThumbnailInput.local(picked.name, bytes),
      );
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<void> _pickProjectThumbnail() async {
    if (widget.projectId.isEmpty) return;
    final path = await showDialog<String>(
      context: context,
      builder: (_) =>
          YouTubeProjectThumbnailPicker(projectId: widget.projectId),
    );
    if (path != null && mounted) {
      setState(() => _thumbnail = YouTubeThumbnailInput.project(path));
    }
  }

  String _thumbnailLabel(AppLocalizations l10n) {
    final selected = _thumbnail;
    if (selected != null) {
      return selected.projectPath.isNotEmpty
          ? selected.projectPath
          : selected.name;
    }
    return widget.initialHasThumbnail
        ? l10n.youTubeThumbnailCurrent
        : l10n.youTubeThumbnailNone;
  }

  List<DestinationChoice> _choices(AppLocalizations l10n) {
    if (widget.editUploads.isNotEmpty) {
      return uploadChoices(l10n, widget.editUploads, widget.accounts);
    }
    return accountChoices(l10n, widget.accounts);
  }

  Future<void> _submit() async {
    final l10n = context.l10n;
    if (_titleCtl.text.trim().isEmpty) {
      snack(context, l10n.youTubeTitleRequired);
      return;
    }
    final editing = widget.editUploads.isNotEmpty;
    if ((editing || widget.accounts.isNotEmpty) && _selected.isEmpty) {
      snack(context, l10n.chooseDestinations);
      return;
    }
    final ids = editing || widget.accounts.isNotEmpty
        ? _selected.toList()
        : const <String>[''];
    setState(() => _busy = true);
    try {
      final upload = await widget.onSubmit(
        _titleCtl.text.trim(),
        _descriptionCtl.text.trim(),
        _privacy,
        _showOnWfm,
        ids,
        _thumbnail,
      );
      if (mounted) {
        Navigator.of(context).pop(upload);
        snack(context, widget.success, good: true);
      }
    } on ProviderUploadException catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        snack(context, l10n.providerNotReady(providerLabel(l10n, e.provider)));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        snack(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      scrollable: true,
      title: Text(widget.heading),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.editUploads.isNotEmpty || widget.accounts.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: DestinationField(
                  label: widget.editUploads.isNotEmpty
                      ? l10n.uploadedTo
                      : l10n.uploadWhere,
                  dropdown: widget.editUploads.isNotEmpty,
                  choices: _choices(
                    l10n,
                  ),
                  selected: _selected,
                  onToggle: (id) {
                    final choices = _choices(l10n);
                    for (final choice in choices) {
                      if (choice.id == id) {
                        setState(() =>
                            toggleDestination(_selected, choice, choices));
                        break;
                      }
                    }
                  },
                ),
              ),
            TextField(
              controller: _titleCtl,
              autofocus: true,
              maxLength: 100,
              decoration: dec(l10n.youTubeTitle),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _descriptionCtl,
              maxLength: 5000,
              minLines: 3,
              maxLines: 5,
              decoration: dec(l10n.youTubeDescription),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: _privacy,
              decoration: dec(l10n.youTubePrivacy),
              items: [
                DropdownMenuItem(
                  value: 'private',
                  child: Text(l10n.youTubePrivacyPrivate),
                ),
                DropdownMenuItem(
                  value: 'unlisted',
                  child: Text(l10n.youTubePrivacyUnlisted),
                ),
                DropdownMenuItem(
                  value: 'public',
                  child: Text(l10n.youTubePrivacyPublic),
                ),
              ],
              onChanged: _busy
                  ? null
                  : (v) {
                      if (v != null) {
                        setState(() {
                          _privacy = v;
                          if (v == 'private') _showOnWfm = false;
                        });
                      }
                    },
            ),
            const SizedBox(height: 8),
            InputDecorator(
              decoration: dec(l10n.youTubeThumbnail),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.image_outlined, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _thumbnailLabel(l10n),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 8,
                    children: [
                      TextButton.icon(
                        onPressed: _busy ? null : _pickLocalThumbnail,
                        icon: const Icon(Icons.upload_file, size: 17),
                        label: Text(l10n.youTubeThumbnailLocal),
                      ),
                      if (widget.projectId.isNotEmpty)
                        TextButton.icon(
                          onPressed: _busy ? null : _pickProjectThumbnail,
                          icon: const Icon(Icons.folder_outlined, size: 17),
                          label: Text(l10n.youTubeThumbnailProject),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            if (Api.i.videosEnabled.value)
              CheckboxListTile(
                value: _showOnWfm,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(l10n.showOnWfm),
                subtitle: Text(l10n.showOnWfmHint),
                onChanged: _busy
                    ? null
                    : (v) => setState(() {
                          _showOnWfm = v ?? false;
                          if (_showOnWfm && _privacy == 'private') {
                            _privacy = 'unlisted';
                          }
                        }),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: Text(widget.action),
        ),
      ],
    );
  }
}

String youTubePrivacyLabel(AppLocalizations l10n, String privacy) =>
    switch (privacy) {
      'unlisted' => l10n.youTubePrivacyUnlisted,
      'public' => l10n.youTubePrivacyPublic,
      _ => l10n.youTubePrivacyPrivate,
    };

String youTubeUploadStatusLabel(AppLocalizations l10n, String status) =>
    switch (status) {
      'queued' => l10n.youTubeStatusQueued,
      'uploading' => l10n.youTubeStatusUploading,
      'processing' => l10n.youTubeStatusProcessing,
      'published' => l10n.youTubeStatusPublished,
      'failed' => l10n.youTubeStatusFailed,
      'auth_required' => l10n.youTubeStatusFailed,
      _ => status,
    };

String youTubeUploadErrorLabel(AppLocalizations l10n, String error) =>
    switch (error) {
      'auth_required' => l10n.youTubeErrorAuth,
      'quota_exceeded' => l10n.youTubeErrorQuota,
      'invalid_metadata' => l10n.youTubeErrorMetadata,
      'network_error' => l10n.youTubeErrorNetwork,
      'export_missing' => l10n.youTubeErrorExport,
      'unsupported_file_type' => l10n.youTubeErrorUnsupported,
      'invalid_thumbnail' => l10n.youTubeErrorThumbnail,
      'youtube_api' => l10n.youTubeErrorApi,
      _ => error,
    };

bool youTubeVideoLinkAvailable(YouTubeUpload upload) =>
    upload.status == 'published' && upload.videoId.isNotEmpty;

String youTubeVideoUrl(YouTubeUpload upload) =>
    'https://youtu.be/${upload.videoId}';

YouTubeUpload? firstPublishedYouTubeUpload(Iterable<YouTubeUpload> uploads) {
  for (final upload in uploads) {
    if (youTubeVideoLinkAvailable(upload)) return upload;
  }
  return null;
}

void copyYouTubeVideoLink(BuildContext context, YouTubeUpload upload) {
  Clipboard.setData(ClipboardData(text: youTubeVideoUrl(upload)));
  snack(context, context.l10n.copied, good: true);
}

class YouTubeUploadLine extends StatelessWidget {
  final YouTubeUpload upload;
  final VoidCallback? onReconnect;
  const YouTubeUploadLine({super.key, required this.upload, this.onReconnect});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final failed = upload.status == 'failed' || upload.needsReconnect;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                switch (upload.status) {
                  'published' => Icons.check_circle_outline,
                  'failed' || 'auth_required' => Icons.error_outline,
                  'processing' => Icons.hourglass_top_outlined,
                  _ => Icons.cloud_upload_outlined,
                },
                size: 14,
                color: failed ? cs.error : cs.primary,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  '${upload.title}  ·  ${youTubeUploadStatusLabel(l10n, upload.status)}',
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              if (youTubeVideoLinkAvailable(upload))
                IconButton(
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 28,
                    height: 28,
                  ),
                  icon: const Icon(Icons.link, size: 15),
                  tooltip: l10n.youTubeCopyLink,
                  onPressed: () => copyYouTubeVideoLink(context, upload),
                ),
            ],
          ),
          if (upload.active)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: LinearProgressIndicator(
                value: upload.progress == 0 ? null : upload.progress,
              ),
            ),
          if (upload.error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                youTubeUploadErrorLabel(l10n, upload.error),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: cs.error, fontSize: 12),
              ),
            ),
          if (upload.needsReconnect && onReconnect != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: onReconnect,
                child: Text(l10n.youTubeReconnect),
              ),
            ),
        ],
      ),
    );
  }
}
