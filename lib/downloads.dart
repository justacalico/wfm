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
  final arch = switch ((m.group(1) ?? '').replaceAll('-setup', '')) {
    'x86_64' || 'x64' || 'amd64' => 'x64',
    'aarch64' || 'arm64' => 'Arm64',
    'armv7' || 'arm32' => 'Arm32',
    final a => a,
  };
  final ext = m.group(2) ?? '';
  return ext.isEmpty ? arch : '$arch · $ext';
}

String _mobileLabel(String name) =>
    RegExp(r'\.(apk|aab|ipa|zip)$').firstMatch(name)?.group(1)?.toUpperCase() ??
    name;

(String, String) _recommended(List<(String, String)> builds, String prefer) {
  if (prefer.isNotEmpty) {
    for (final b in builds) {
      if (b.$1.endsWith(prefer)) return b;
    }
  }
  for (final b in builds) {
    if (b.$1.startsWith('x64')) return b;
  }
  return builds.first;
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

  Widget _pendingDesktop(BuildContext context, String tag) {
    final l10n = context.l10n;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.schedule_outlined),
                const SizedBox(width: 12),
                Expanded(child: Text(l10n.downloadsDesktopPending(tag))),
              ],
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.tonal(
                onPressed: _load,
                child: Text(l10n.checkAgain),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _card(BuildContext context, String title, IconData icon,
      List<(String, String)> builds,
      {String prefer = ''}) {
    final l10n = context.l10n;
    final rec = _recommended(builds, prefer);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 300),
      child: SizedBox(
        width: double.infinity,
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
                    onPressed: () => _open(rec.$2),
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
              const SizedBox(height: 8),
              Text(rec.$1,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final body = _err.isNotEmpty
        ? errorView(context, _err, _load)
        : _downloadsBody(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.navDownloads)),
      body: body,
    );
  }

  Widget _downloadsBody(BuildContext context) {
    final l10n = context.l10n;
    final rel = _rel;
    if (rel == null) {
      return const Center(child: CircularProgressIndicator());
    }
    List<(String, String)> builds(String os) => [
          for (final a in rel.assets)
            if (a.$1.startsWith('wfm-desktop-') && a.$1.contains(os))
              (_buildLabel(os, a.$1), a.$2),
        ];
    List<(String, String)> mobileBuilds(String os) => [
          for (final a in rel.assets)
            if (a.$1.startsWith('wfm-') &&
                (a.$1.contains('-$os.') || a.$1.contains('-$os-')))
              (_mobileLabel(a.$1), a.$2),
        ];
    final windows = builds('windows');
    final macos = builds('macos');
    final linux = builds('linux');
    final android = mobileBuilds('android');
    final ios = mobileBuilds('ios');
    return ListView(padding: const EdgeInsets.all(24), children: [
      Text(l10n.downloadsIntro(rel.tag),
          style: Theme.of(context).textTheme.bodyMedium),
      if (rel.desktopBuildsPending) ...[
        const SizedBox(height: 16),
        _pendingDesktop(context, rel.tag),
      ],
      const SizedBox(height: 24),
      Wrap(spacing: 16, runSpacing: 16, children: [
        if (windows.isNotEmpty)
          _card(context, l10n.downloadsWindows, Icons.desktop_windows, windows,
              prefer: '.exe'),
        if (macos.isNotEmpty)
          _card(context, l10n.downloadsMacos, Icons.apple, macos),
        if (linux.isNotEmpty)
          _card(context, l10n.downloadsLinux, Icons.terminal, linux),
        if (android.isNotEmpty)
          _card(context, l10n.downloadsAndroid, Icons.android, android,
              prefer: 'APK'),
        if (ios.isNotEmpty)
          _card(context, l10n.downloadsIos, Icons.phone_iphone, ios,
              prefer: 'IPA'),
      ]),
      const SizedBox(height: 16),
    ]);
  }
}
