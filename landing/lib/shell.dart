import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'common.dart';
import 'nav.dart';
import 'routes.dart';

void openLink(String url) {
  try {
    openExternal(url);
  } catch (_) {}
}

class LandingPageScaffold extends StatelessWidget {
  final String currentRoute;
  final List<Widget> children;

  const LandingPageScaffold({
    super.key,
    required this.currentRoute,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width > 720;
    return Scaffold(
      body: Column(
        children: [
          LandingHeader(currentRoute: currentRoute),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1180),
                child: ListView(
                  padding: EdgeInsets.symmetric(
                    horizontal: wide ? 34 : 20,
                    vertical: wide ? 42 : 28,
                  ),
                  children: [
                    ...children,
                    const SizedBox(height: 48),
                    const LandingFooter(),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class LandingHeader extends StatelessWidget {
  final String currentRoute;

  const LandingHeader({super.key, required this.currentRoute});

  void _go(BuildContext context, String route) {
    if (currentRoute == route) return;
    Navigator.of(context).pushNamed(route);
  }

  List<(String, String)> _destinations(BuildContext context) {
    final l10n = context.l10n;
    return [
      (LandingRoutes.home, l10n.navHome),
      (LandingRoutes.info, l10n.navInfo),
      (LandingRoutes.server, l10n.navServer),
      (LandingRoutes.clients, l10n.navClients),
      (LandingRoutes.deployment, l10n.navDeployment),
      (LandingRoutes.downloads, l10n.navDownloads),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surface,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: cs.outlineVariant)),
        ),
        child: SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1180),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final compact = constraints.maxWidth < 1180;
                  final nav = _NavRow(
                    destinations: _destinations(context),
                    currentRoute: currentRoute,
                    onSelected: (route) => _go(context, route),
                  );
                  final brand = _Brand(
                    onTap: () => _go(context, LandingRoutes.home),
                  );
                  final controls = HeaderControls(compact: compact);
                  if (compact) {
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                      child: Column(
                        children: [
                          Row(children: [brand, const Spacer(), controls]),
                          const SizedBox(height: 8),
                          SizedBox(
                            height: 38,
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: nav,
                            ),
                          ),
                        ],
                      ),
                    );
                  }
                  return Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        brand,
                        const SizedBox(width: 24),
                        Expanded(child: nav),
                        controls,
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Brand extends StatelessWidget {
  final VoidCallback onTap;
  const _Brand({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: cs.primary,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(Icons.movie_outlined, color: cs.onPrimary, size: 19),
            ),
            const SizedBox(width: 9),
            Text(
              context.l10n.appTitle,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavRow extends StatelessWidget {
  final List<(String, String)> destinations;
  final String currentRoute;
  final ValueChanged<String> onSelected;

  const _NavRow({
    required this.destinations,
    required this.currentRoute,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (route, label) in destinations)
          Padding(
            padding: const EdgeInsets.only(right: 2),
            child: TextButton(
              onPressed: () => onSelected(route),
              style: TextButton.styleFrom(
                foregroundColor:
                    route == currentRoute ? cs.primary : cs.onSurfaceVariant,
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 10,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(9),
                ),
              ),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight:
                      route == currentRoute ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class HeaderControls extends StatelessWidget {
  final bool compact;
  const HeaderControls({super.key, required this.compact});

  @override
  Widget build(BuildContext context) {
    final settings = LandingSettings.of(context);
    final l10n = context.l10n;
    final language = PopupMenuButton<Locale?>(
      tooltip: l10n.language,
      icon: const Icon(Icons.language, size: 21),
      initialValue: settings.locale,
      onSelected: settings.onLocaleChanged,
      itemBuilder: (context) => [
        for (final e in landingLangs.entries)
          PopupMenuItem(
            value: e.key,
            child: Text(e.key == null ? l10n.langSystem : e.value),
          ),
      ],
    );
    if (compact) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          language,
          PopupMenuButton<LandingTheme>(
            tooltip: l10n.themeSystem,
            icon: const Icon(Icons.brightness_6_outlined, size: 21),
            initialValue: settings.theme,
            onSelected: settings.onThemeChanged,
            itemBuilder: (context) => [
              PopupMenuItem(
                value: LandingTheme.system,
                child: Text(l10n.themeSystem),
              ),
              PopupMenuItem(
                value: LandingTheme.light,
                child: Text(l10n.themeLight),
              ),
              PopupMenuItem(
                value: LandingTheme.dark,
                child: Text(l10n.themeDark),
              ),
              PopupMenuItem(
                value: LandingTheme.oled,
                child: Text(l10n.themeOled),
              ),
            ],
          ),
        ],
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        language,
        const SizedBox(width: 4),
        SegmentedButton<LandingTheme>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(
              value: LandingTheme.system,
              icon: const Icon(Icons.brightness_auto, size: 16),
              tooltip: l10n.themeSystem,
            ),
            ButtonSegment(
              value: LandingTheme.light,
              icon: const Icon(Icons.light_mode, size: 16),
              tooltip: l10n.themeLight,
            ),
            ButtonSegment(
              value: LandingTheme.dark,
              icon: const Icon(Icons.dark_mode, size: 16),
              tooltip: l10n.themeDark,
            ),
            ButtonSegment(
              value: LandingTheme.oled,
              icon: const Icon(Icons.brightness_2, size: 16),
              tooltip: l10n.themeOled,
            ),
          ],
          selected: {settings.theme},
          onSelectionChanged: (s) => settings.onThemeChanged(s.first),
        ),
      ],
    );
  }
}

class SectionHeader extends StatelessWidget {
  final String title;
  final String? body;

  const SectionHeader({super.key, required this.title, this.body});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w800,
            height: 1.15,
          ),
        ),
        if (body != null) ...[
          const SizedBox(height: 8),
          Text(
            body!,
            style: TextStyle(
              fontSize: 15,
              height: 1.55,
              color: cs.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

class InfoTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  final double width;

  const InfoTile({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    this.width = 330,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final tileWidth = constraints.maxWidth.isFinite
            ? math.min(width, constraints.maxWidth)
            : width;
        return SizedBox(
          width: tileWidth,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: cs.primaryContainer,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, size: 20, color: cs.onPrimaryContainer),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      body,
                      style: TextStyle(
                        fontSize: 13.5,
                        color: cs.onSurfaceVariant,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class StepCard extends StatelessWidget {
  final int number;
  final String title;
  final String body;
  final Widget? child;

  const StepCard({
    super.key,
    required this.number,
    required this.title,
    required this.body,
    this.child,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      color: cs.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 15,
                  backgroundColor: cs.primary,
                  child: Text(
                    '$number',
                    style: TextStyle(
                      color: cs.onPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              body,
              style: TextStyle(color: cs.onSurfaceVariant, height: 1.55),
            ),
            if (child != null) ...[const SizedBox(height: 14), child!],
          ],
        ),
      ),
    );
  }
}

class CodeBlock extends StatelessWidget {
  final String code;
  const CodeBlock({super.key, required this.code});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: SelectableText(
        code,
        style: TextStyle(
          fontFamily: 'monospace',
          fontSize: 12.5,
          height: 1.45,
          color: cs.onSurface,
        ),
      ),
    );
  }
}

class GuideCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  final Widget? child;
  final double width;

  const GuideCard({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    this.child,
    this.width = 350,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final cardWidth = constraints.maxWidth.isFinite
            ? math.min(width, constraints.maxWidth)
            : width;
        return SizedBox(
          width: cardWidth,
          child: Card(
            elevation: 0,
            color: cs.surfaceContainerLow,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, color: cs.primary, size: 26),
                  const SizedBox(height: 12),
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    body,
                    style: TextStyle(color: cs.onSurfaceVariant, height: 1.55),
                  ),
                  if (child != null) ...[const SizedBox(height: 14), child!],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class ChecklistItem extends StatelessWidget {
  final String text;
  const ChecklistItem({super.key, required this.text});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.check_circle, size: 19, color: cs.primary),
          const SizedBox(width: 9),
          Expanded(child: Text(text, style: const TextStyle(height: 1.45))),
        ],
      ),
    );
  }
}

class LandingFooter extends StatelessWidget {
  const LandingFooter({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Divider(color: cs.outlineVariant),
        const SizedBox(height: 14),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            TextButton.icon(
              onPressed: () =>
                  openLink('https://gitlab.com/HttpAnimations/wfm'),
              icon: const Icon(Icons.code, size: 17),
              label: Text(context.l10n.footerSource),
            ),
            Text(
              context.l10n.licenseNote,
              style: TextStyle(fontSize: 12, color: cs.outline),
            ),
          ],
        ),
      ],
    );
  }
}
