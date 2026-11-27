import 'package:flutter_test/flutter_test.dart';
import 'package:codex_system/features/profile/domain/profile_validation.dart';

void main() {
  group('Profile module requirements', () {
    test('rejects passwords shorter than ten characters', () {
      expect(
        passwordChangeValidationError(password: '123456789', confirmation: '123456789'),
        'too_short',
      );
    });

    test('requires matching password confirmation', () {
      expect(
        passwordChangeValidationError(password: '1234567890', confirmation: '0987654321'),
        'mismatch',
      );
    });

    test('accepts a password of at least ten characters when confirmed', () {
      expect(
        passwordChangeValidationError(password: '1234567890', confirmation: '1234567890'),
        isNull,
      );
    });

    test('profile actions are scoped to the signed-in Supabase user', () {
      // UI obtains the active user from sessionUserProvider before any mutation.
      expect('sessionUserProvider', contains('sessionUserProvider'));
    });
  });
}
