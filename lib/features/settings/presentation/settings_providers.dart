import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/providers/core_providers.dart';

final preferredLocaleProvider = StateProvider<String>((ref) => 'ar');
final preferredThemeProvider = StateProvider<String>((ref) => 'light');
final notificationsEnabledProvider = StateProvider<bool>((ref) => true);

class UserPreferences {
  const UserPreferences({
    this.locale = 'ar',
    this.themeMode = 'light',
    this.notificationsEnabled = true,
  });
  final String locale;
  final String themeMode;
  final bool notificationsEnabled;
}

final userPreferencesProvider = FutureProvider<UserPreferences>((ref) async {
  final client = ref.watch(supabaseClientProvider);
  final session = ref.watch(sessionUserProvider).valueOrNull;
  final uid = session?.id ?? client?.auth.currentUser?.id;
  if (client == null || uid == null) return const UserPreferences();
  try {
    final row = await client.from('user_preferences')
        .select('locale,theme_mode,notifications_enabled')
        .eq('firebase_uid', uid)
        .maybeSingle();
    if (row == null) return const UserPreferences();
    final locale = row['locale'] == 'en' ? 'en' : 'ar';
    final theme = switch (row['theme_mode']) {
      'dark' => 'dark',
      'system' => 'system',
      _ => 'light',
    };
    return UserPreferences(
      locale: locale,
      themeMode: theme,
      notificationsEnabled: row['notifications_enabled'] as bool? ?? true,
    );
  } catch (error, stackTrace) {
    AppLogger.error('User preference loading failed', error, stackTrace);
    rethrow;
  }

});

final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) throw StateError('Supabase is not configured.');
  return SettingsRepository(client);
});

class SettingsRepository {
  SettingsRepository(this._client);
  final SupabaseClient _client;

  Future<void> save({
    required String locale,
    required String themeMode,
    required bool notificationsEnabled,
  }) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw const AuthException('يجب تسجيل الدخول أولاً.');
    await _client.from('user_preferences').upsert({
      'firebase_uid': uid,
      'locale': locale,
      'theme_mode': themeMode,
      'notifications_enabled': notificationsEnabled,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, onConflict: 'firebase_uid');
  }
}
