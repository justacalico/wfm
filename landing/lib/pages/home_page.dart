import 'package:flutter/material.dart';

import '../common.dart';
import '../lightbox.dart';
import '../routes.dart';
import '../screenshot.dart';
import '../shell.dart';
import '../showcase.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return LandingPageScaffold(
      currentRoute: LandingRoutes.home,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final copy = _HeroCopy();
            final visual = _HeroVisual();
            if (constraints.maxWidth > 860) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(flex: 5, child: copy),
                  const SizedBox(width: 34),
                  Expanded(flex: 6, child: visual),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [copy, const SizedBox(height: 28), visual],
            );
          },
        ),
        const SizedBox(height: 52),
        Wrap(
          spacing: 24,
          runSpacing: 22,
          children: [
            InfoTile(
              icon: Icons.movie_outlined,
              title: l10n.featureEditTitle,
              body: l10n.featureEditBody,
            ),
            InfoTile(
              icon: Icons.folder_outlined,
              title: l10n.featureMediaTitle,
              body: l10n.featureMediaBody,
            ),
            InfoTile(
              icon: Icons.rocket_launch_outlined,
              title: l10n.featureRenderTitle,
              body: l10n.featureRenderBody,
            ),
            InfoTile(
              icon: Icons.group_outlined,
              title: l10n.featureSchoolTitle,
              body: l10n.featureSchoolBody,
            ),
          ],
        ),
        const SizedBox(height: 54),
        SectionHeader(title: l10n.workflowTitle, body: l10n.workflowBody),
        const SizedBox(height: 22),
        Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            SizedBox(
              width: 260,
              child: ShowcaseCard(
                title: l10n.showcaseScript,
                child: const ScriptMock(),
              ),
            ),
            SizedBox(
              width: 260,
              child: ShowcaseCard(
                title: l10n.showcaseTimeline,
                child: const TimelineMock(),
              ),
            ),
            SizedBox(
              width: 260,
              child: ShowcaseCard(
                title: l10n.showcaseFiles,
                child: const FoldersMock(),
              ),
            ),
            SizedBox(
              width: 260,
              child: ShowcaseCard(
                title: l10n.showcaseRenders,
                child: const RendersMock(),
              ),
            ),
          ],
        ),
        const SizedBox(height: 54),
        SectionHeader(title: l10n.screenshotsTitle, body: l10n.screenshotsBody),
        const SizedBox(height: 20),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth > 880
                ? 3
                : constraints.maxWidth > 560
                    ? 2
                    : 1;
            final width = (constraints.maxWidth - (columns - 1) * 16) / columns;
            return Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                for (final shot in ['home', 'projects', 'project_files'])
                  SizedBox(
                    width: width,
                    child: ScreenshotThumb(name: shot),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _HeroCopy extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final wide = MediaQuery.sizeOf(context).width > 720;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          decoration: BoxDecoration(
            color: cs.primaryContainer,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            l10n.heroEyebrow,
            style: TextStyle(
              color: cs.onPrimaryContainer,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          l10n.tagline,
          style: TextStyle(
            fontSize: wide ? 47 : 35,
            fontWeight: FontWeight.w900,
            height: 1.05,
            letterSpacing: -1,
          ),
        ),
        const SizedBox(height: 18),
        Text(
          l10n.heroBody,
          style: TextStyle(
            fontSize: 15.5,
            height: 1.65,
            color: cs.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 26),
        Wrap(
          spacing: 12,
          runSpacing: 10,
          children: [
            FilledButton.icon(
              onPressed: () =>
                  Navigator.of(context).pushNamed(LandingRoutes.server),
              icon: const Icon(Icons.dns_outlined, size: 18),
              label: Text(l10n.heroPrimaryAction),
            ),
            OutlinedButton.icon(
              onPressed: () =>
                  Navigator.of(context).pushNamed(LandingRoutes.downloads),
              icon: const Icon(Icons.download_outlined, size: 18),
              label: Text(l10n.heroSecondaryAction),
            ),
          ],
        ),
      ],
    );
  }
}

class _HeroVisual extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      color: cs.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: cs.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(aspectRatio: 16 / 10, child: ScreenshotFrame()),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.verified_outlined, color: cs.primary, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.heroCardTitle,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        l10n.heroCardBody,
                        style: TextStyle(
                          fontSize: 13.5,
                          color: cs.onSurfaceVariant,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class ScreenshotFrame extends StatelessWidget {
  const ScreenshotFrame({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return LightboxImage(
      tooltip: l10n.viewScreenshot,
      closeLabel: l10n.closeImageViewer,
      image: const ScreenshotImage(name: 'home'),
      enlargedImage: const ScreenshotImage(name: 'home', fit: BoxFit.contain),
      borderRadius: BorderRadius.circular(14),
    );
  }
}
