import 'package:codex_system/features/workspace/presentation/workspace_module_page.dart';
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
  home: WorkspaceModulePage(module: module),
);

void main() {
  testWidgets('all new module pages render localized English content', (tester) async {
    final expected = <WorkspaceModule, String>{
      WorkspaceModule.finance: 'Recent transactions',
      WorkspaceModule.people: 'Team members',
      WorkspaceModule.chat: 'Recent conversations',
      WorkspaceModule.agents: 'Available agents',
    };
    for (final entry in expected.entries) {
      await tester.pumpWidget(_page(entry.key, const Locale('en')));
      await tester.pumpAndSettle();
      expect(find.text(entry.value), findsOneWidget);
      expect(find.text('Sample data only — changes are not persisted in this phase.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('new module pages render Arabic RTL content', (tester) async {
    final expected = <WorkspaceModule, String>{
      WorkspaceModule.finance: 'أحدث الحركات المالية',
      WorkspaceModule.people: 'فريق العمل',
      WorkspaceModule.chat: 'المحادثات الأخيرة',
      WorkspaceModule.agents: 'المساعدون المتاحون',
    };
    for (final entry in expected.entries) {
      await tester.pumpWidget(_page(entry.key, const Locale('ar')));
      await tester.pumpAndSettle();
      expect(find.text(entry.value), findsOneWidget);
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
}
