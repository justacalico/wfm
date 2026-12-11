import 'package:flutter/material.dart';

ThemeData wfmThemeData(Brightness brightness, {bool oled = false}) {
  final dark = brightness == Brightness.dark;
  var scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF6D4AD4),
    brightness: brightness,
  );
  if (oled) {
    scheme = scheme.copyWith(
      surface: Colors.black,
      surfaceDim: Colors.black,
      surfaceBright: const Color(0xFF1A1A1A),
      surfaceContainerLowest: Colors.black,
      surfaceContainerLow: const Color(0xFF0C0C0C),
      surfaceContainer: const Color(0xFF161616),
      surfaceContainerHigh: const Color(0xFF222222),
      surfaceContainerHighest: Colors.black,
      primary: const Color(0xFFD2BCFF),
      onPrimary: const Color(0xFF2D1B4E),
      primaryContainer: const Color(0xFF4F378B),
      onPrimaryContainer: const Color(0xFFEADDFF),
      secondaryContainer: const Color(0xFF6B5B9A),
      onSecondaryContainer: const Color(0xFFF6F1FF),
      outline: const Color(0xFFB3ADC0),
      outlineVariant: const Color(0xFF7A7388),
      onSurface: const Color(0xFFF3F0F7),
      onSurfaceVariant: const Color(0xFFD4CEE0),
      surfaceTint: Colors.transparent,
    );
  } else if (dark) {
    scheme = scheme.copyWith(
      surface: const Color(0xFF141218),
      surfaceDim: const Color(0xFF0E0C12),
      surfaceBright: const Color(0xFF322E3C),
      surfaceContainerLowest: const Color(0xFF0E0C12),
      surfaceContainerLow: const Color(0xFF1A1722),
      surfaceContainer: const Color(0xFF24202E),
      surfaceContainerHigh: const Color(0xFF2E2A3A),
      surfaceContainerHighest: const Color(0xFF3A3548),
      primary: const Color(0xFFD2BCFF),
      onPrimary: const Color(0xFF2D1B4E),
      primaryContainer: const Color(0xFF4F378B),
      onPrimaryContainer: const Color(0xFFEADDFF),
      secondaryContainer: const Color(0xFF5B4B8A),
      onSecondaryContainer: const Color(0xFFF4EEFF),
      outline: const Color(0xFFB3ADC0),
      outlineVariant: const Color(0xFF5C556C),
      onSurface: const Color(0xFFF3F0F7),
      onSurfaceVariant: const Color(0xFFD0C9DC),
      surfaceTint: Colors.transparent,
    );
  } else {
    scheme = scheme.copyWith(
      surface: const Color(0xFFF3F0F7),
      surfaceDim: const Color(0xFFE4DFEC),
      surfaceBright: const Color(0xFFFFFBFF),
      surfaceContainerLowest: const Color(0xFFFFFFFF),
      surfaceContainerLow: const Color(0xFFE7E1F0),
      surfaceContainer: const Color(0xFFFFFFFF),
      surfaceContainerHigh: const Color(0xFFE4DDF0),
      surfaceContainerHighest: const Color(0xFFD9D1E6),
      primary: const Color(0xFF5B3CC4),
      onPrimary: Colors.white,
      primaryContainer: const Color(0xFFE6DEFF),
      onPrimaryContainer: const Color(0xFF22005D),
      secondaryContainer: const Color(0xFFD4C4FF),
      onSecondaryContainer: const Color(0xFF2A1458),
      outline: const Color(0xFF5E5870),
      outlineVariant: const Color(0xFFD0C9DC),
      onSurface: const Color(0xFF1C1B20),
      onSurfaceVariant: const Color(0xFF4A4458),
      surfaceTint: Colors.transparent,
    );
  }
  final border = BorderSide(color: scheme.outlineVariant);
  RoundedRectangleBorder rounded(double radius) => RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: border,
      );
  final cardColor = oled ? const Color(0xFF161616) : scheme.surfaceContainer;
  return ThemeData(
    colorScheme: scheme,
    fontFamily: 'Noto Sans',
    fontFamilyFallback: const ['Noto Sans SC'],
    scaffoldBackgroundColor: oled ? Colors.black : scheme.surface,
    appBarTheme: AppBarThemeData(
      backgroundColor: oled ? Colors.black : scheme.surface,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      shape: oled ? Border(bottom: border) : null,
    ),
    cardTheme: CardThemeData(
      color: cardColor,
      elevation: 0,
      shape: rounded(12),
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, space: 1),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
      elevation: 0,
      highlightElevation: 0,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: oled ? const Color(0xFF161616) : scheme.surfaceContainer,
      shape: rounded(28),
    ),
    drawerTheme: DrawerThemeData(
      backgroundColor: oled ? Colors.black : scheme.surfaceContainerLow,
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
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: oled ? const Color(0xFF161616) : scheme.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        side: border,
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: oled ? const Color(0xFF161616) : scheme.surfaceContainer,
      shape: rounded(8),
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll<Color?>(
          oled ? const Color(0xFF161616) : scheme.surfaceContainer,
        ),
        shape: WidgetStatePropertyAll<OutlinedBorder?>(rounded(8)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: oled ? const Color(0xFF161616) : null,
      contentTextStyle: TextStyle(color: scheme.onSurface),
      actionTextColor: scheme.primary,
      shape: rounded(4),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: oled ? const Color(0xFF161616) : scheme.inverseSurface,
        border: oled ? Border.all(color: scheme.outlineVariant) : null,
        borderRadius: BorderRadius.circular(4),
      ),
      textStyle: TextStyle(
        color: oled ? scheme.onSurface : scheme.onInverseSurface,
      ),
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: oled ? const Color(0xFF161616) : null,
      rangePickerBackgroundColor: oled ? const Color(0xFF161616) : null,
      shape: rounded(28),
      rangePickerShape: rounded(28),
    ),
    timePickerTheme: TimePickerThemeData(
      backgroundColor: oled ? const Color(0xFF161616) : null,
      shape: rounded(28),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: scheme.primary,
      linearMinHeight: 8,
      linearTrackColor: scheme.outline.withValues(alpha: 0.35),
    ),
  );
}

bool isOledTheme(BuildContext context) {
  final scheme = Theme.of(context).colorScheme;
  return scheme.brightness == Brightness.dark &&
      scheme.surfaceContainerHighest == Colors.black;
}

BorderSide surfaceBorderSide(BuildContext context) =>
    BorderSide(color: Theme.of(context).colorScheme.outlineVariant);
