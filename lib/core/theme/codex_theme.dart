import 'package:flutter/material.dart';

class CodexColors {
  CodexColors._();
  static const primary = Color(0xFF2563EB);
  static const primaryDark = Color(0xFF1D4ED8);
  // Deep blue-gray brand surfaces; avoid pure black for a calmer premium UI.
  static const navy = Color(0xFF1C2A3D);
  static const background = Color(0xFFF7F9FC);
  static const surface = Colors.white;
  static const text = Color(0xFF111827);
  static const secondary = Color(0xFF64748B);
  static const border = Color(0xFFE2E8F0);
  static const success = Color(0xFF15803D);
  static const warning = Color(0xFFD97706);
  static const danger = Color(0xFFDC2626);

  // Shared layout tokens for the Premium Corporate design system.
  static const sidebar = navy;
  static const sidebarBorder = Color(0xFF34465E);
  static const sidebarText = Color(0xFFD0DBE8);
  static const sidebarSelected = Color(0xFF294568);
  static const sidebarAccent = Color(0xFF9CCBFF);
  static const surfaceSoft = Color(0xFFF1F5F9);
  static const surfaceMuted = Color(0xFFF8FAFC);
  static const blueTint = Color(0xFFEFF6FF);
  static const blueBorder = Color(0xFFDBEAFE);
  // AA-readable muted text on white and soft-gray surfaces (4.5:1+).
  static const textMuted = Color(0xFF64748B);
  static const shadowSoft = Color(0x0A152638);
  static const shadowCard = Color(0x10152638);
  static const contentMaxWidth = 1600.0;
  static const desktopSidebarWidth = 264.0;
  static const desktopSidebarCollapsedWidth = 76.0;
  static const topBarHeight = 70.0;
  static const mobileTapTarget = 44.0;
  static const spacingXs = 4.0;
  static const spacingSm = 8.0;
  static const spacingMd = 12.0;
  static const spacingLg = 16.0;
  static const spacingXl = 24.0;
  static const radiusSm = 10.0;
  static const radiusMd = 14.0;
  static const radiusLg = 18.0;
}

class CodexTheme {
  CodexTheme._();

