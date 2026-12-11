import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'l10n/app_localizations.dart';
import 'main.dart';
import 'platform.dart';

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

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final conn = _conn;
    if (conn == null) {
      return ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.smart_display_outlined, size: 18),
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
          leading: const Icon(Icons.smart_display_outlined, size: 18),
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

class YouTubeUploadDialog extends StatelessWidget {
  final String initialTitle;
  final String projectId;
  final List<ProviderAccount> accounts;
  final Future<YouTubeUpload> Function(
    String title,
    String description,
    String privacy,
    bool showOnWfm,
    String accountId,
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
      heading: l10n.youTubeUpload,
      action: l10n.upload,
      success: l10n.youTubeUploadStarted,
      initialTitle: initialTitle,
      projectId: projectId,
      accounts: accounts,
      onSubmit: onUpload,
    );
  }
}

class YouTubeEditDialog extends StatelessWidget {
  final YouTubeUpload upload;
  final Future<YouTubeUpload> Function(
    String title,
    String description,
    String privacy,
    bool showOnWfm,
    YouTubeThumbnailInput? thumbnail,
  ) onSave;
  const YouTubeEditDialog({
    super.key,
    required this.upload,
    required this.onSave,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return YouTubeMetadataDialog(
      heading: l10n.youTubeEditVideo,
      action: l10n.save,
      success: l10n.youTubeVideoUpdated,
      initialTitle: upload.title,
      initialDescription: upload.description,
      initialPrivacy: upload.privacy,
      initialShowOnWfm: upload.showOnWfm,
      initialHasThumbnail: upload.hasThumbnail,
      projectId: upload.projectId,
      onSubmit: (
        title,
        description,
        privacy,
        showOnWfm,
        accountId,
        thumbnail,
      ) =>
          onSave(title, description, privacy, showOnWfm, thumbnail),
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
  final Future<YouTubeUpload> Function(
    String title,
    String description,
    String privacy,
    bool showOnWfm,
    String accountId,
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
  late String _accountId;
  YouTubeThumbnailInput? _thumbnail;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _titleCtl = TextEditingController(text: widget.initialTitle);
    _descriptionCtl = TextEditingController(text: widget.initialDescription);
    _privacy = widget.initialPrivacy;
    _showOnWfm = widget.initialShowOnWfm;
    _accountId = widget.accounts.isEmpty ? '' : widget.accounts.first.id;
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

  Future<void> _submit() async {
    final l10n = context.l10n;
    if (_titleCtl.text.trim().isEmpty) {
      snack(context, l10n.youTubeTitleRequired);
      return;
    }
    setState(() => _busy = true);
    try {
      final upload = await widget.onSubmit(
        _titleCtl.text.trim(),
        _descriptionCtl.text.trim(),
        _privacy,
        _showOnWfm,
        _accountId,
        _thumbnail,
      );
      if (mounted) {
        Navigator.of(context).pop(upload);
        snack(context, widget.success, good: true);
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
            if (widget.accounts.length > 1)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: DropdownButtonFormField<String>(
                  initialValue: _accountId,
                  decoration: dec(l10n.youTubeAccount),
                  items: [
                    for (final account in widget.accounts)
                      DropdownMenuItem(
                        value: account.id,
                        child: Text(
                          account.title.isEmpty
                              ? l10n.youTubeUnnamedAccount
                              : account.title,
                        ),
                      ),
                  ],
                  onChanged: _busy
                      ? null
                      : (v) {
                          if (v != null) setState(() => _accountId = v);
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
