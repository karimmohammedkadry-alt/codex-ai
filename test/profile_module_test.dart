import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../lib/features/profile/presentation/profile_page.dart';

void main() {
  group('Profile module', () {
    test('password validation enforces the same minimum used by the form', () {
      expect(isValidProfilePassword('12345678901'), isFalse);
      expect(isValidProfilePassword('123456789012'), isTrue);
      expect(isValidProfilePassword('long-password'), isTrue);
      expect(isValidProfilePassword(''), isFalse);
    });

    testWidgets('renders profile details supplied by the authenticated profile provider', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentProfileProvider.overrideWith((ref) async => {
              'full_name': 'Test Profile Owner',
              'username': 'profile_owner',
              'role': 'owner',
              'job_title': 'Company Owner',
              'department': 'Management',
              'is_active': true,
            }),
          ],
          child: const MaterialApp(home: ProfilePage()),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Test Profile Owner'), findsWidgets);
      expect(find.text('@profile_owner'), findsWidgets);
      // MaterialApp's default test locale is English; the profile role is localized.
      expect(find.text('System owner'), findsWidgets);
      expect(find.text('Company Owner'), findsWidgets);
      expect(find.text('Management'), findsWidgets);
    });
  });
}
