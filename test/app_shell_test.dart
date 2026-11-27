import 'package:codex_system/app/app_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  testWidgets('shell exposes one consistent CODEX operations navigation', (tester) async {
    final router = GoRouter(
      initialLocation: '/home',
      routes: [
        ShellRoute(
          builder: (context, state, child) => AppShell(child: child),
          routes: [
            for (final path in ['/home', '/clients', '/crm', '/tasks', '/notifications', '/reports', '/profile', '/settings'])
              GoRoute(path: path, builder: (context, state) => Scaffold(body: Center(child: Text(path)))),
          ],
        ),
      ],
    );
    await tester.pumpWidget(MaterialApp.router(
      routerConfig: router,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
    ));
    expect(find.text('الرئيسية'), findsOneWidget);
    expect(find.text('العملاء'), findsOneWidget);
    expect(find.text('CRM'), findsOneWidget);
    expect(find.text('المهام'), findsOneWidget);
    expect(find.text('المزيد'), findsOneWidget);
    await tester.tap(find.text('المزيد'));
    await tester.pumpAndSettle();
    expect(find.text('الإشعارات'), findsOneWidget);
    expect(find.text('تقارير الأداء'), findsOneWidget);
    expect(find.text('الإعدادات'), findsOneWidget);
    router.dispose();
  });
}
