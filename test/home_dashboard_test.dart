import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:codex_system/features/home/presentation/home_page.dart';
import 'package:codex_system/core/providers/core_providers.dart';
import 'package:codex_system/core/security/access_policy.dart';
import 'package:codex_system/features/clients/presentation/clients_providers.dart';
import 'package:codex_system/features/tasks/presentation/tasks_providers.dart';
import 'package:codex_system/features/tasks/domain/task_item.dart';
import 'package:codex_system/features/crm/presentation/crm_providers.dart';
import 'package:codex_system/features/crm/domain/crm_activity.dart';

void main() {
  testWidgets('dashboard renders the workspace overview without exposing backend implementation details', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          accessPolicyProvider.overrideWith((ref) async => AccessPolicy(CodexRole.owner)),
          clientsProvider.overrideWith((ref) async => []),
          tasksProvider.overrideWith(_EmptyTasksNotifier.new),
          crmActivitiesProvider.overrideWith(_EmptyCrmActivitiesNotifier.new),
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
    expect(find.text('مساحة عملك في مكان واحد'), findsOneWidget);
    expect(find.textContaining('قاعدة بيانات CODEX عبر Supabase'), findsNothing);
    
    expect(find.text('العملاء'), findsWidgets);
    expect(find.text('كل المهام'), findsWidgets);
    await tester.scrollUntilVisible(find.text('الوصول السريع'), 350, scrollable: find.byType(Scrollable).first);
    expect(find.text('الوصول السريع'), findsOneWidget);
  });
}


class _EmptyTasksNotifier extends TasksNotifier {
  @override
  Future<List<TaskItem>> build() async => const <TaskItem>[];
}

class _EmptyCrmActivitiesNotifier extends CrmActivitiesNotifier {
  @override
  Future<List<CrmActivity>> build() async => const <CrmActivity>[];
}
