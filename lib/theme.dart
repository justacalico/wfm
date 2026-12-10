import 'package:flutter/material.dart';

ThemeData wfmThemeData(Brightness brightness, {bool oled = false}) {
  var scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF8B5CF6),
    brightness: brightness,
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

bool isOledTheme(BuildContext context) {
  final scheme = Theme.of(context).colorScheme;
  return scheme.brightness == Brightness.dark &&
      scheme.surfaceContainerHighest == Colors.black;
}

BorderSide surfaceBorderSide(BuildContext context) => isOledTheme(context)
    ? BorderSide(color: Theme.of(context).colorScheme.outlineVariant)
    : BorderSide.none;
