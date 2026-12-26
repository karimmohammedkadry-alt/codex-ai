import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/router/app_router.dart';
import '../core/theme/codex_theme.dart';
import '../core/widgets/codex_loading_skeleton.dart';
import '../core/updates/codex_update_prompt.dart';
import '../features/settings/presentation/settings_providers.dart';
import '../features/settings/presentation/app_lock_guard.dart';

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
      themeMode: switch (themePreference) {
        'dark' => ThemeMode.dark,
        'system' => ThemeMode.system,
        _ => ThemeMode.light,
      },
      routerConfig: ref.watch(appRouterProvider),
      builder: (context, child) {
        final reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
        return AppLockGuard(
          child: CodexUpdatePrompt(
            child: AnimatedSwitcher(
              duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 220),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: reduceMotion ? Offset.zero : const Offset(0, .012),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              ),
              child: child ?? const CodexLoadingSkeleton(
                key: ValueKey('codex-router-loading'),
                title: 'CODEX SYSTEM',
                subtitle: 'جارٍ تجهيز الصفحة…',
              ),
            ),
          ),
        );
      },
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
