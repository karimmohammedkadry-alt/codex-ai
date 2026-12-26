import 'package:flutter/material.dart';

class CodexColors {
  CodexColors._();
  static const primary = Color(0xFF2563EB);
  static const primaryDark = Color(0xFF1D4ED8);
  static const navy = Color(0xFF080A0F);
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
  static const sidebarBorder = Color(0xFF20242D);
  static const sidebarText = Color(0xFFB7C5D8);
  static const sidebarSelected = Color(0xFF172554);
  static const sidebarAccent = Color(0xFF93B4FF);
  static const surfaceSoft = Color(0xFFF1F5F9);
  static const surfaceMuted = Color(0xFFF8FAFC);
  static const blueTint = Color(0xFFEFF6FF);
  static const blueBorder = Color(0xFFDBEAFE);
  static const textMuted = Color(0xFF94A3B8);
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

  static ThemeData get dark {
    final scheme = ColorScheme.fromSeed(seedColor: CodexColors.primary, brightness: Brightness.dark)
        .copyWith(primary: const Color(0xFF60A5FA), secondary: const Color(0xFF35B9F2), surface: const Color(0xFF172338), onSurface: const Color(0xFFEAF1FB));
    final base = ThemeData(useMaterial3: true, fontFamily: 'NotoNaskhArabic', brightness: Brightness.dark, colorScheme: scheme, scaffoldBackgroundColor: const Color(0xFF0B1220), visualDensity: VisualDensity.standard);
    return base.copyWith(
      appBarTheme: const AppBarTheme(backgroundColor: Color(0xFF111C2E), foregroundColor: Colors.white, elevation: 0, scrolledUnderElevation: 0, surfaceTintColor: Colors.transparent, toolbarHeight: 70, titleTextStyle: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
      cardTheme: CardThemeData(color: const Color(0xFF172338), elevation: 1.2, shadowColor: const Color(0x55000000), surfaceTintColor: Colors.transparent, margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 2), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(CodexColors.radiusLg), side: const BorderSide(color: Color(0xFF26364D)))),
      dividerColor: const Color(0xFF26364D),
      textTheme: base.textTheme.apply(bodyColor: const Color(0xFFEAF1FB), displayColor: const Color(0xFFEAF1FB)),
      inputDecorationTheme: InputDecorationTheme(filled: true, fillColor: const Color(0xFF172338), contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16), border: OutlineInputBorder(borderRadius: BorderRadius.circular(CodexColors.radiusMd)), enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(CodexColors.radiusMd), borderSide: const BorderSide(color: Color(0xFF33445D))), focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(CodexColors.radiusMd), borderSide: const BorderSide(color: Color(0xFF60A5FA), width: 1.6))),
      filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: const Size(0, 48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(CodexColors.radiusMd)))),
      navigationBarTheme: NavigationBarThemeData(height: 70, backgroundColor: const Color(0xFF111C2E), indicatorColor: const Color(0xFF60A5FA).withOpacity(.16)),
    );
  }
}
