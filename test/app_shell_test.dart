import 'package:codex_system/app/app_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  testWidgets('mobile shell exposes core tabs and keeps secondary pages in More', (tester) async {
    final router = GoRouter(
      initialLocation: '/home',
      routes: [
        ShellRoute(
          builder: (context, state, child) => AppShell(child: child),
          routes: [
            for (final path in ['/home', '/clients', '/crm', '/tasks', '/chat', '/erp', '/notifications', '/reports', '/profile', '/settings', '/users', '/contracts', '/projects', '/knowledge', '/sales', '/automation', '/ai', '/integrations', '/infrastructure', '/audit', '/invoices'])
              GoRoute(path: path, builder: (context, state) => Scaffold(body: Center(child: Text(path)))),
          ],
        ),
      ],
    );
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    expect(find.text('الرئيسية'), findsOneWidget);
    expect(find.text('CRM'), findsOneWidget);
    expect(find.text('Chat'), findsOneWidget);
    expect(find.text('إدارة'), findsOneWidget);
    expect(find.text('المزيد'), findsOneWidget);
    await tester.tap(find.text('المزيد'));
    await tester.pumpAndSettle();
    expect(find.text('العملاء'), findsOneWidget);
    for (final label in [
      'المشروعات',
      'عقود العملاء',
      'قاعدة المعرفة',
      'المبيعات وعروض الأسعار',
      'الأتمتة',
      'مساعد CODEX',
      'تكاملات API',
      'مراقبة البنية التحتية',
      'سجل المراجعة',
      'فواتير العملاء',
      'الإشعارات',
      'التقارير والتحليلات',
      'الإعدادات',
    ]) {
      await tester.scrollUntilVisible(find.text(label), 260, scrollable: find.byType(Scrollable).last);
      expect(find.text(label), findsOneWidget);
    }
    await tester.ensureVisible(find.text('قاعدة المعرفة'));
    await tester.tap(find.text('قاعدة المعرفة'));
    await tester.pumpAndSettle();
    expect(find.text('/knowledge'), findsOneWidget);
    router.dispose();
  });
}
