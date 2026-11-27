import 'package:flutter/foundation.dart';

/// Only public Supabase client configuration belongs in the application.
class AppConfig {
  AppConfig._();
  static const appName = 'C O ᗪ Ξ X System';
  static const appVersion = '2.0.0';
  static const defaultLocale = 'ar';
  static const supportEnglish = true;
  static const environment = String.fromEnvironment('APP_ENV', defaultValue: 'development');
  static bool get isProduction => environment.toLowerCase() == 'production';
  static const dataMode = String.fromEnvironment('CODEX_DATA_MODE', defaultValue: 'supabase');

  /// Demo repositories are opt-in and restricted to non-release, non-production builds.
  static bool get useDemoData =>
      !isProduction && !kReleaseMode && dataMode.toLowerCase().trim() == 'demo';

  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: String.fromEnvironment('SUPABASE_ANON_KEY'),
  );
  static bool get hasSupabaseConfig =>
      supabaseUrl.startsWith('https://') && supabasePublishableKey.isNotEmpty;
  static bool get isDebugBuild => kDebugMode;
}
