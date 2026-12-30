import 'package:flutter/material.dart';

abstract final class BrandColors {
  static const background = Color(0xFF0D0D0D);
  static const sidebar = Color(0xFF080808);
  static const surface = Color(0xFF181818);
  static const surfaceRaised = Color(0xFF242424);
  static const gold = Color(0xFFD7B566);
  static const goldSurface = Color(0xFF302717);
  static const text = Color(0xFFFAFAFA);
  static const textMuted = Color(0xFFBEBBB4);
  static const line = Color(0xFF3B3830);
  static const outline = Color(0xFF817765);
  static const disabled = Color(0xFFA0A0A0);
}

ThemeData buildBrandTheme() {
  const scheme = ColorScheme.dark(
    primary: BrandColors.gold,
    onPrimary: BrandColors.background,
    primaryContainer: BrandColors.goldSurface,
    onPrimaryContainer: BrandColors.gold,
    secondary: BrandColors.gold,
    onSecondary: BrandColors.background,
    secondaryContainer: BrandColors.goldSurface,
    onSecondaryContainer: BrandColors.text,
    tertiary: BrandColors.text,
    onTertiary: BrandColors.background,
    tertiaryContainer: BrandColors.surfaceRaised,
    onTertiaryContainer: BrandColors.text,
    error: Color(0xFFF5D891),
    onError: BrandColors.background,
    errorContainer: Color(0xFF3A2D15),
    onErrorContainer: Color(0xFFF5D891),
    surface: BrandColors.surface,
    onSurface: BrandColors.text,
    onSurfaceVariant: BrandColors.textMuted,
    surfaceContainerLowest: BrandColors.background,
    surfaceContainerLow: BrandColors.surface,
    surfaceContainer: BrandColors.surfaceRaised,
    surfaceContainerHigh: Color(0xFF2A2A2A),
    surfaceContainerHighest: Color(0xFF333333),
    outline: BrandColors.outline,
    outlineVariant: BrandColors.line,
    inverseSurface: BrandColors.text,
    onInverseSurface: BrandColors.background,
    inversePrimary: Color(0xFF705719),
    surfaceTint: Colors.transparent,
    shadow: Colors.black,
    scrim: Colors.black,
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
  Color navigationColor(Set<WidgetState> states) =>
      states.contains(WidgetState.selected)
          ? BrandColors.gold
          : BrandColors.textMuted;
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    fontFamily: 'Roboto',
    scaffoldBackgroundColor: BrandColors.background,
    canvasColor: BrandColors.surface,
    disabledColor: BrandColors.disabled,
    appBarTheme: const AppBarTheme(
        backgroundColor: BrandColors.background,
        foregroundColor: BrandColors.text,
        surfaceTintColor: Colors.transparent),
    dividerTheme: const DividerThemeData(color: BrandColors.line, thickness: 1),
    iconTheme: const IconThemeData(color: BrandColors.gold),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: BrandColors.surfaceRaised,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
      labelStyle: const TextStyle(color: BrandColors.textMuted),
      prefixIconColor: BrandColors.gold,
      suffixIconColor: BrandColors.textMuted,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: BrandColors.outline)),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: BrandColors.gold, width: 2)),
      errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFF5D891))),
      focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFF5D891), width: 2)),
    ),
    filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
      backgroundColor: BrandColors.gold,
      foregroundColor: BrandColors.background,
      disabledBackgroundColor: BrandColors.surfaceRaised,
      disabledForegroundColor: BrandColors.disabled,
      minimumSize: const Size(48, 52),
      shape: shape,
      textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
    )),
    textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
            foregroundColor: BrandColors.gold,
            minimumSize: const Size(48, 48))),
    outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
            foregroundColor: BrandColors.text,
            side: const BorderSide(color: BrandColors.outline),
            minimumSize: const Size(48, 48),
            shape: shape)),
    dialogTheme: const DialogThemeData(
        backgroundColor: BrandColors.surface,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
            color: BrandColors.text,
            fontSize: 20,
            fontWeight: FontWeight.w600,
            fontFamily: 'Roboto'),
        contentTextStyle: TextStyle(
            color: BrandColors.textMuted,
            fontSize: 14,
            height: 1.5,
            fontFamily: 'Roboto')),
    popupMenuTheme: const PopupMenuThemeData(
        color: BrandColors.surfaceRaised,
        surfaceTintColor: Colors.transparent,
        textStyle: TextStyle(color: BrandColors.text, fontSize: 14)),
    listTileTheme: const ListTileThemeData(
        iconColor: BrandColors.gold,
        textColor: BrandColors.text,
        subtitleTextStyle:
            TextStyle(color: BrandColors.textMuted, fontSize: 14, height: 1.4),
        selectedColor: BrandColors.gold,
        selectedTileColor: BrandColors.goldSurface),
    chipTheme: ChipThemeData(
        backgroundColor: BrandColors.surfaceRaised,
        selectedColor: BrandColors.goldSurface,
        disabledColor: BrandColors.surface,
        labelStyle: const TextStyle(color: BrandColors.text),
        secondaryLabelStyle: const TextStyle(color: BrandColors.gold),
        checkmarkColor: BrandColors.gold,
        side: const BorderSide(color: BrandColors.outline)),
    navigationBarTheme: NavigationBarThemeData(
        backgroundColor: BrandColors.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: BrandColors.goldSurface,
        labelTextStyle: WidgetStateProperty.resolveWith((states) =>
            TextStyle(color: navigationColor(states), fontSize: 12)),
        iconTheme: WidgetStateProperty.resolveWith(
            (states) => IconThemeData(color: navigationColor(states)))),
    datePickerTheme: const DatePickerThemeData(
        backgroundColor: BrandColors.surface,
        surfaceTintColor: Colors.transparent,
        headerBackgroundColor: BrandColors.goldSurface,
        headerForegroundColor: BrandColors.gold),
    snackBarTheme: const SnackBarThemeData(
        backgroundColor: BrandColors.gold,
        contentTextStyle:
            TextStyle(color: BrandColors.background, fontFamily: 'Roboto'),
        actionTextColor: BrandColors.background),
    textSelectionTheme: TextSelectionThemeData(
        cursorColor: BrandColors.gold,
        selectionColor: BrandColors.gold.withValues(alpha: .3),
        selectionHandleColor: BrandColors.gold),
    progressIndicatorTheme:
        const ProgressIndicatorThemeData(color: BrandColors.gold),
    bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: BrandColors.surface,
        surfaceTintColor: Colors.transparent),
  );
}
