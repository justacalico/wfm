import 'package:flutter/material.dart';
import 'api.dart';
import 'main.dart';
import 'platform.dart';

class DownloadsPage extends StatefulWidget {
  const DownloadsPage({super.key});
  @override
  State<DownloadsPage> createState() => _DownloadsPageState();
}

/// "wfm-desktop-0.54.1-linux-x86_64.tar.gz" -> "x64 · .tar.gz"
String _buildLabel(String os, String name) {
  final m = RegExp('-$os-([^.]+)(\\..*)?\$').firstMatch(name);
  if (m == null) return name;
  final arch = switch (m.group(1)) {
    'x86_64' || 'x64' || 'amd64' => 'x64',
    'aarch64' || 'arm64' => 'Arm64',
    'armv7' || 'arm32' => 'Arm32',
    final a => a ?? '',
  };
  final ext = m.group(2) ?? '';
  return ext.isEmpty ? arch : '$arch · $ext';
}

class _DownloadsPageState extends State<DownloadsPage> {
  ReleaseAssets? _rel;
  String _err = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Api.i.downloads();
      if (mounted) {
        setState(() {
          _rel = r;
          _err = '';
        });
      }
    } catch (e) {
      if (mounted) setState(() => _err = '$e');
    }
  }

  Future<void> _open(String url) async {
    try {
      await openExternal(url);
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Widget _card(BuildContext context, String title, IconData icon,
      List<(String, String)> builds) {
    final l10n = context.l10n;
    final rec = builds.isEmpty
        ? null
        : builds.firstWhere((b) => b.$1.startsWith('x64'),
            orElse: () => builds.first);
    return SizedBox(
      width: 300,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(icon, size: 32),
              const SizedBox(width: 12),
              Text(title, style: Theme.of(context).textTheme.titleMedium),
            ]),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: rec == null ? null : () => _open(rec.$2),
                  icon: const Icon(Icons.download_outlined, size: 18),
                  label: Text(l10n.download),
                ),
              ),
              if (builds.length > 1)
                PopupMenuButton<String>(
                  icon: const Icon(Icons.arrow_drop_down),
                  tooltip: l10n.downloadsChooseBuild,
                  onSelected: _open,
                  itemBuilder: (_) => [
                    for (final b in builds)
                      PopupMenuItem(value: b.$2, child: Text(b.$1)),
                  ],
                ),
            ]),
            if (rec != null) ...[
              const SizedBox(height: 8),
              Text(rec.$1,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.6))),
            ],
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (_err.isNotEmpty) return errorView(context, _err, _load);
    final rel = _rel;
    if (rel == null) {
      return const Center(child: CircularProgressIndicator());
    }
    List<(String, String)> builds(String os) => [
          for (final a in rel.assets)
            if (a.$1.startsWith('wfm-desktop-') && a.$1.contains(os))
              (_buildLabel(os, a.$1), a.$2),
        ];
    return ListView(padding: const EdgeInsets.all(24), children: [
      Text(l10n.navDownloads, style: Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height: 8),
      Text(l10n.downloadsIntro(rel.tag),
          style: Theme.of(context).textTheme.bodyMedium),
      const SizedBox(height: 24),
      Wrap(spacing: 16, runSpacing: 16, children: [
        _card(context, l10n.downloadsWindows, Icons.desktop_windows,
            builds('windows')),
        _card(context, l10n.downloadsMacos, Icons.apple, builds('macos')),
        _card(context, l10n.downloadsLinux, Icons.terminal, builds('linux')),
      ]),
      const SizedBox(height: 16),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => _open(rel.url),
          icon: const Icon(Icons.open_in_new, size: 16),
          label: Text(l10n.viewAllReleases),
        ),
      ),
    ]);
  }
}
