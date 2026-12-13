import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/router/app_router.dart';
import '../core/theme/codex_theme.dart';
import '../core/widgets/codex_loading_skeleton.dart';
import '../features/settings/presentation/settings_providers.dart';
import '../features/settings/presentation/app_lock_guard.dart';


class CodexApp extends ConsumerWidget {
  const CodexApp({this.startupFailed = false, this.onRetryStartup, super.key});

  final bool startupFailed;
  final VoidCallback? onRetryStartup;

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
      builder: (context, child) => AppLockGuard(child: Stack(
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween<Offset>(begin: const Offset(0, .012), end: Offset.zero).animate(animation),
                child: child,
              ),
            ),
            child: child ?? const CodexLoadingSkeleton(
              key: ValueKey('codex-router-loading'),
              title: 'CODEX SYSTEM',
              subtitle: 'جارٍ تجهيز الصفحة…',
            ),
          ),
          if (startupFailed)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Material(
                    elevation: 8,
                    color: const Color(0xFF713B12),
                    borderRadius: BorderRadius.circular(14),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      child: Row(children: [
                        const Icon(Icons.cloud_off_rounded, color: Colors.white),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'تعذر الاتصال بخدمة البيانات. يمكنك استخدام الصفحات العامة وإعادة المحاولة.',
                            style: TextStyle(color: Colors.white, fontSize: 12, height: 1.5),
                          ),
                        ),
                        TextButton(
                          onPressed: onRetryStartup,
                          child: const Text('إعادة المحاولة', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
        ],
      )),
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
