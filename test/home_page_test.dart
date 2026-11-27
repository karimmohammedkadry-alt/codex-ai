import 'package:codex_system/features/clients/presentation/clients_providers.dart';
import 'package:codex_system/features/crm/presentation/crm_providers.dart';
import 'package:codex_system/features/home/presentation/home_page.dart';
import 'package:codex_system/features/tasks/presentation/tasks_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _dashboard(Locale locale) => ProviderScope(
  overrides: [
    clientsProvider.overrideWith((ref) async => []),
    crmActivitiesProvider.overrideWith((ref) async => []),
    tasksProvider.overrideWith((ref) async => []),
  ],
  child: MaterialApp(
    locale: locale,
    supportedLocales: const [Locale('ar'), Locale('en')],
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: const HomePage(),
  ),
);

void main() {
  testWidgets('dashboard displays English copy and resolves its async metrics', (tester) async {
    await tester.pumpWidget(_dashboard(const Locale('en')));
    await tester.pumpAndSettle();

    expect(find.text('Performance overview'), findsOneWidget);
    expect(find.text('Quick actions'), findsOneWidget);
    expect(find.text('Clients'), findsOneWidget);
    expect(find.text('Recent activity'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dashboard displays Arabic copy with RTL direction', (tester) async {
    await tester.pumpWidget(_dashboard(const Locale('ar')));
    await tester.pumpAndSettle();

    expect(find.text('ملخص الأداء'), findsOneWidget);
    expect(find.text('إجراءات سريعة'), findsOneWidget);
    expect(find.text('العملاء'), findsOneWidget);
    expect(find.text('آخر النشاطات'), findsOneWidget);
    expect(find.byWidgetPredicate((widget) =>
      widget is Directionality && widget.textDirection == TextDirection.rtl), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dashboard remains within narrow and wide viewports', (tester) async {
    for (final size in [const Size(360, 800), const Size(800, 900), const Size(1365, 900)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(_dashboard(const Locale('en')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Dashboard overflowed at $size');
    }
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
