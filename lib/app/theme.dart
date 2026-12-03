import 'package:flutter/material.dart';

class BimoraColors {
  static const ink = Color(0xFF20202A);
  static const midnightIndigo = Color(0xFF252943);
  static const purple = Color(0xFF7779C9);
  // Darker indigo-purple for white button labels so contrast exceeds WCAG AA 4.5:1.
  static const purpleAction = Color(0xFF585AB0);
  static const lavender = Color(0xFFB8B9EA);
  static const lavenderMist = Color(0xFFE9E8F5);
  static const ivory = Color(0xFFFAF9F6);
  static const lemon = Color(0xFFF5E98B);
  static const mint = Color(0xFFB8E2CC);
  static const coral = Color(0xFFF2A7A0);
  static const white = Color(0xFFFFFFFF);
  static const textSecondary = Color(0xFF555568);
  static const border = ink;
  static const errorText = Color(0xFF9F2A36);
}

class BimoraTheme {
  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: BimoraColors.purple,
      brightness: Brightness.light,
      primary: BimoraColors.purpleAction,
      secondary: BimoraColors.lemon,
      surface: BimoraColors.ivory,
      error: BimoraColors.errorText,
    );

    final outline = OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: const BorderSide(color: BimoraColors.ink, width: 2),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: BimoraColors.ivory,
      fontFamily: 'Plus Jakarta Sans',
      textTheme: const TextTheme(
        displayLarge: TextStyle(
          fontSize: 34,
          height: 1.15,
          fontWeight: FontWeight.w800,
          color: BimoraColors.ink,
        ),
        headlineLarge: TextStyle(
          fontSize: 28,
          height: 1.2,
          fontWeight: FontWeight.w800,
          color: BimoraColors.ink,
        ),
        headlineMedium: TextStyle(
          fontSize: 22,
          height: 1.25,
          fontWeight: FontWeight.w800,
          color: BimoraColors.ink,
        ),
        titleLarge: TextStyle(
          fontSize: 18,
          height: 1.3,
          fontWeight: FontWeight.w700,
          color: BimoraColors.ink,
        ),
        titleMedium: TextStyle(
          fontSize: 16,
          height: 1.35,
          fontWeight: FontWeight.w700,
          color: BimoraColors.ink,
        ),
        bodyLarge: TextStyle(
          fontSize: 16,
          height: 1.55,
          fontWeight: FontWeight.w500,
          color: BimoraColors.ink,
        ),
        bodyMedium: TextStyle(
          fontSize: 14,
          height: 1.55,
          fontWeight: FontWeight.w500,
          color: BimoraColors.ink,
        ),
        labelLarge: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w800,
          color: BimoraColors.ink,
        ),
        labelSmall: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: BimoraColors.textSecondary,
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: BimoraColors.ivory,
        foregroundColor: BimoraColors.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: 'Plus Jakarta Sans',
          fontSize: 20,
          fontWeight: FontWeight.w800,
          color: BimoraColors.ink,
        ),
      ),
      cardTheme: CardThemeData(
        color: BimoraColors.white,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: const BorderSide(color: BimoraColors.ink, width: 2),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: BimoraColors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        hintStyle: const TextStyle(
          color: BimoraColors.textSecondary,
          fontWeight: FontWeight.w500,
        ),
        labelStyle: const TextStyle(
          color: BimoraColors.ink,
          fontWeight: FontWeight.w700,
        ),
        border: outline,
        enabledBorder: outline,
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: BimoraColors.purpleAction, width: 3),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: BimoraColors.errorText, width: 2),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: BimoraColors.errorText, width: 3),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: BimoraColors.purpleAction,
          foregroundColor: BimoraColors.white,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          elevation: 0,
          side: const BorderSide(color: BimoraColors.ink, width: 2),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          textStyle: const TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: BimoraColors.ink,
          backgroundColor: BimoraColors.white,
          minimumSize: const Size(0, 48),
          side: const BorderSide(color: BimoraColors.ink, width: 2),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          textStyle: const TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      dividerColor: BimoraColors.ink,
      checkboxTheme: CheckboxThemeData(
        side: const BorderSide(color: BimoraColors.ink, width: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return BimoraColors.mint;
          }
          return BimoraColors.white;
        }),
        checkColor: WidgetStateProperty.all(BimoraColors.ink),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: BimoraColors.midnightIndigo,
        contentTextStyle: const TextStyle(
          fontFamily: 'Plus Jakarta Sans',
          color: BimoraColors.white,
          fontWeight: FontWeight.w700,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: const BorderSide(color: BimoraColors.ink, width: 2),
        ),
      ),
    );
  }
}
