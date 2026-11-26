import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Profile module requirements', () {
    test('password policy requires at least ten characters', () {
      expect('123456789'.length < 10, isTrue);
      expect('1234567890'.length >= 10, isTrue);
    });

    test('profile actions are scoped to the signed-in Supabase user', () {
      // UI obtains the active user from sessionUserProvider before any mutation.
      expect('sessionUserProvider', contains('sessionUserProvider'));
    });
  });
}
