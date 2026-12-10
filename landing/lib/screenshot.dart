import 'package:flutter/material.dart';

import 'common.dart';
import 'lightbox.dart';

String screenshotTheme(BuildContext context) {
  final settings = LandingSettings.of(context);
  if (settings.theme == LandingTheme.oled) return 'oled';
  if (settings.theme == LandingTheme.dark) return 'dark';
  if (settings.theme == LandingTheme.light) return 'light';
  return Theme.of(context).brightness == Brightness.dark ? 'dark' : 'light';
}

class ScreenshotImage extends StatelessWidget {
  final String name;
  final BoxFit fit;
  final double? width;
  final double? height;

  const ScreenshotImage({
    super.key,
    required this.name,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
  });

  @override
  Widget build(BuildContext context) {
    final theme = screenshotTheme(context);
    final locale = Localizations.localeOf(context).languageCode;
    final base = 'assets/screenshots/$theme/$name.png';
    Widget placeholder(BuildContext context) {
      final cs = Theme.of(context).colorScheme;
      return Container(
        width: width,
        height: height,
        color: cs.surfaceContainerHighest,
        alignment: Alignment.center,
        child: Icon(Icons.image_outlined, color: cs.outline, size: 34),
      );
    }

    Widget plain() => Image.asset(
          base,
          width: width,
          height: height,
          fit: fit,
          errorBuilder: (context, _, __) => placeholder(context),
        );
    if (locale == 'en') return plain();
    return Image.asset(
      'assets/screenshots/$theme/${name}_$locale.png',
      width: width,
      height: height,
      fit: fit,
      errorBuilder: (_, __, ___) => plain(),
    );
  }
}

class ScreenshotThumb extends StatelessWidget {
  final String name;

  const ScreenshotThumb({super.key, required this.name});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AspectRatio(
      aspectRatio: 16 / 10,
      child: LightboxImage(
        tooltip: l10n.viewScreenshot,
        closeLabel: l10n.closeImageViewer,
        image: ScreenshotImage(name: name),
        enlargedImage: ScreenshotImage(name: name, fit: BoxFit.contain),
      ),
    );
  }
}
