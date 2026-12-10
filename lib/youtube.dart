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

class YouTubeUploadDialog extends StatelessWidget {
  final String initialTitle;
  final List<ProviderAccount> accounts;
  final Future<YouTubeUpload> Function(
    String title,
    String description,
    String privacy,
    bool showOnWfm,
    String accountId,
  ) onUpload;
  const YouTubeUploadDialog({
    super.key,
    required this.initialTitle,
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
      onSubmit: (title, description, privacy, showOnWfm, accountId) =>
          onSave(title, description, privacy, showOnWfm),
    );
  }
}

class YouTubeMetadataDialog extends StatefulWidget {
  final String heading,
      action,
      success,
      initialTitle,
      initialDescription,
      initialPrivacy;
  final bool initialShowOnWfm;
  final List<ProviderAccount> accounts;
  final Future<YouTubeUpload> Function(
    String title,
    String description,
    String privacy,
    bool showOnWfm,
    String accountId,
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
