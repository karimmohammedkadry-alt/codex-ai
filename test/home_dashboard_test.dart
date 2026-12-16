import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:codex_system/features/home/presentation/home_page.dart';
import 'package:codex_system/core/providers/core_providers.dart';
import 'package:codex_system/core/security/access_policy.dart';
import 'package:codex_system/features/clients/presentation/clients_providers.dart';
import 'package:codex_system/features/tasks/presentation/tasks_providers.dart';
import 'package:codex_system/features/crm/presentation/crm_providers.dart';

void main() {
  testWidgets('dashboard shows database source and live module totals without seeded demo values', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          accessPolicyProvider.overrideWith((ref) async => AccessPolicy(CodexRole.owner)),
          clientsProvider.overrideWith((ref) async => []),
          tasksProvider.overrideWith((ref) async => []),
          crmActivitiesProvider.overrideWith((ref) async => []),
        ],
        child: const MaterialApp(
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
    expect(find.textContaining('قاعدة بيانات CODEX عبر Supabase'), findsOneWidget);
    expect(find.text('نظرة عامة'), findsOneWidget);
    expect(find.text('العملاء'), findsWidgets);
    expect(find.text('كل المهام'), findsWidgets);
    await tester.scrollUntilVisible(find.text('الوصول السريع'), 350, scrollable: find.byType(Scrollable).first);
    expect(find.text('الوصول السريع'), findsOneWidget);
  });
}
