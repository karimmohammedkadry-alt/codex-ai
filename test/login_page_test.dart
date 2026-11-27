import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:codex_system/features/auth/presentation/login_page.dart';
import 'package:flutter/material.dart';


void main() {
  testWidgets('login contains only username, password and sign-in controls', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: MaterialApp(locale: Locale('ar'), supportedLocales: [Locale('ar'), Locale('en')], home: LoginPage())));
    expect(find.text('اسم المستخدم'), findsWidgets);
    expect(find.text('كلمة المرور'), findsWidgets);
    expect(find.text('تسجيل الدخول'), findsOneWidget);
    expect(find.text('نسيت كلمة المرور؟'), findsNothing);
    expect(find.text('إنشاء حساب'), findsNothing);
    expect(find.textContaining('أدخل إعدادات Supabase'), findsOneWidget);
    final signIn = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(signIn.onPressed, isNull, reason: 'Sign-in must stay disabled until Supabase is configured.');
  });
}