  static ThemeData get light {
    final scheme = ColorScheme.fromSeed(seedColor: CodexColors.primary, brightness: Brightness.light)
        .copyWith(primary: CodexColors.primary, secondary: const Color(0xFF20A7E8), surface: Colors.white, onSurface: CodexColors.text, error: CodexColors.danger);
    final base = ThemeData(useMaterial3: true, fontFamily: 'NotoNaskhArabic', colorScheme: scheme, scaffoldBackgroundColor: CodexColors.background, visualDensity: VisualDensity.standard);
    return base.copyWith(
      appBarTheme: const AppBarTheme(backgroundColor: Colors.white, foregroundColor: CodexColors.text, elevation: 0, scrolledUnderElevation: 0, surfaceTintColor: Colors.transparent, toolbarHeight: 70, titleTextStyle: TextStyle(color: CodexColors.text, fontSize: 18, fontWeight: FontWeight.w900, letterSpacing: -.25)),
      cardTheme: CardThemeData(color: Colors.white, elevation: 0, shadowColor: CodexColors.shadowCard, surfaceTintColor: Colors.transparent, margin: const EdgeInsets.symmetric(vertical: 5, horizontal: 0), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(CodexColors.radiusLg), side: const BorderSide(color: CodexColors.border, width: 1))),
      dividerColor: CodexColors.border,
      textTheme: base.textTheme.copyWith(
        headlineLarge: const TextStyle(fontSize: 30, height: 1.2, fontWeight: FontWeight.w900, color: CodexColors.text),
        headlineMedium: const TextStyle(fontSize: 25, height: 1.25, fontWeight: FontWeight.w900, color: CodexColors.text),
        headlineSmall: const TextStyle(fontSize: 21, height: 1.3, fontWeight: FontWeight.w800, color: CodexColors.text),
        titleLarge: const TextStyle(fontSize: 18, height: 1.35, fontWeight: FontWeight.w800, color: CodexColors.text),
        titleMedium: const TextStyle(fontSize: 15, height: 1.4, fontWeight: FontWeight.w700, color: CodexColors.text),
        bodyLarge: const TextStyle(fontSize: 14, height: 1.55, color: CodexColors.text),
        bodyMedium: const TextStyle(fontSize: 13, height: 1.55, color: CodexColors.text),
        bodySmall: const TextStyle(fontSize: 11, height: 1.5, color: CodexColors.secondary),
      ),
      filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: const Size(0, 48), padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13), backgroundColor: CodexColors.primary, foregroundColor: Colors.white, textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(CodexColors.radiusMd)))),
      outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46), foregroundColor: CodexColors.primary, side: const BorderSide(color: CodexColors.border), textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(CodexColors.radiusMd)))),
      inputDecorationTheme: InputDecorationTheme(filled: true, fillColor: CodexColors.surfaceMuted, contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16), labelStyle: const TextStyle(fontSize: 13, color: CodexColors.secondary), hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)), border: OutlineInputBorder(borderRadius: BorderRadius.circular(CodexColors.radiusMd), borderSide: const BorderSide(color: CodexColors.border)), enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(CodexColors.radiusMd), borderSide: const BorderSide(color: CodexColors.border)), focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(CodexColors.radiusMd), borderSide: const BorderSide(color: CodexColors.primary, width: 1.6)), errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(CodexColors.radiusMd), borderSide: const BorderSide(color: CodexColors.danger))),
      snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(CodexColors.radiusMd))),
      dialogTheme: DialogThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)), surfaceTintColor: Colors.transparent),
      navigationBarTheme: NavigationBarThemeData(height: 70, backgroundColor: Colors.white, indicatorColor: CodexColors.primary.withOpacity(.11), labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(fontSize: 10, fontWeight: states.contains(WidgetState.selected) ? FontWeight.w900 : FontWeight.w600, color: states.contains(WidgetState.selected) ? CodexColors.primary : CodexColors.secondary))),
      navigationRailTheme: const NavigationRailThemeData(backgroundColor: Colors.white, selectedIconTheme: IconThemeData(color: CodexColors.primary), unselectedIconTheme: IconThemeData(color: CodexColors.secondary), selectedLabelTextStyle: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: CodexColors.primary), unselectedLabelTextStyle: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: CodexColors.secondary)),
    );
  }

  // Soft charcoal / blue-gray dark palette: avoid pure black while keeping
  // clear surface hierarchy and accessible text contrast.
  static ThemeData get dark {
    const canvas = Color(0xFF182334);
    const surface = Color(0xFF202E42);
    const elevated = Color(0xFF27384F);
    const outline = Color(0xFF3B506B);
    const primary = Color(0xFF78B7FF);
    const secondary = Color(0xFF55C4D8);
    const foreground = Color(0xFFF1F6FD);
    const muted = Color(0xFFB5C3D5);
    final scheme = ColorScheme(
      brightness: Brightness.dark,
      primary: primary,
      onPrimary: const Color(0xFF10243B),
      secondary: secondary,
      onSecondary: const Color(0xFF102B35),
      error: const Color(0xFFFF8585),
      onError: const Color(0xFF3B151A),
      surface: surface,
      onSurface: foreground,
      surfaceContainerLowest: canvas,
      surfaceContainerLow: const Color(0xFF1C293B),
      surfaceContainer: surface,
      surfaceContainerHigh: elevated,
      surfaceContainerHighest: const Color(0xFF30435C),
      onSurfaceVariant: muted,
      outline: outline,
      outlineVariant: const Color(0xFF344860),
      shadow: const Color(0x660B1727),
      scrim: const Color(0x990B1727),
      inverseSurface: const Color(0xFFEAF1F8),
      onInverseSurface: const Color(0xFF182334),
      inversePrimary: const Color(0xFF2563EB),
      surfaceTint: primary,
    );
    final base = ThemeData(
      useMaterial3: true,
      fontFamily: 'NotoNaskhArabic',
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: canvas,
      visualDensity: VisualDensity.standard,
    );
    return base.copyWith(
      appBarTheme: const AppBarTheme(
        backgroundColor: surface,
        foregroundColor: foreground,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        toolbarHeight: 70,
        titleTextStyle: TextStyle(color: foreground, fontSize: 18, fontWeight: FontWeight.w900),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shadowColor: const Color(0x330B1727),
        surfaceTintColor: Colors.transparent,
        margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(CodexColors.radiusLg),
          side: const BorderSide(color: outline),
        ),
      ),
      dividerColor: outline,
      textTheme: base.textTheme.apply(bodyColor: foreground, displayColor: foreground).copyWith(
        bodySmall: base.textTheme.bodySmall?.copyWith(color: muted),
        labelSmall: base.textTheme.labelSmall?.copyWith(color: muted),
      ),
      iconTheme: const IconThemeData(color: muted),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: elevated,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        hintStyle: const TextStyle(color: muted),
        labelStyle: const TextStyle(color: muted),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(CodexColors.radiusMd), borderSide: const BorderSide(color: outline)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(CodexColors.radiusMd), borderSide: const BorderSide(color: outline)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(CodexColors.radiusMd), borderSide: const BorderSide(color: primary, width: 1.6)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 48),
          backgroundColor: primary,
          foregroundColor: const Color(0xFF10243B),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(CodexColors.radiusMd)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: primary,
          side: const BorderSide(color: outline),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(CodexColors.radiusMd)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 70,
        backgroundColor: surface,
        indicatorColor: primary.withOpacity(.18),
        labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
          color: states.contains(WidgetState.selected) ? primary : muted,
          fontWeight: states.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w600,
          fontSize: 10,
        )),
      ),
      navigationRailTheme: const NavigationRailThemeData(
        backgroundColor: surface,
        selectedIconTheme: IconThemeData(color: primary),
        unselectedIconTheme: IconThemeData(color: muted),
        selectedLabelTextStyle: TextStyle(color: primary, fontSize: 11, fontWeight: FontWeight.w800),
        unselectedLabelTextStyle: TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.w600),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: elevated,
        selectedColor: primary.withOpacity(.18),
        labelStyle: const TextStyle(color: foreground),
        side: const BorderSide(color: outline),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: elevated,
        contentTextStyle: const TextStyle(color: foreground),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(CodexColors.radiusMd)),
      ),
    );
  }
}
