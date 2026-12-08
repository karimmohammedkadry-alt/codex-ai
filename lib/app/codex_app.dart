import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/providers/core_providers.dart';
import '../core/repositories/user_preferences_repository.dart';
import '../core/router/app_router.dart';
import '../core/theme/codex_theme.dart';

class CodexApp extends ConsumerWidget {
  const CodexApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final preferences = ref.watch(userPreferencesProvider).valueOrNull ??
        CodexUserPreferences.defaults;
    final themeMode = switch (preferences.themeMode) {
      'dark' => ThemeMode.dark,
      'system' => ThemeMode.system,
      _ => ThemeMode.light,
    };

    // English selection remains unavailable until all feature copy is translated.
    // Keep the actual app locale Arabic so layout direction and visible copy agree.
    return MaterialApp.router(
      title: 'C O ᗪ Ξ X System',
      debugShowCheckedModeBanner: false,
      theme: CodexTheme.light,
      darkTheme: CodexTheme.dark,
      themeMode: themeMode,
      routerConfig: ref.watch(appRouterProvider),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
    );
  }
}
