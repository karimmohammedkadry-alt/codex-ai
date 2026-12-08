import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:codex_system/core/providers/core_providers.dart';
import 'package:codex_system/features/auth/presentation/login_page.dart';

void main() {
  testWidgets('login screen renders the approved CODEX branding and username/password fields', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [supabaseReadyProvider.overrideWith((ref) => false)],
        child: const MaterialApp(home: LoginPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Welcome Back!'), findsOneWidget);
    expect(find.text('Username'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Login'), findsOneWidget);
    expect(find.text('Forgot Password?'), findsNothing);
    expect(find.text('Create Account'), findsNothing);
  });
}
