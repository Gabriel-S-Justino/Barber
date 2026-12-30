import 'package:flutter/material.dart';

abstract final class BrandColors {
  static const navy = Color(0xFF14243A);
  static const primary = Color(0xFF375E85);
  static const slate = Color(0xFF53677D);
  static const ice = Color(0xFFF3F7FB);
  static const paleBlue = Color(0xFFDCEAF5);
  static const line = Color(0xFFDCE5EE);
}

ThemeData loginTheme(ThemeData base) => base.copyWith(
      scaffoldBackgroundColor: BrandColors.ice,
      colorScheme: ColorScheme.fromSeed(seedColor: BrandColors.primary)
          .copyWith(
              primary: BrandColors.primary,
              onPrimary: Colors.white,
              surface: Colors.white,
              onSurface: BrandColors.navy,
              onSurfaceVariant: BrandColors.slate,
              outline: BrandColors.slate,
              outlineVariant: BrandColors.line),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: BrandColors.ice,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
        labelStyle: const TextStyle(color: BrandColors.slate),
        prefixIconColor: BrandColors.slate,
        suffixIconColor: BrandColors.slate,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: BrandColors.line)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: BrandColors.primary, width: 2)),
      ),
      filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
              backgroundColor: BrandColors.primary,
              foregroundColor: Colors.white,
              minimumSize: const Size(48, 56),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
              textStyle:
                  const TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
      textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
              foregroundColor: BrandColors.primary,
              minimumSize: const Size(48, 48))),
    );
