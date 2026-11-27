import 'package:flutter/material.dart';

class CodexColors {
  CodexColors._();
  static const primary = Color(0xFF2563EB);
  static const background = Color(0xFFF5F7FA);
  static const surface = Colors.white;
  static const text = Color(0xFF172033);
  static const secondary = Color(0xFF64748B);
  static const border = Color(0xFFE5EAF1);
  static const success = Color(0xFF16A34A);
  static const warning = Color(0xFFF59E0B);
  static const danger = Color(0xFFDC2626);

  static const darkBackground = Color(0xFF101827);
  static const darkSurface = Color(0xFF172033);
  static const darkText = Color(0xFFE2E8F0);
  static const darkSecondary = Color(0xFF94A3B8);
  static const darkBorder = Color(0xFF334155);
}

class CodexTheme {
  CodexTheme._();

  static ThemeData get dark => ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: ColorScheme.fromSeed(seedColor: CodexColors.primary, brightness: Brightness.dark)
        .copyWith(surface: CodexColors.darkSurface),
    scaffoldBackgroundColor: CodexColors.darkBackground,
    appBarTheme: const AppBarTheme(
      backgroundColor: CodexColors.darkSurface,
      foregroundColor: CodexColors.darkText,
      elevation: 0,
      centerTitle: false,
    ),
    textTheme: ThemeData.dark().textTheme.apply(
      bodyColor: CodexColors.darkText,
      displayColor: CodexColors.darkText,
    ),
    iconTheme: const IconThemeData(color: CodexColors.darkSecondary),
    dividerTheme: const DividerThemeData(color: CodexColors.darkBorder, thickness: 1, space: 1),
    cardTheme: CardThemeData(
      color: CodexColors.darkSurface,
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 5, horizontal: 2),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: CodexColors.darkBorder),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: CodexColors.darkSurface,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: CodexColors.darkBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: CodexColors.primary, width: 1.5),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 46),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 46),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
        side: const BorderSide(color: CodexColors.darkBorder),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: const Color(0xFF93C5FD),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    ),
  );

  static ThemeData get light => ThemeData(
    useMaterial3: true,
    scaffoldBackgroundColor: CodexColors.background,
    colorScheme: ColorScheme.fromSeed(seedColor: CodexColors.primary, brightness: Brightness.light)
        .copyWith(surface: CodexColors.surface),
    appBarTheme: const AppBarTheme(
      backgroundColor: CodexColors.surface,
      foregroundColor: CodexColors.text,
      elevation: 0,
      centerTitle: false,
    ),
    textTheme: ThemeData.light().textTheme.apply(
      bodyColor: CodexColors.text,
      displayColor: CodexColors.text,
    ),
    iconTheme: const IconThemeData(color: CodexColors.secondary),
    dividerTheme: const DividerThemeData(color: CodexColors.border, thickness: 1, space: 1),
    cardTheme: CardThemeData(
      color: CodexColors.surface,
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 5, horizontal: 2),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: CodexColors.border),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 46),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 46),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
        side: const BorderSide(color: CodexColors.border),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: CodexColors.primary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: CodexColors.surface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: CodexColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: CodexColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: CodexColors.primary, width: 1.5),
      ),
    ),
  );
}
