import 'package:flutter/material.dart';

class BrandColors {
  const BrandColors({
    this.background = const Color(0xFF0D0D0D),
    this.sidebar = const Color(0xFF080808),
    this.surface = const Color(0xFF181818),
    this.surfaceRaised = const Color(0xFF242424),
    this.gold = const Color(0xFFD7B566),
    this.goldSurface = const Color(0xFF302717),
    this.text = const Color(0xFFFAFAFA),
    this.textMuted = const Color(0xFFBEBBB4),
    this.line = const Color(0xFF3B3830),
    this.outline = const Color(0xFF817765),
    this.disabled = const Color(0xFFA0A0A0),
    this.onGold = const Color(0xFF0D0D0D),
  });

  final Color background;
  final Color sidebar;
  final Color surface;
  final Color surfaceRaised;
  final Color gold;
  final Color goldSurface;
  final Color text;
  final Color textMuted;
  final Color line;
  final Color outline;
  final Color disabled;
  final Color onGold;

  static const dark = BrandColors();
  static const light = BrandColors(
    background: Color(0xFFF7F5F0),
    sidebar: Color(0xFFFFFFFF),
    surface: Color(0xFFFFFFFF),
    surfaceRaised: Color(0xFFF1EEE7),
    gold: Color(0xFF805B10),
    goldSurface: Color(0xFFF1E6CD),
    text: Color(0xFF181714),
    textMuted: Color(0xFF5E5A51),
    line: Color(0xFFDCD5C8),
    outline: Color(0xFF8A806E),
    disabled: Color(0xFF746F65),
    onGold: Color(0xFFFFFFFF),
  );
}

extension BrandPalette on BuildContext {
  BrandColors get brandColors => Theme.of(this).brightness == Brightness.dark
      ? BrandColors.dark
      : BrandColors.light;
}

ThemeData buildBrandTheme({Brightness brightness = Brightness.dark}) {
  final colors =
      brightness == Brightness.dark ? BrandColors.dark : BrandColors.light;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: colors.gold,
    onPrimary: colors.onGold,
    primaryContainer: colors.goldSurface,
    onPrimaryContainer: colors.gold,
    secondary: colors.gold,
    onSecondary: colors.onGold,
    secondaryContainer: colors.goldSurface,
    onSecondaryContainer: colors.text,
    tertiary: colors.text,
    onTertiary: colors.background,
    tertiaryContainer: colors.surfaceRaised,
    onTertiaryContainer: colors.text,
    error:
        brightness == Brightness.dark ? Color(0xFFF5D891) : Color(0xFF7A5500),
    onError: colors.onGold,
    errorContainer: colors.goldSurface,
    onErrorContainer: colors.gold,
    surface: colors.surface,
    onSurface: colors.text,
    onSurfaceVariant: colors.textMuted,
    surfaceContainerLowest: colors.background,
    surfaceContainerLow: colors.surface,
    surfaceContainer: colors.surfaceRaised,
    surfaceContainerHigh: colors.surfaceRaised,
    surfaceContainerHighest: colors.surfaceRaised,
    outline: colors.outline,
    outlineVariant: colors.line,
    inverseSurface: colors.text,
    onInverseSurface: colors.background,
    inversePrimary: colors.gold,
    surfaceTint: Colors.transparent,
    shadow: Colors.black,
    scrim: Colors.black,
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
  Color navigationColor(Set<WidgetState> states) =>
      states.contains(WidgetState.selected) ? colors.gold : colors.textMuted;
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: 'Roboto',
    scaffoldBackgroundColor: colors.background,
    canvasColor: colors.surface,
    disabledColor: colors.disabled,
    appBarTheme: AppBarTheme(
        backgroundColor: colors.background,
        foregroundColor: colors.text,
        surfaceTintColor: Colors.transparent),
    dividerTheme: DividerThemeData(color: colors.line, thickness: 1),
    iconTheme: IconThemeData(color: colors.gold),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colors.surfaceRaised,
      contentPadding: EdgeInsets.symmetric(horizontal: 18, vertical: 20),
      labelStyle: TextStyle(color: colors.textMuted),
      prefixIconColor: colors.gold,
      suffixIconColor: colors.textMuted,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colors.outline)),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colors.gold, width: 2)),
      errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.error)),
      focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.error, width: 2)),
    ),
    filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
      backgroundColor: colors.gold,
      foregroundColor: colors.onGold,
      disabledBackgroundColor: colors.surfaceRaised,
      disabledForegroundColor: colors.disabled,
      minimumSize: Size(48, 52),
      shape: shape,
      textStyle: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
    )),
    textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
            foregroundColor: colors.gold, minimumSize: Size(48, 48))),
    outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
            foregroundColor: colors.text,
            side: BorderSide(color: colors.outline),
            minimumSize: Size(48, 48),
            shape: shape)),
    dialogTheme: DialogThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
            color: colors.text,
            fontSize: 20,
            fontWeight: FontWeight.w600,
            fontFamily: 'Roboto'),
        contentTextStyle: TextStyle(
            color: colors.textMuted,
            fontSize: 14,
            height: 1.5,
            fontFamily: 'Roboto')),
    popupMenuTheme: PopupMenuThemeData(
        color: colors.surfaceRaised,
        surfaceTintColor: Colors.transparent,
        textStyle: TextStyle(color: colors.text, fontSize: 14)),
    listTileTheme: ListTileThemeData(
        iconColor: colors.gold,
        textColor: colors.text,
        subtitleTextStyle:
            TextStyle(color: colors.textMuted, fontSize: 14, height: 1.4),
        selectedColor: colors.gold,
        selectedTileColor: colors.goldSurface),
    chipTheme: ChipThemeData(
        backgroundColor: colors.surfaceRaised,
        selectedColor: colors.goldSurface,
        disabledColor: colors.surface,
        labelStyle: TextStyle(color: colors.text),
        secondaryLabelStyle: TextStyle(color: colors.gold),
        checkmarkColor: colors.gold,
        side: BorderSide(color: colors.outline)),
    navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: colors.goldSurface,
        labelTextStyle: WidgetStateProperty.resolveWith((states) =>
            TextStyle(color: navigationColor(states), fontSize: 12)),
        iconTheme: WidgetStateProperty.resolveWith(
            (states) => IconThemeData(color: navigationColor(states)))),
    datePickerTheme: DatePickerThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        headerBackgroundColor: colors.goldSurface,
        headerForegroundColor: colors.gold),
    snackBarTheme: SnackBarThemeData(
        backgroundColor: colors.gold,
        contentTextStyle: TextStyle(color: colors.onGold, fontFamily: 'Roboto'),
        actionTextColor: colors.onGold),
    textSelectionTheme: TextSelectionThemeData(
        cursorColor: colors.gold,
        selectionColor: colors.gold.withValues(alpha: .3),
        selectionHandleColor: colors.gold),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: colors.gold),
    bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.surface, surfaceTintColor: Colors.transparent),
  );
}
