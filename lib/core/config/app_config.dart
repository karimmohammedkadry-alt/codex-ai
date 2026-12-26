import 'package:flutter/foundation.dart';

/// Public application configuration. Never place private credentials here.
class AppConfig {
  AppConfig._();
  static const appName = 'C O ᗪ Ξ X System';
  static const appVersion = '2.0.0+1';
  static const defaultLocale = 'ar';
  static const supportEnglish = true;
  static const environment = String.fromEnvironment('APP_ENV', defaultValue: 'development');
  static const updateManifestUrl = String.fromEnvironment('CODEX_UPDATE_MANIFEST_URL', defaultValue: 'https://api.github.com/repos/karimmohammedkadry-alt/codex-ai/releases/latest');
  static const campaignOverride = String.fromEnvironment('CODEX_CAMPAIGN', defaultValue: 'auto');
  static bool get isProduction => environment.toLowerCase() == 'production';
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabasePublishableKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY', defaultValue: String.fromEnvironment('SUPABASE_ANON_KEY'));
  static bool get hasSupabaseConfig => supabaseUrl.startsWith('https://') && supabasePublishableKey.isNotEmpty;
  static bool get isDebugBuild => kDebugMode;
}
