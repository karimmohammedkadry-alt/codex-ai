import 'package:codex_system/app/app_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

GoRouter _router() => GoRouter(
  initialLocation: '/home',
  routes: [
    ShellRoute(
      builder: (context, state, child) => AppShell(child: child),
      routes: [
        for (final path in ['/home', '/clients', '/crm', '/tasks'])
          GoRoute(path: path, builder: (context, state) => Scaffold(body: Center(child: Text(path)))),
      ],
    ),
  ],
);

Future<void> _pumpAtWidth(WidgetTester tester, {required double width, required String locale}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  final router = _router();
  await tester.pumpWidget(MaterialApp.router(
    routerConfig: router,
    locale: Locale(locale),
    supportedLocales: const [Locale('en'), Locale('ar')],
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
  ));
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull, reason: 'No layout exception at width $width in $locale');
  router.dispose();
  tester.view.resetPhysicalSize();
  tester.view.resetDevicePixelRatio();
}

void main() {
  group('Responsive shell layout QA', () {
    for (final width in [320.0, 360.0, 600.0, 899.0]) {
      testWidgets('uses compact navigation without overflow at ${width.toInt()}px in Arabic RTL', (tester) async {
        await _pumpAtWidth(tester, width: width, locale: 'ar');
        expect(find.byType(NavigationBar), findsOneWidget);
        expect(find.byType(NavigationRail), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('uses compact navigation without overflow at ${width.toInt()}px in English LTR', (tester) async {
        await _pumpAtWidth(tester, width: width, locale: 'en');
        expect(find.byType(NavigationBar), findsOneWidget);
        expect(find.byType(NavigationRail), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }

    for (final width in [900.0, 1200.0, 1440.0]) {
      testWidgets('uses wide navigation without overflow at ${width.toInt()}px in Arabic RTL', (tester) async {
        await _pumpAtWidth(tester, width: width, locale: 'ar');
        expect(find.byType(NavigationRail), findsOneWidget);
        expect(find.byType(NavigationBar), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('uses wide navigation without overflow at ${width.toInt()}px in English LTR', (tester) async {
        await _pumpAtWidth(tester, width: width, locale: 'en');
        expect(find.byType(NavigationRail), findsOneWidget);
        expect(find.byType(NavigationBar), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
