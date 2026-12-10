import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../common.dart';
import '../releases.dart';
import '../routes.dart';
import '../shell.dart';

class DownloadsPage extends StatefulWidget {
  const DownloadsPage({super.key});

  static ReleaseFetcher Function()? releaseFactoryForTesting;

  @override
  State<DownloadsPage> createState() => _DownloadsPageState();
}

class _DownloadsPageState extends State<DownloadsPage> {
  Future<List<Release>>? _releases;

  @override
  void initState() {
    super.initState();
    _releases = (DownloadsPage.releaseFactoryForTesting?.call() ??
            ReleaseFetcher(http.Client()))
        .fetch();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    return LandingPageScaffold(
      currentRoute: LandingRoutes.downloads,
      children: [
        SectionHeader(title: l10n.downloadsTitle, body: l10n.downloadsBody),
        const SizedBox(height: 24),
        FutureBuilder<List<Release>>(
          future: _releases,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Card(
                elevation: 0,
                color: cs.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Row(
                    children: [
                      Icon(Icons.error_outline, color: cs.onErrorContainer),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          l10n.releasesError,
                          style: TextStyle(color: cs.onErrorContainer),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }
            if (!snapshot.hasData) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              );
            }
            final releases = snapshot.data!;
            if (releases.isEmpty) {
              return FilledButton.tonalIcon(
                onPressed: () => openLink(ReleaseFetcher.pageUrl),
                icon: const Icon(Icons.open_in_new, size: 17),
                label: Text(l10n.viewAllReleases),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final release in releases)
                  Card(
                    elevation: 0,
                    color: cs.surfaceContainerLow,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.inventory_2_outlined,
                                color: cs.primary,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  '${release.name}  ·  ${release.tag}',
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: l10n.viewAllReleases,
                                onPressed: () => openLink(release.url),
                                icon: const Icon(Icons.open_in_new, size: 19),
                              ),
                            ],
                          ),
                          if (release.assets.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 7,
                              runSpacing: 6,
                              children: [
                                for (final asset in release.assets)
                                  ActionChip(
                                    avatar: const Icon(
                                      Icons.download_outlined,
                                      size: 16,
                                    ),
                                    label: Text(
                                      asset.name,
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                    onPressed: () => openLink(asset.url),
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 10),
                TextButton.icon(
                  onPressed: () => openLink(ReleaseFetcher.pageUrl),
                  icon: const Icon(Icons.open_in_new, size: 17),
                  label: Text(l10n.viewAllReleases),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}
