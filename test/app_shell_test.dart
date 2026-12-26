import 'package:codex_system/app/app_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:codex_system/core/providers/core_providers.dart';
import 'package:codex_system/core/security/access_policy.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';

void main() {
  testWidgets('tablet shell groups navigation and preserves access to secondary routes', (tester) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final router = GoRouter(
      initialLocation: '/home',
      routes: [
        ShellRoute(
          builder: (context, state, child) => AppShell(child: child),
          routes: [
            for (final path in [
              '/home', '/clients', '/crm', '/tasks', '/chat', '/erp',
              '/notifications', '/reports', '/profile', '/settings', '/users',
              '/contracts', '/projects', '/knowledge', '/sales', '/automation',
              '/ai', '/integrations', '/infrastructure', '/audit', '/invoices',
              '/targets', '/attendance', '/social',
            ])
              GoRoute(path: path, builder: (context, state) => Scaffold(body: Center(child: Text(path)))),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          accessPolicyProvider.overrideWith((ref) async => AccessPolicy(CodexRole.owner)),
        ],
        child: MaterialApp.router(locale: const Locale('ar'), supportedLocales: const [Locale('ar'), Locale('en')], localizationsDelegates: GlobalMaterialLocalizations.delegates, routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('الرئيسية'), findsOneWidget);
    expect(find.text('الأعمال'), findsOneWidget);
    expect(find.text('التشغيل'), findsOneWidget);
    expect(find.text('السوشيال'), findsNothing);
    expect(find.text('المزيد'), findsOneWidget);

    await tester.tap(find.text('المزيد'));
    await tester.pumpAndSettle();

    expect(find.text('بحث في صفحات النظام'), findsOneWidget);
    expect(find.text('مركز السوشيال'), findsOneWidget);
    await tester.tap(find.text('مركز الأعمال'));
    await tester.pumpAndSettle();
    for (final label in ['CRM والمتابعات', 'المبيعات وعروض الأسعار', 'العقود', 'فواتير العملاء']) {
      expect(find.text(label), findsOneWidget);
    }

    await tester.ensureVisible(find.text('مركز التشغيل'));
    await tester.tap(find.text('مركز التشغيل'));
    await tester.pumpAndSettle();
    for (final label in ['المهام', 'المشروعات', 'قاعدة المعرفة', 'الأتمتة']) {
      expect(find.text(label), findsOneWidget);
    }

    await tester.ensureVisible(find.text('مركز الفريق'));
    await tester.tap(find.text('مركز الفريق'));
    await tester.pumpAndSettle();
    for (final label in ['مركز المحادثات', 'الأهداف والأداء', 'الحضور والانصراف', 'إدارة المستخدمين']) {
      expect(find.text(label), findsOneWidget);
    }

    await tester.ensureVisible(find.text('مركز التحكم'));
    await tester.tap(find.text('مركز التحكم'));
    await tester.pumpAndSettle();
    for (final label in ['المالية والتشغيل', 'التقارير والتحليلات', 'مساعد CODEX', 'تكاملات API', 'مراقبة البنية التحتية', 'سجل المراجعة', 'الإعدادات']) {
      expect(find.text(label), findsOneWidget);
    }

    await tester.ensureVisible(find.text('قاعدة المعرفة'));
    await tester.tap(find.text('قاعدة المعرفة'));
    await tester.pumpAndSettle();
    expect(find.text('/knowledge'), findsOneWidget);
    router.dispose();
  });
  testWidgets('phone shell fits a narrow Android viewport without overflow', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final router = GoRouter(
      initialLocation: '/home',
      routes: [
        ShellRoute(
          builder: (context, state, child) => AppShell(child: child),
          routes: [
            GoRoute(path: '/home', builder: (context, state) => const Scaffold(body: Text('home'))),
            GoRoute(path: '/clients', builder: (context, state) => const Scaffold(body: Text('clients'))),
            GoRoute(path: '/tasks', builder: (context, state) => const Scaffold(body: Text('tasks'))),
            GoRoute(path: '/social', builder: (context, state) => const Scaffold(body: Text('social'))),
          ],
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          accessPolicyProvider.overrideWith((ref) async => AccessPolicy(CodexRole.owner)),
        ],
        child: MaterialApp.router(locale: const Locale('ar'), supportedLocales: const [Locale('ar'), Locale('en')], localizationsDelegates: GlobalMaterialLocalizations.delegates, routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('الرئيسية'), findsOneWidget);
    expect(find.text('الأعمال'), findsOneWidget);
    expect(find.text('التشغيل'), findsOneWidget);
    expect(find.text('السوشيال'), findsNothing);
    expect(find.text('المزيد'), findsOneWidget);
    await tester.tap(find.text('المزيد'));
    await tester.pumpAndSettle();
    expect(find.text('مركز السوشيال'), findsOneWidget);
    expect(tester.takeException(), isNull);
    router.dispose();
  });

  testWidgets('restricted users do not see empty navigation groups', (tester) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final router = GoRouter(
      initialLocation: '/home',
      routes: [
        ShellRoute(
          builder: (context, state, child) => AppShell(child: child),
          routes: [
            GoRoute(path: '/home', builder: (context, state) => const Scaffold(body: Text('home'))),
            GoRoute(path: '/clients', builder: (context, state) => const Scaffold(body: Text('clients'))),
            GoRoute(path: '/sales', builder: (context, state) => const Scaffold(body: Text('sales'))),
            GoRoute(path: '/tasks', builder: (context, state) => const Scaffold(body: Text('tasks'))),
            GoRoute(path: '/social', builder: (context, state) => const Scaffold(body: Text('social'))),
          ],
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          accessPolicyProvider.overrideWith((ref) async => AccessPolicy(
            CodexRole.member,
            overrides: {for (final permission in CodexPermission.values) permission: false},
          )),
        ],
        child: MaterialApp.router(locale: const Locale('ar'), supportedLocales: const [Locale('ar'), Locale('en')], localizationsDelegates: GlobalMaterialLocalizations.delegates, routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('المزيد'));
    await tester.pumpAndSettle();
    expect(find.text('مركز الأعمال'), findsNothing);
    expect(find.text('مركز التشغيل'), findsNothing);
    expect(find.text('مركز الفريق'), findsNothing);
    // Profile access is always available, so the Control group is not empty.
    expect(find.text('مركز التحكم'), findsOneWidget);
    expect(find.text('الملف الشخصي'), findsOneWidget);
    router.dispose();
  });


  testWidgets('desktop shell uses the approved dark sidebar and highlights the active route', (tester) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final router = GoRouter(
      initialLocation: '/clients',
      routes: [
        ShellRoute(
          builder: (context, state, child) => AppShell(child: child),
          routes: [
            GoRoute(path: '/home', builder: (context, state) => const Scaffold(body: Text('home'))),
            GoRoute(path: '/clients', builder: (context, state) => const Scaffold(body: Text('clients'))),
            GoRoute(path: '/sales', builder: (context, state) => const Scaffold(body: Text('sales'))),
          ],
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          accessPolicyProvider.overrideWith((ref) async => AccessPolicy(CodexRole.owner)),
        ],
        child: MaterialApp.router(locale: const Locale('ar'), supportedLocales: const [Locale('ar'), Locale('en')], localizationsDelegates: GlobalMaterialLocalizations.delegates, routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    final sidebar = tester.widgetList<AnimatedContainer>(find.byType(AnimatedContainer)).firstWhere(
      (widget) => widget.decoration is BoxDecoration &&
          (widget.decoration as BoxDecoration).color == const Color(0xFF080A0F),
      orElse: () => throw TestFailure('Premium navy sidebar container was not found'),
    );
    expect((sidebar.decoration as BoxDecoration).color, const Color(0xFF080A0F));
    expect(find.text('clients'), findsOneWidget);
    expect(
      tester.widgetList<ListTile>(find.byType(ListTile)).any((tile) => tile.selected),
      isTrue,
    );

    await tester.tap(find.text('بحث في الصفحات'));
    await tester.pumpAndSettle();
    expect(find.text('بحث في صفحات النظام'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'مبيعات');
    await tester.pumpAndSettle();
    expect(find.text('المبيعات وعروض الأسعار'), findsOneWidget);
    await tester.tap(find.text('المبيعات وعروض الأسعار'));
    await tester.pumpAndSettle();
    expect(find.text('sales'), findsOneWidget);
    router.dispose();
  });


  testWidgets('English mobile shell uses LTR and keeps Social in More', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final router = GoRouter(
      initialLocation: '/home',
      routes: [
        ShellRoute(
          builder: (context, state, child) => AppShell(child: child),
          routes: [
            GoRoute(
              path: '/home',
              builder: (context, state) => Scaffold(
                body: Builder(
                  builder: (context) => Text(
                    Directionality.of(context) == TextDirection.ltr ? 'LTR' : 'RTL',
                  ),
                ),
              ),
            ),
            GoRoute(path: '/clients', builder: (context, state) => const Scaffold(body: Text('clients'))),
            GoRoute(path: '/tasks', builder: (context, state) => const Scaffold(body: Text('tasks'))),
            GoRoute(path: '/social', builder: (context, state) => const Scaffold(body: Text('social'))),
          ],
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          accessPolicyProvider.overrideWith((ref) async => AccessPolicy(CodexRole.owner)),
        ],
        child: MaterialApp.router(
          locale: const Locale('en'),
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('LTR'), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Business'), findsOneWidget);
    expect(find.text('Operations'), findsOneWidget);
    expect(find.text('Team'), findsOneWidget);
    expect(find.text('Social'), findsNothing);
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.text('Social'), findsOneWidget);
    await tester.tap(find.text('Social'));
    await tester.pumpAndSettle();
    expect(find.text('Social hub'), findsOneWidget);
    expect(tester.takeException(), isNull);
    router.dispose();
  });
}
