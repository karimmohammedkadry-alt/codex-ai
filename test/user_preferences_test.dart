import 'package:flutter_test/flutter_test.dart';
import 'package:codex_system/core/repositories/user_preferences_repository.dart';

void main() {
  group('CodexUserPreferences', () {
    test('uses safe defaults when no saved row exists', () {
      expect(CodexUserPreferences.defaults.locale, 'ar');
      expect(CodexUserPreferences.defaults.themeMode, 'light');
      expect(CodexUserPreferences.defaults.notificationsEnabled, isTrue);
    });

    test('parses supported values from Supabase', () {
      final value = CodexUserPreferences.fromMap({
        'locale': 'en',
        'theme_mode': 'dark',
        'notifications_enabled': false,
      });

      expect(value.locale, 'en');
      expect(value.themeMode, 'dark');
      expect(value.notificationsEnabled, isFalse);
    });

    test('falls back for invalid database preference values', () {
      final value = CodexUserPreferences.fromMap({
        'locale': 'fr',
        'theme_mode': 'neon',
        'notifications_enabled': null,
      });

      expect(value.locale, 'ar');
      expect(value.themeMode, 'light');
      expect(value.notificationsEnabled, isTrue);
    });

    test('copyWith changes one setting without losing the others', () {
      final value = CodexUserPreferences.defaults.copyWith(
        themeMode: 'system',
      );

      expect(value.themeMode, 'system');
      expect(value.locale, 'ar');
      expect(value.notificationsEnabled, isTrue);
    });

    test('serializes the authenticated owner id and persisted fields', () {
      final map = CodexUserPreferences(
        locale: 'ar',
        themeMode: 'dark',
        notificationsEnabled: false,
      ).toMap('auth-user-id');

      expect(map['firebase_uid'], 'auth-user-id');
      expect(map['locale'], 'ar');
      expect(map['theme_mode'], 'dark');
      expect(map['notifications_enabled'], isFalse);
      expect(DateTime.tryParse(map['updated_at'] as String), isNotNull);
    });
  });
}
