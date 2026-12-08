import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/router/app_router.dart';
import '../core/theme/codex_theme.dart';
import '../features/settings/presentation/settings_providers.dart';


class CodexApp extends ConsumerWidget {
  const CodexApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(userPreferencesProvider, (_, next) {
      next.whenData((preferences) {
        if (ref.read(preferredLocaleProvider) != preferences.locale) {
          ref.read(preferredLocaleProvider.notifier).state = preferences.locale;
        }
        if (ref.read(preferredThemeProvider) != preferences.themeMode) {
          ref.read(preferredThemeProvider.notifier).state = preferences.themeMode;
        }
        if (ref.read(notificationsEnabledProvider) != preferences.notificationsEnabled) {
          ref.read(notificationsEnabledProvider.notifier).state = preferences.notificationsEnabled;
        }
      });
    });
    ref.watch(userPreferencesProvider);
    final themePreference = ref.watch(preferredThemeProvider);
    final localePreference = ref.watch(preferredLocaleProvider);
    return MaterialApp.router(
      title: 'C O ᗪ Ξ X System',
      debugShowCheckedModeBanner: false,
      theme: CodexTheme.light,
      darkTheme: CodexTheme.dark,
      themeMode: themePreference == 'dark' ? ThemeMode.dark : themePreference == 'system' ? ThemeMode.system : ThemeMode.light,
      routerConfig: ref.watch(appRouterProvider),
      locale: Locale(localePreference),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
    );
  }
}
