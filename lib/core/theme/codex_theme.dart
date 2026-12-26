import 'package:flutter/material.dart';

/// CODEX visual foundation: white canvas, near-black structure and sky-blue actions.
class CodexColors {
  CodexColors._();

  // Brand
  static const primary = Color(0xFF159CEB);
  static const primaryDark = Color(0xFF0878C4);
  static const primarySoft = Color(0xFFE8F5FF);
  static const navy = Color(0xFF080D16);
  static const black = Color(0xFF101722);

  // Surfaces and typography
  static const background = Color(0xFFF5F8FC);
  static const surface = Colors.white;
  static const surfaceSoft = Color(0xFFF0F5FA);
  static const text = Color(0xFF101722);
  static const secondary = Color(0xFF68778A);
  static const muted = Color(0xFF93A1B2);
  static const border = Color(0xFFE3EAF2);
  static const divider = Color(0xFFEBF0F5);

  // Navigation
  static const sidebar = navy;
  static const sidebarBorder = Color(0xFF1D2938);
  static const sidebarText = Color(0xFFB8C5D5);
  static const sidebarSelected = Color(0xFF142D43);
  static const sidebarAccent = Color(0xFF54BDFF);

  // Semantic states
  static const success = Color(0xFF159B72);
  static const successSoft = Color(0xFFE8F8F1);
  static const warning = Color(0xFFE69A27);
  static const warningSoft = Color(0xFFFFF5E5);
  static const danger = Color(0xFFE05252);
  static const dangerSoft = Color(0xFFFFEEEE);
  static const info = Color(0xFF159CEB);
  static const infoSoft = Color(0xFFE8F5FF);

  // Layout tokens
  static const spacingXs = 4.0;
  static const spacingSm = 8.0;
  static const spacingMd = 12.0;
  static const spacingLg = 16.0;
  static const spacingXl = 24.0;
  static const spacing2Xl = 32.0;
  static const radiusXs = 8.0;
  static const radiusSm = 11.0;
  static const radiusMd = 15.0;
  static const radiusLg = 20.0;
  static const radiusXl = 26.0;
  static const contentMaxWidth = 1440.0;
}

class CodexTheme {
  CodexTheme._();

