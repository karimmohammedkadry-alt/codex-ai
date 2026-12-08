import 'package:supabase_flutter/supabase_flutter.dart';

/// Preferences persisted per authenticated CODEX user.
class CodexUserPreferences {
  const CodexUserPreferences({
    this.locale = 'ar',
    this.themeMode = 'light',
    this.notificationsEnabled = true,
  });

  static const defaults = CodexUserPreferences();
  static const supportedThemeModes = {'light', 'dark', 'system'};

  final String locale;
  final String themeMode;
  final bool notificationsEnabled;

  factory CodexUserPreferences.fromMap(Map<String, dynamic> map) {
    final requestedTheme = map['theme_mode'] as String? ?? 'light';
    return CodexUserPreferences(
      locale: map['locale'] == 'en' ? 'en' : 'ar',
      themeMode: supportedThemeModes.contains(requestedTheme)
          ? requestedTheme
          : 'light',
      notificationsEnabled: map['notifications_enabled'] as bool? ?? true,
    );
  }

  CodexUserPreferences copyWith({
    String? locale,
    String? themeMode,
    bool? notificationsEnabled,
  }) {
    return CodexUserPreferences(
      locale: locale ?? this.locale,
      themeMode: themeMode ?? this.themeMode,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
    );
  }

  Map<String, dynamic> toMap(String userId) => {
        'firebase_uid': userId,
        'locale': locale,
        'theme_mode': themeMode,
        'notifications_enabled': notificationsEnabled,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };
}

class UserPreferencesRepository {
  UserPreferencesRepository(this._client);

  final SupabaseClient _client;

  Future<CodexUserPreferences> load(String userId) async {
    final row = await _client
        .from('user_preferences')
        .select('locale,theme_mode,notifications_enabled')
        .eq('firebase_uid', userId)
        .maybeSingle();

    if (row == null) return CodexUserPreferences.defaults;
    return CodexUserPreferences.fromMap(row);
  }

  Future<void> save(String userId, CodexUserPreferences preferences) async {
    if (userId.isEmpty) {
      throw ArgumentError.value(userId, 'userId', 'An authenticated user is required.');
    }
    if (!CodexUserPreferences.supportedThemeModes
        .contains(preferences.themeMode)) {
      throw ArgumentError.value(preferences.themeMode, 'themeMode');
    }
    if (!{'ar', 'en'}.contains(preferences.locale)) {
      throw ArgumentError.value(preferences.locale, 'locale');
    }

    await _client.from('user_preferences').upsert(
          preferences.toMap(userId),
          onConflict: 'firebase_uid',
        );
  }
}
