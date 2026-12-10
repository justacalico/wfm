import 'package:flutter/material.dart';

import 'l10n/app_localizations.dart';

extension L10n on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}

enum LandingTheme { system, light, dark, oled }

const landingLocales = [
  Locale('en'),
  Locale('en', 'GB'),
  Locale('zh'),
  Locale('ru'),
  Locale('ga'),
];

final landingLangs = <Locale?, String>{
  null: '',
  const Locale('en'): 'English',
  const Locale('en', 'GB'): 'Traditional English',
  const Locale('zh'): '简体中文',
  const Locale('ru'): 'Русский',
  const Locale('ga'): 'Gaeilge',
};

ThemeData landingThemeData(Brightness b, {bool oled = false}) {
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF8B5CF6),
    brightness: b,
  ).copyWith(surface: oled ? Colors.black : null);
  return ThemeData(
    colorScheme: scheme,
    fontFamily: 'Noto Sans',
    scaffoldBackgroundColor: oled ? Colors.black : null,
    useMaterial3: true,
  );
}

class LandingSettings extends InheritedWidget {
  final LandingTheme theme;
  final Locale? locale;
  final ValueChanged<LandingTheme> onThemeChanged;
  final ValueChanged<Locale?> onLocaleChanged;

  const LandingSettings({
    super.key,
    required this.theme,
    required this.locale,
    required this.onThemeChanged,
    required this.onLocaleChanged,
    required super.child,
  });

  static LandingSettings of(BuildContext context) {
    final result =
        context.dependOnInheritedWidgetOfExactType<LandingSettings>();
    assert(result != null);
    return result!;
  }

  @override
  bool updateShouldNotify(LandingSettings old) =>
      theme != old.theme || locale != old.locale;
}
