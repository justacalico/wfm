import 'package:flutter/material.dart';
import 'api.dart';
import 'main.dart';
import 'platform.dart';

class DownloadsPage extends StatefulWidget {
  const DownloadsPage({super.key});
  @override
  State<DownloadsPage> createState() => _DownloadsPageState();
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

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (_err.isNotEmpty) return errorView(context, _err, _load);
    final rel = _rel;
    if (rel == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final desktop = [
      for (final a in rel.assets)
        if (a.$1.startsWith('wfm-desktop-')) a
    ];
    final other = [
      for (final a in rel.assets)
        if (!a.$1.startsWith('wfm-desktop-') &&
            !a.$1.startsWith('source.') &&
            a.$1 != 'SHA256SUMS.txt')
          a
    ];
    final groups = <(String, List<(String, String)>)>[
      (
        l10n.downloadsLinux,
        [
          for (final a in desktop)
            if (a.$1.contains('linux')) a
        ]
      ),
      (
        l10n.downloadsMacos,
        [
          for (final a in desktop)
            if (a.$1.contains('macos')) a
        ]
      ),
      (
        l10n.downloadsWindows,
        [
          for (final a in desktop)
            if (a.$1.contains('windows')) a
        ]
      ),
      (l10n.downloadsOther, other),
    ];
    return ListView(padding: const EdgeInsets.all(24), children: [
      Text(l10n.navDownloads, style: Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height: 8),
      Text(l10n.downloadsIntro(rel.tag),
          style: Theme.of(context).textTheme.bodyMedium),
      const SizedBox(height: 16),
      for (final (title, assets) in groups)
        if (assets.isNotEmpty) ...[
          Text(title, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final a in assets)
              ActionChip(
                avatar: const Icon(Icons.download_outlined, size: 16),
                label: Text(a.$1),
                onPressed: () => _open(a.$2),
              ),
          ]),
          const SizedBox(height: 16),
        ],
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
