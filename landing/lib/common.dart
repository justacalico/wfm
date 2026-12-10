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
  var scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF8B5CF6),
    brightness: b,
  );
  if (oled) {
    scheme = scheme.copyWith(
      surface: Colors.black,
      surfaceDim: Colors.black,
      surfaceBright: Colors.black,
      surfaceContainerLowest: Colors.black,
      surfaceContainerLow: Colors.black,
      surfaceContainer: Colors.black,
      surfaceContainerHigh: Colors.black,
      surfaceContainerHighest: Colors.black,
      surfaceTint: Colors.transparent,
    );
  }
  final border = BorderSide(color: scheme.outlineVariant);
  RoundedRectangleBorder rounded(double radius) => RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: border,
      );
  return ThemeData(
    colorScheme: scheme,
    fontFamily: 'Noto Sans',
    scaffoldBackgroundColor: oled ? Colors.black : null,
    useMaterial3: true,
    appBarTheme: oled
        ? AppBarThemeData(
            backgroundColor: Colors.black,
            surfaceTintColor: Colors.transparent,
            shape: Border(bottom: border),
          )
        : null,
    cardTheme: oled
        ? CardThemeData(
            color: Colors.black,
            elevation: 0,
            shape: rounded(12),
          )
        : null,
    dialogTheme: oled
        ? DialogThemeData(
            backgroundColor: Colors.black,
            shape: rounded(28),
          )
        : null,
    drawerTheme: oled
        ? DrawerThemeData(
            backgroundColor: Colors.black,
            shape: RoundedRectangleBorder(
              borderRadius: const BorderRadiusDirectional.horizontal(
                end: Radius.circular(16),
              ),
              side: border,
            ),
            endShape: RoundedRectangleBorder(
              borderRadius: const BorderRadiusDirectional.horizontal(
                start: Radius.circular(16),
              ),
              side: border,
            ),
          )
        : null,
    bottomSheetTheme: oled
        ? BottomSheetThemeData(
            backgroundColor: Colors.black,
            shape: RoundedRectangleBorder(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(28),
              ),
              side: border,
            ),
          )
        : null,
    popupMenuTheme: oled
        ? PopupMenuThemeData(
            color: Colors.black,
            shape: rounded(4),
          )
        : null,
    menuTheme: oled
        ? MenuThemeData(
            style: MenuStyle(
              backgroundColor:
                  const WidgetStatePropertyAll<Color?>(Colors.black),
              shape: WidgetStatePropertyAll<OutlinedBorder?>(rounded(4)),
            ),
          )
        : null,
    snackBarTheme: oled
        ? SnackBarThemeData(
            backgroundColor: Colors.black,
            contentTextStyle: TextStyle(color: scheme.onSurface),
            actionTextColor: scheme.primary,
            shape: rounded(4),
          )
        : null,
    tooltipTheme: oled
        ? TooltipThemeData(
            decoration: BoxDecoration(
              color: Colors.black,
              border: Border.all(color: scheme.outlineVariant),
              borderRadius: BorderRadius.circular(4),
            ),
            textStyle: TextStyle(color: scheme.onSurface),
          )
        : null,
    datePickerTheme: oled
        ? DatePickerThemeData(
            backgroundColor: Colors.black,
            rangePickerBackgroundColor: Colors.black,
            shape: rounded(28),
            rangePickerShape: rounded(28),
          )
        : null,
    timePickerTheme: oled
        ? TimePickerThemeData(
            backgroundColor: Colors.black,
            shape: rounded(28),
          )
        : null,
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
