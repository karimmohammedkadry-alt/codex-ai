import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:codex_system/features/home/presentation/home_page.dart';

void main() {
  testWidgets('dashboard renders core sections without fabricated metrics', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          locale: Locale('ar'),
          supportedLocales: [Locale('ar'), Locale('en')],
          localizationsDelegates: [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: HomePage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Metric cards are in the lazily-built ListView's first viewport.
    expect(find.text('العملاء'), findsWidgets);
    expect(find.text('عملاء محتملون جدد'), findsOneWidget);
    expect(find.text('متابعات معلقة'), findsOneWidget);
    expect(find.text('ملخص الأداء'), findsOneWidget);
    expect(find.text('إجراءات سريعة'), findsOneWidget);
    expect(find.text('مهام اليوم'), findsOneWidget);

    final scrollable = find.descendant(
      of: find.byType(Scaffold),
      matching: find.byType(Scrollable),
    ).first;
    await tester.scrollUntilVisible(find.text('إدارة الفريق'), 300, scrollable: scrollable);
    expect(find.text('إدارة الفريق'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('تنبيهات ذكية'), 300, scrollable: scrollable);
    expect(find.text('تنبيهات ذكية'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('آخر النشاطات'), 300, scrollable: scrollable);
    expect(find.text('آخر النشاطات'), findsOneWidget);
  });
}
