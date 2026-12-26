import 'package:flutter/material.dart';

/// CODEX visual foundation: white canvas, near-black structure and sky-blue actions.
class CodexColors {
  CodexColors._();

  // Brand
  static const primary = Color(0xFF2563EB);
  static const primaryDark = Color(0xFF1D4ED8);
  static const primarySoft = Color(0xFFEFF6FF);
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
  static const sidebarAccent = Color(0xFF60A5FA);

  // Semantic states
  static const success = Color(0xFF159B72);
  static const successSoft = Color(0xFFE8F8F1);
  static const warning = Color(0xFFE69A27);
  static const warningSoft = Color(0xFFFFF5E5);
  static const danger = Color(0xFFE05252);
  static const dangerSoft = Color(0xFFFFEEEE);
  static const info = Color(0xFF2563EB);
  static const infoSoft = Color(0xFFEFF6FF);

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
      secondary: Color(0xFF60A5FA),
      onSecondary: Color(0xFF06243A),
      error: CodexColors.danger,
      onError: Colors.white,
      surface: Colors.white,
      onSurface: CodexColors.text,
      primaryContainer: CodexColors.primarySoft,
      onPrimaryContainer: Color(0xFF07558C),
      secondaryContainer: Color(0xFFEFF6FF),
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
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: CodexColors.secondary,
          minimumSize: const Size(40, 40),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(CodexColors.radiusSm)),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: CodexColors.secondary,
        textColor: CodexColors.text,
        selectedColor: CodexColors.primaryDark,
        selectedTileColor: CodexColors.primarySoft,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(CodexColors.radiusSm)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
      ),
      expansionTileTheme: const ExpansionTileThemeData(
        iconColor: CodexColors.secondary,
        collapsedIconColor: CodexColors.secondary,
        textColor: CodexColors.text,
        collapsedTextColor: CodexColors.text,
        tilePadding: EdgeInsets.symmetric(horizontal: 16),
        childrenPadding: EdgeInsetsDirectional.only(start: 16, end: 16, bottom: 10),
      ),
      dropdownMenuTheme: const DropdownMenuThemeData(
        textStyle: TextStyle(color: CodexColors.text, fontSize: 13),
        menuStyle: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(Colors.white),
          elevation: WidgetStatePropertyAll(8),
        ),
      ),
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
    const canvas = Color(0xFF0B1220);
    const surface = Color(0xFF142033);
    const elevated = Color(0xFF1B2A40);
    const border = Color(0xFF2B3B52);
    const foreground = Color(0xFFEAF1FB);
    const secondaryText = Color(0xFF9EADC1);
    const accent = Color(0xFF69C7FF);
    const accentDark = Color(0xFF168FD2);

    final scheme = ColorScheme.fromSeed(
      seedColor: CodexColors.primary,
      brightness: Brightness.dark,
    ).copyWith(
      primary: accent,
      onPrimary: const Color(0xFF06243A),
      secondary: const Color(0xFF42B9F5),
      onSecondary: const Color(0xFF06243A),
      surface: surface,
      onSurface: foreground,
      surfaceContainerLowest: const Color(0xFF101A2A),
      surfaceContainerLow: surface,
      surfaceContainer: elevated,
      surfaceContainerHigh: const Color(0xFF22334B),
      surfaceContainerHighest: const Color(0xFF2A3B53),
      outline: const Color(0xFF52647C),
      outlineVariant: border,
      error: const Color(0xFFFF7777),
      onError: const Color(0xFF310B10),
      errorContainer: const Color(0xFF4A202A),
      onErrorContainer: const Color(0xFFFFB7BE),
      primaryContainer: const Color(0xFF15334D),
      onPrimaryContainer: const Color(0xFFB9E5FF),
      secondaryContainer: const Color(0xFF19364B),
      onSecondaryContainer: const Color(0xFFB9E5FF),
      surfaceTint: accent,
      inverseSurface: const Color(0xFFEAF1FB),
      onInverseSurface: canvas,
      inversePrimary: CodexColors.primaryDark,
    );

    final base = ThemeData(
      useMaterial3: true,
      fontFamily: 'NotoNaskhArabic',
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: canvas,
      visualDensity: VisualDensity.standard,
      splashFactory: InkSparkle.splashFactory,
    );

    return base.copyWith(
      appBarTheme: const AppBarTheme(
        backgroundColor: surface,
        foregroundColor: foreground,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        toolbarHeight: 72,
        titleTextStyle: TextStyle(
          color: foreground,
          fontSize: 19,
          fontWeight: FontWeight.w900,
        ),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(CodexColors.radiusLg),
          side: const BorderSide(color: border),
        ),
      ),
      dividerColor: border,
      textTheme: base.textTheme.copyWith(
        displayLarge: const TextStyle(fontSize: 34, height: 1.15, fontWeight: FontWeight.w900, color: foreground, letterSpacing: -.8),
        headlineLarge: const TextStyle(fontSize: 30, height: 1.2, fontWeight: FontWeight.w900, color: foreground, letterSpacing: -.6),
        headlineMedium: const TextStyle(fontSize: 25, height: 1.25, fontWeight: FontWeight.w900, color: foreground, letterSpacing: -.4),
        headlineSmall: const TextStyle(fontSize: 21, height: 1.3, fontWeight: FontWeight.w800, color: foreground),
        titleLarge: const TextStyle(fontSize: 18, height: 1.35, fontWeight: FontWeight.w800, color: foreground),
        titleMedium: const TextStyle(fontSize: 15, height: 1.4, fontWeight: FontWeight.w700, color: foreground),
        titleSmall: const TextStyle(fontSize: 13, height: 1.4, fontWeight: FontWeight.w700, color: foreground),
        bodyLarge: const TextStyle(fontSize: 14, height: 1.6, color: foreground),
        bodyMedium: const TextStyle(fontSize: 13, height: 1.55, color: foreground),
        bodySmall: const TextStyle(fontSize: 11, height: 1.5, color: secondaryText),
        labelLarge: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: foreground),
        labelMedium: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: secondaryText),
      ),
      iconTheme: const IconThemeData(color: secondaryText, size: 21),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: secondaryText,
          minimumSize: const Size(40, 40),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(CodexColors.radiusSm)),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: secondaryText,
        textColor: foreground,
        selectedColor: accent,
        selectedTileColor: const Color(0xFF19364B),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(CodexColors.radiusSm)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
      ),
      expansionTileTheme: const ExpansionTileThemeData(
        iconColor: secondaryText,
        collapsedIconColor: secondaryText,
        textColor: foreground,
        collapsedTextColor: foreground,
        tilePadding: EdgeInsets.symmetric(horizontal: 16),
        childrenPadding: EdgeInsetsDirectional.only(start: 16, end: 16, bottom: 10),
      ),
      dropdownMenuTheme: const DropdownMenuThemeData(
        textStyle: TextStyle(color: foreground, fontSize: 13),
        menuStyle: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(surface),
          elevation: WidgetStatePropertyAll(8),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
          backgroundColor: accentDark,
          foregroundColor: Colors.white,
          disabledBackgroundColor: const Color(0xFF33475C),
          disabledForegroundColor: const Color(0xFF91A2B7),
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(CodexColors.radiusMd)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 46),
          foregroundColor: foreground,
          side: const BorderSide(color: border),
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(CodexColors.radiusMd)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: accent,
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(CodexColors.radiusSm)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: elevated,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        labelStyle: const TextStyle(fontSize: 13, color: secondaryText),
        hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF8293A9)),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(CodexColors.radiusMd), borderSide: const BorderSide(color: border)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(CodexColors.radiusMd), borderSide: const BorderSide(color: border)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(CodexColors.radiusMd), borderSide: const BorderSide(color: accent, width: 1.6)),
        errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(CodexColors.radiusMd), borderSide: const BorderSide(color: Color(0xFFFF7777))),
        focusedErrorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(CodexColors.radiusMd), borderSide: const BorderSide(color: Color(0xFFFF7777), width: 1.5)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xFF26364D),
        contentTextStyle: const TextStyle(color: foreground, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(CodexColors.radiusMd)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: const TextStyle(color: foreground, fontSize: 18, fontWeight: FontWeight.w900),
        contentTextStyle: const TextStyle(color: secondaryText, fontSize: 13, height: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(CodexColors.radiusXl), side: const BorderSide(color: border)),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(color: const Color(0xFF26364D), borderRadius: BorderRadius.circular(8)),
        textStyle: const TextStyle(color: foreground, fontSize: 11),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: elevated,
        selectedColor: const Color(0xFF15334D),
        side: const BorderSide(color: border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        labelStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: secondaryText),
        secondaryLabelStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: accent),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 72,
        backgroundColor: surface,
        indicatorColor: accent.withOpacity(.16),
        labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
          fontSize: 10,
          fontWeight: states.contains(WidgetState.selected) ? FontWeight.w900 : FontWeight.w600,
          color: states.contains(WidgetState.selected) ? accent : secondaryText,
        )),
      ),
      navigationRailTheme: const NavigationRailThemeData(
        backgroundColor: surface,
        selectedIconTheme: IconThemeData(color: accent),
        unselectedIconTheme: IconThemeData(color: secondaryText),
        selectedLabelTextStyle: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: accent),
        unselectedLabelTextStyle: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: secondaryText),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: accent,
        linearTrackColor: Color(0xFF26364D),
      ),
      tabBarTheme: const TabBarThemeData(
        labelColor: accent,
        unselectedLabelColor: secondaryText,
        labelStyle: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
        unselectedLabelStyle: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        indicatorColor: accent,
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: accentDark,
        foregroundColor: Colors.white,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: surface,
        textStyle: const TextStyle(color: foreground, fontSize: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(CodexColors.radiusMd), side: const BorderSide(color: border)),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: surface,
        modalBackgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected) ? accent : secondaryText),
        trackColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected) ? const Color(0xFF24506B) : elevated),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected) ? accentDark : Colors.transparent),
        checkColor: const WidgetStatePropertyAll(Colors.white),
        side: const BorderSide(color: secondaryText),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected) ? accent : secondaryText),
      ),
    );
  }
}
