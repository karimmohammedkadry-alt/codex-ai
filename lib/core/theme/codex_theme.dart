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

  // Dark palette: neutral navy surfaces with restrained blue accents.
  static const darkBackground = Color(0xFF0B1220);
  static const darkSurface = Color(0xFF151F30);
  static const darkElevated = Color(0xFF1C293C);
  static const darkBorder = Color(0xFF2B3A50);
  static const darkText = Color(0xFFE8EEF7);
  static const darkSecondary = Color(0xFFA7B4C8);
}

class CodexTheme {
  CodexTheme._();

  static ThemeData get dark {
    final scheme = ColorScheme.fromSeed(
      seedColor: CodexColors.primary,
      brightness: Brightness.dark,
    ).copyWith(
      primary: CodexColors.primary,
      onPrimary: Colors.white,
      secondary: const Color(0xFF7DA8FF),
      onSecondary: const Color(0xFF07152F),
      error: const Color(0xFFFF6B75),
      onError: const Color(0xFF2B0B10),
      surface: CodexColors.darkSurface,
      onSurface: CodexColors.darkText,
      surfaceContainerHighest: CodexColors.darkElevated,
      onSurfaceVariant: CodexColors.darkSecondary,
      outline: CodexColors.darkBorder,
      outlineVariant: const Color(0xFF253349),
      inverseSurface: const Color(0xFFE8EEF7),
      onInverseSurface: const Color(0xFF172033),
      inversePrimary: const Color(0xFF1746A2),
      surfaceTint: CodexColors.primary,
    );

    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: CodexColors.darkBackground,
      canvasColor: CodexColors.darkBackground,
      dividerColor: CodexColors.darkBorder,
      splashColor: CodexColors.primary.withOpacity(.10),
      highlightColor: Colors.white.withOpacity(.035),
    );

    return base.copyWith(
      textTheme: base.textTheme.apply(
        bodyColor: CodexColors.darkText,
        displayColor: CodexColors.darkText,
      ),
      iconTheme: const IconThemeData(color: CodexColors.darkSecondary),
      appBarTheme: const AppBarTheme(
        backgroundColor: CodexColors.darkBackground,
        foregroundColor: CodexColors.darkText,
        elevation: 0,
        centerTitle: false,
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: CardThemeData(
        color: CodexColors.darkSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: const EdgeInsets.symmetric(vertical: 5, horizontal: 2),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: CodexColors.darkBorder),
        ),
      ),
      listTileTheme: const ListTileThemeData(
        iconColor: CodexColors.darkSecondary,
        textColor: CodexColors.darkText,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: CodexColors.darkElevated,
        hintStyle: const TextStyle(color: CodexColors.darkSecondary),
        labelStyle: const TextStyle(color: CodexColors.darkSecondary),
        floatingLabelStyle: const TextStyle(color: Color(0xFF9BBEFF)),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: CodexColors.darkBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: CodexColors.darkBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFF6F9FFF), width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFFFF6B75)),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          foregroundColor: Colors.white,
          backgroundColor: CodexColors.primary,
          minimumSize: const Size(0, 46),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: const Color(0xFFB9D0FF),
          side: const BorderSide(color: Color(0xFF49658F)),
          minimumSize: const Size(0, 46),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: const Color(0xFF9BBEFF)),
      ),
      dividerTheme: const DividerThemeData(
        color: CodexColors.darkBorder,
        thickness: 1,
        space: 1,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: CodexColors.darkSurface,
        indicatorColor: CodexColors.primary.withOpacity(.22),
        surfaceTintColor: Colors.transparent,
        labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
          color: states.contains(WidgetState.selected)
              ? const Color(0xFFB9D0FF)
              : CodexColors.darkSecondary,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
        )),
      ),
      navigationRailTheme: const NavigationRailThemeData(
        backgroundColor: CodexColors.darkSurface,
        selectedIconTheme: IconThemeData(color: Color(0xFFB9D0FF)),
        unselectedIconTheme: IconThemeData(color: CodexColors.darkSecondary),
        selectedLabelTextStyle: TextStyle(color: Color(0xFFB9D0FF)),
        unselectedLabelTextStyle: TextStyle(color: CodexColors.darkSecondary),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: CodexColors.darkSurface,
        surfaceTintColor: Colors.transparent,
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: CodexColors.darkSurface,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          color: CodexColors.darkText,
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
        contentTextStyle: TextStyle(color: CodexColors.darkSecondary),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: CodexColors.darkElevated,
        contentTextStyle: const TextStyle(color: CodexColors.darkText),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      popupMenuTheme: const PopupMenuThemeData(
        color: CodexColors.darkElevated,
        textStyle: TextStyle(color: CodexColors.darkText),
      ),
      dropdownMenuTheme: const DropdownMenuThemeData(
        textStyle: TextStyle(color: CodexColors.darkText),
      ),
      tooltipTheme: const TooltipThemeData(
        decoration: BoxDecoration(
          color: CodexColors.darkElevated,
          borderRadius: BorderRadius.all(Radius.circular(8)),
        ),
        textStyle: TextStyle(color: CodexColors.darkText),
      ),
    );
  }

  static ThemeData get light => ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    scaffoldBackgroundColor: CodexColors.background,
    colorScheme: ColorScheme.fromSeed(
      seedColor: CodexColors.primary,
      brightness: Brightness.light,
    ).copyWith(
      surface: CodexColors.surface,
      onSurface: CodexColors.text,
      onSurfaceVariant: CodexColors.secondary,
      outline: CodexColors.border,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: CodexColors.surface,
      foregroundColor: CodexColors.text,
      elevation: 0,
      centerTitle: false,
      surfaceTintColor: Colors.transparent,
    ),
    cardTheme: CardThemeData(
      color: CodexColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 5, horizontal: 2),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: CodexColors.border),
      ),
    ),
    textTheme: ThemeData.light().textTheme.apply(
      bodyColor: CodexColors.text,
      displayColor: CodexColors.text,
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
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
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
