import 'package:codex_system/features/workspace/presentation/workspace_module_page.dart';
import 'package:codex_system/core/providers/core_providers.dart';
import 'package:codex_system/core/security/access_policy.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _page(WorkspaceModule module, Locale locale) => MaterialApp(
  locale: locale,
  supportedLocales: const [Locale('ar'), Locale('en')],
  localizationsDelegates: const [
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  home: ProviderScope(
    overrides: [
      accessPolicyProvider.overrideWith((ref) async => AccessPolicy(CodexRole.owner)),
    ],
    child: WorkspaceModulePage(module: module),
  ),
);

void main() {
  testWidgets('all module pages render localized English tabs and preview notice', (tester) async {
    final expected = <WorkspaceModule, String>{
      WorkspaceModule.finance: 'Overview',
      WorkspaceModule.people: 'Employees',
      WorkspaceModule.chat: 'Conversations',
      WorkspaceModule.agents: 'Agents',
    };
    for (final entry in expected.entries) {
      await tester.pumpWidget(_page(entry.key, const Locale('en')));
      await tester.pumpAndSettle();
      expect(find.text(entry.value), findsWidgets);
      if (entry.key == WorkspaceModule.people) {
        expect(find.text('Human Resources'), findsOneWidget);
        expect(find.text('Payroll'), findsNothing);
      } else {
        expect(find.textContaining('Frontend preview mode'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('all module pages render Arabic RTL tabs', (tester) async {
    final expected = <WorkspaceModule, String>{
      WorkspaceModule.finance: 'نظرة عامة',
      WorkspaceModule.people: 'الموظفون',
      WorkspaceModule.chat: 'المحادثات',
      WorkspaceModule.agents: 'المساعدون',
    };
    for (final entry in expected.entries) {
      await tester.pumpWidget(_page(entry.key, const Locale('ar')));
      await tester.pumpAndSettle();
      expect(find.text(entry.value), findsWidgets);
      expect(find.byWidgetPredicate((widget) =>
        widget is Directionality && widget.textDirection == TextDirection.rtl), findsWidgets);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('new module layouts fit phone, tablet, and desktop widths', (tester) async {
    for (final size in [const Size(360, 800), const Size(800, 900), const Size(1365, 900)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      for (final module in WorkspaceModule.values) {
        await tester.pumpWidget(_page(module, const Locale('en')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '${module.name} overflowed at $size');
      }
    }
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets('compact mobile layout keeps primary action visible and transaction values readable', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(_page(WorkspaceModule.finance, const Locale('ar')));
    await tester.pumpAndSettle();

    final action = find.byType(OutlinedButton);
    expect(action, findsOneWidget);
    expect(tester.getSize(action).width, greaterThan(300));
    await tester.tap(find.text('الحركات'));
    await tester.pumpAndSettle();
    expect(find.text('12,500 EGP'), findsOneWidget);
    expect(tester.takeException(), isNull);

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
