import 'package:codex_system/app/app_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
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
      locale: const Locale('en'),
      supportedLocales: const [Locale('en'), Locale('ar')],
    ));
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Clients'), findsOneWidget);
    expect(find.text('CRM'), findsOneWidget);
    expect(find.text('Tasks'), findsOneWidget);
    expect(find.text('More'), findsOneWidget);
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.text('Notifications'), findsOneWidget);
    expect(find.text('Reports'), findsOneWidget);
    await tester.drag(find.byType(ListView).last, const Offset(0, -650));
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
    router.dispose();
  });
  testWidgets('shell uses a navigation rail on wide layouts', (tester) async {
    tester.view.physicalSize = const Size(1300, 900);
    tester.view.devicePixelRatio = 1;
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
      locale: const Locale('en'),
      supportedLocales: const [Locale('en'), Locale('ar')],
    ));
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    router.dispose();
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });


  testWidgets('shell localizes navigation and More sheet to Arabic', (tester) async {
    final router = GoRouter(
      initialLocation: '/home',
      routes: [
        ShellRoute(
          builder: (context, state, child) => AppShell(child: child),
          routes: [
            for (final path in ['/home', '/clients', '/crm', '/tasks', '/notifications', '/reports', '/profile', '/settings', '/projects', '/users'])
              GoRoute(path: path, builder: (context, state) => Scaffold(body: Center(child: Text(path)))),
          ],
        ),
      ],
    );
    await tester.pumpWidget(MaterialApp.router(
      routerConfig: router,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('en'), Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
    ));
    expect(find.text('الرئيسية'), findsOneWidget);
    expect(find.text('العملاء'), findsOneWidget);
    expect(find.text('المهام'), findsOneWidget);
    expect(find.text('المزيد'), findsOneWidget);
    await tester.tap(find.text('المزيد'));
    await tester.pumpAndSettle();
    expect(find.text('الإدارة المالية'), findsOneWidget);
    expect(find.text('الموارد البشرية'), findsOneWidget);
    expect(find.text('CODEX Chat'), findsOneWidget);
    expect(find.text('مساعدو CODEX AI'), findsOneWidget);
    await tester.drag(find.byType(ListView).last, const Offset(0, -650));
    await tester.pumpAndSettle();
    expect(find.text('إدارة المستخدمين'), findsOneWidget);
    expect(find.text('الإعدادات'), findsOneWidget);
    router.dispose();
  });


  testWidgets('More menu exposes the new business modules and routes correctly', (tester) async {
    final router = GoRouter(
      initialLocation: '/home',
      routes: [
        ShellRoute(
          builder: (context, state, child) => AppShell(child: child),
          routes: [
            for (final path in ['/home', '/finance', '/people', '/chat', '/agents'])
              GoRoute(path: path, builder: (context, state) => Scaffold(body: Center(child: Text(path)))),
          ],
        ),
      ],
    );
    await tester.pumpWidget(MaterialApp.router(
      routerConfig: router,
      locale: const Locale('en'),
      supportedLocales: const [Locale('en'), Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
    ));
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.text('Finance'), findsOneWidget);
    expect(find.text('Human Resources'), findsOneWidget);
    expect(find.text('CODEX Chat'), findsOneWidget);
    expect(find.text('CODEX AI Agents'), findsOneWidget);
    for (final entry in const [
      ('Finance', '/finance'),
      ('Human Resources', '/people'),
      ('CODEX Chat', '/chat'),
      ('CODEX AI Agents', '/agents'),
    ]) {
      if (router.routeInformationProvider.value.uri.path != '/home') {
        router.go('/home');
        await tester.pumpAndSettle();
        await tester.tap(find.text('More'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text(entry.$1));
      await tester.pumpAndSettle();
      expect(find.text(entry.$2), findsOneWidget, reason: '${entry.$1} should open its registered route');
    }
    router.dispose();
  });

}
