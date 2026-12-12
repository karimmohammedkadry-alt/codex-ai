import 'package:codex_system/app/codex_app.dart';
import 'package:codex_system/core/providers/core_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('offline startup still renders the public landing page', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          supabaseClientProvider.overrideWith((ref) => null),
        ],
        child: const CodexApp(
          startupFailed: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('نظام إدارة الأعمال'), findsOneWidget);
    expect(find.text('تسجيل الدخول'), findsOneWidget);
    expect(
      find.text('تعذر الاتصال بخدمة البيانات. يمكنك استخدام الصفحات العامة وإعادة المحاولة.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
