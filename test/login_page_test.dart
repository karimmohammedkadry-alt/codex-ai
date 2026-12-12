import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:codex_system/features/auth/presentation/login_page.dart';
import 'package:flutter/material.dart';

void main() {
  testWidgets('login shows only username, password and sign-in controls', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: MaterialApp(home: LoginPage())));
    expect(find.text('اسم المستخدم'), findsOneWidget);
    expect(find.text('كلمة المرور'), findsOneWidget);
    expect(find.text('تسجيل الدخول'), findsOneWidget);
    expect(find.text('Forgot Password?'), findsNothing);
    expect(find.text('Create Account'), findsNothing);
    expect(find.text('خدمة تسجيل الدخول غير متصلة.'), findsOneWidget);
    final signIn = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(signIn.onPressed, isNull, reason: 'Sign-in must stay disabled until Supabase is configured.');
  });
}
