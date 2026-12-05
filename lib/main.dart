import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/config/app_config.dart';
import 'app/codex_app.dart';
import 'core/logging/app_logger.dart';
import 'features/settings/presentation/settings_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final preferences = await SharedPreferences.getInstance();
  final savedLocale = preferences.getString('codex_locale') ?? 'ar';
  final savedTheme = preferences.getString('codex_theme') ?? 'light';
  final savedNotifications = preferences.getBool('codex_notifications') ?? true;

  var initialized = false;
  if (AppConfig.hasSupabaseConfig) {
    try {
      await Supabase.initialize(
        url: AppConfig.supabaseUrl,
        publishableKey: AppConfig.supabasePublishableKey,
      );
      initialized = true;
    } catch (error, stackTrace) {
      AppLogger.error('Supabase initialization failed', error, stackTrace);
    }
  }

  AppLogger.info('Startup complete; Supabase=$initialized');
  runApp(
    ProviderScope(
      overrides: [
        preferredLocaleProvider.overrideWith((ref) => savedLocale),
        preferredThemeProvider.overrideWith((ref) => savedTheme),
        notificationsEnabledProvider.overrideWith((ref) => savedNotifications),
      ],
      child: const CodexApp(),
    ),
  );
}