  static ThemeData get light {
    const scheme = ColorScheme(
      brightness: Brightness.light,
      primary: CodexColors.primary,
      onPrimary: Colors.white,
      secondary: Color(0xFF39B8F5),
      onSecondary: Color(0xFF06243A),
      error: CodexColors.danger,
      onError: Colors.white,
      surface: Colors.white,
      onSurface: CodexColors.text,
      primaryContainer: CodexColors.primarySoft,
      onPrimaryContainer: Color(0xFF07558C),
      secondaryContainer: Color(0xFFEAF8FF),
      onSecondaryContainer: Color(0xFF075078),
      errorContainer: CodexColors.dangerSoft,
      onErrorContainer: Color(0xFF8E2525),
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: Color(0xFFFAFCFE),
      surfaceContainer: Color(0xFFF5F8FC),
      surfaceContainerHigh: Color(0xFFEDF2F7),
      surfaceContainerHighest: Color(0xFFE5ECF3),
      outline: Color(0xFFCAD5E1),
      outlineVariant: CodexColors.border,
      shadow: Color(0x140B1B2B),
      scrim: Color(0x66080D16),
      inverseSurface: CodexColors.navy,
      onInverseSurface: Colors.white,
      inversePrimary: Color(0xFF8BD3FF),
      surfaceTint: CodexColors.primary,
    );

    final base = ThemeData(
      useMaterial3: true,
      fontFamily: 'NotoNaskhArabic',
      colorScheme: scheme,
      scaffoldBackgroundColor: CodexColors.background,
      visualDensity: VisualDensity.standard,
      splashFactory: InkSparkle.splashFactory,
    );

    return base.copyWith(
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: CodexColors.text,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        toolbarHeight: 72,
        titleTextStyle: TextStyle(
          color: CodexColors.text,
          fontSize: 19,
          fontWeight: FontWeight.w900,
          letterSpacing: -.3,
        ),
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(CodexColors.radiusLg),
          side: const BorderSide(color: CodexColors.border),
        ),
      ),
      dividerColor: CodexColors.divider,
      textTheme: base.textTheme.copyWith(
        displayLarge: const TextStyle(fontSize: 34, height: 1.15, fontWeight: FontWeight.w900, color: CodexColors.text, letterSpacing: -.8),
        headlineLarge: const TextStyle(fontSize: 30, height: 1.2, fontWeight: FontWeight.w900, color: CodexColors.text, letterSpacing: -.6),
        headlineMedium: const TextStyle(fontSize: 25, height: 1.25, fontWeight: FontWeight.w900, color: CodexColors.text, letterSpacing: -.4),
        headlineSmall: const TextStyle(fontSize: 21, height: 1.3, fontWeight: FontWeight.w800, color: CodexColors.text),
        titleLarge: const TextStyle(fontSize: 18, height: 1.35, fontWeight: FontWeight.w800, color: CodexColors.text),
        titleMedium: const TextStyle(fontSize: 15, height: 1.4, fontWeight: FontWeight.w700, color: CodexColors.text),
        titleSmall: const TextStyle(fontSize: 13, height: 1.4, fontWeight: FontWeight.w700, color: CodexColors.text),
        bodyLarge: const TextStyle(fontSize: 14, height: 1.6, color: CodexColors.text),
        bodyMedium: const TextStyle(fontSize: 13, height: 1.55, color: CodexColors.text),
        bodySmall: const TextStyle(fontSize: 11, height: 1.5, color: CodexColors.secondary),
        labelLarge: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
        labelMedium: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
      ),
      iconTheme: const IconThemeData(color: CodexColors.secondary, size: 21),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
          backgroundColor: CodexColors.primary,
          foregroundColor: Colors.white,
          disabledBackgroundColor: const Color(0xFFB7DFF8),
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(CodexColors.radiusMd)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 46),
          foregroundColor: CodexColors.text,
          side: const BorderSide(color: CodexColors.border),
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(CodexColors.radiusMd)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: CodexColors.primaryDark,
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(CodexColors.radiusSm)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFFF8FAFD),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        labelStyle: const TextStyle(fontSize: 13, color: CodexColors.secondary),
        hintStyle: const TextStyle(fontSize: 13, color: CodexColors.muted),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(CodexColors.radiusMd), borderSide: const BorderSide(color: CodexColors.border)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(CodexColors.radiusMd), borderSide: const BorderSide(color: CodexColors.border)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(CodexColors.radiusMd), borderSide: const BorderSide(color: CodexColors.primary, width: 1.6)),
        errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(CodexColors.radiusMd), borderSide: const BorderSide(color: CodexColors.danger)),
        focusedErrorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(CodexColors.radiusMd), borderSide: const BorderSide(color: CodexColors.danger, width: 1.5)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: CodexColors.navy,
        contentTextStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(CodexColors.radiusMd)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(CodexColors.radiusXl)),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(color: CodexColors.navy, borderRadius: BorderRadius.circular(8)),
        textStyle: const TextStyle(color: Colors.white, fontSize: 11),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: CodexColors.surfaceSoft,
        selectedColor: CodexColors.primarySoft,
        side: const BorderSide(color: CodexColors.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        labelStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: CodexColors.secondary),
        secondaryLabelStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: CodexColors.primaryDark),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 72,
        backgroundColor: Colors.white,
        indicatorColor: CodexColors.primary.withOpacity(.12),
        labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
          fontSize: 10,
          fontWeight: states.contains(WidgetState.selected) ? FontWeight.w900 : FontWeight.w600,
          color: states.contains(WidgetState.selected) ? CodexColors.primaryDark : CodexColors.secondary,
        )),
      ),
      navigationRailTheme: const NavigationRailThemeData(
        backgroundColor: Colors.white,
        selectedIconTheme: IconThemeData(color: CodexColors.primary),
        unselectedIconTheme: IconThemeData(color: CodexColors.secondary),
        selectedLabelTextStyle: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: CodexColors.primaryDark),
        unselectedLabelTextStyle: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: CodexColors.secondary),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(color: CodexColors.primary, linearTrackColor: CodexColors.primarySoft),
      tabBarTheme: const TabBarThemeData(
        labelColor: CodexColors.primaryDark,
        unselectedLabelColor: CodexColors.secondary,
        labelStyle: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
        unselectedLabelStyle: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        indicatorColor: CodexColors.primary,
      ),
    );
  }

  static ThemeData get dark {
    final scheme = ColorScheme.fromSeed(seedColor: CodexColors.primary, brightness: Brightness.dark)
        .copyWith(
          primary: const Color(0xFF69C7FF),
          secondary: const Color(0xFF42B9F5),
          surface: const Color(0xFF172338),
          onSurface: const Color(0xFFEAF1FB),
          error: const Color(0xFFFF7777),
        );
    final base = ThemeData(
      useMaterial3: true,
      fontFamily: 'NotoNaskhArabic',
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: const Color(0xFF0B1220),
      visualDensity: VisualDensity.standard,
    );
    return base.copyWith(
      appBarTheme: const AppBarTheme(backgroundColor: Color(0xFF111C2E), foregroundColor: Colors.white, elevation: 0, scrolledUnderElevation: 0, surfaceTintColor: Colors.transparent, toolbarHeight: 72, titleTextStyle: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900)),
      cardTheme: CardThemeData(color: const Color(0xFF172338), elevation: 0, surfaceTintColor: Colors.transparent, margin: EdgeInsets.zero, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(CodexColors.radiusLg), side: const BorderSide(color: Color(0xFF26364D)))),
      dividerColor: const Color(0xFF26364D),
      textTheme: base.textTheme.apply(bodyColor: const Color(0xFFEAF1FB), displayColor: const Color(0xFFEAF1FB)),
      inputDecorationTheme: InputDecorationTheme(filled: true, fillColor: const Color(0xFF172338), contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16), border: OutlineInputBorder(borderRadius: BorderRadius.circular(CodexColors.radiusMd)), enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(CodexColors.radiusMd), borderSide: const BorderSide(color: Color(0xFF33445D))), focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(CodexColors.radiusMd), borderSide: const BorderSide(color: Color(0xFF69C7FF), width: 1.6))),
      filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: const Size(0, 48), backgroundColor: const Color(0xFF168FD2), foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(CodexColors.radiusMd)))),
      navigationBarTheme: NavigationBarThemeData(height: 72, backgroundColor: const Color(0xFF111C2E), indicatorColor: const Color(0xFF69C7FF).withOpacity(.16)),
      progressIndicatorTheme: const ProgressIndicatorThemeData(color: Color(0xFF69C7FF)),
    );
  }
}
