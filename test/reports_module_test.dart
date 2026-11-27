import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:codex_system/features/clients/data/clients_repository.dart';
import 'package:codex_system/features/clients/domain/client.dart';
import 'package:codex_system/features/clients/presentation/clients_providers.dart';
import 'package:codex_system/features/crm/data/crm_repository.dart';
import 'package:codex_system/features/crm/domain/crm_activity.dart';
import 'package:codex_system/features/crm/presentation/crm_providers.dart';
import 'package:codex_system/features/reports/presentation/reports_page.dart';
import 'package:codex_system/features/tasks/data/tasks_repository.dart';
import 'package:codex_system/features/tasks/domain/task_item.dart';
import 'package:codex_system/features/tasks/presentation/tasks_providers.dart';

void main() {
  test('client statuses represent CRM lifecycle, not product sales', () {
    expect(ClientStatus.values, contains(ClientStatus.newLead));
    expect(ClientStatus.values, contains(ClientStatus.converted));
  });

  test('task status and priority are available for operational KPIs', () {
    final task = TaskItem(id: 't1', title: 'متابعة عميل', description: '', status: TaskStatus.done, priority: TaskPriority.high, dueAt: DateTime(2026, 11, 20));
    expect(task.status, TaskStatus.done);
    expect(task.priorityLabel, 'عالية');
  });

  testWidgets('reports show repository-backed KPIs and filter the task register', (tester) async {
    final now = DateTime.now();
    final tasks = [
      TaskItem(id: 'done', title: 'Completed delivery', description: '', status: TaskStatus.done, priority: TaskPriority.high),
      TaskItem(id: 'open', title: 'Open follow-up', description: '', status: TaskStatus.todo, priority: TaskPriority.urgent, dueAt: now.subtract(const Duration(days: 2))),
      TaskItem(id: 'today', title: 'Today review', description: '', status: TaskStatus.inProgress, priority: TaskPriority.medium, dueAt: now),
    ];
    final activities = [
      CrmActivity(id: 'a1', clientId: 'c1', clientName: 'Client One', title: 'Follow up', description: '', type: CrmActivityType.followUp, createdAt: now, status: CrmFollowUpStatus.pending),
      CrmActivity(id: 'a2', clientId: 'c1', clientName: 'Client One', title: 'Completed follow up', description: '', type: CrmActivityType.followUp, createdAt: now, status: CrmFollowUpStatus.completed),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clientsRepositoryProvider.overrideWithValue(_FakeClientsRepository()),
          tasksRepositoryProvider.overrideWithValue(_FakeTasksRepository(tasks)),
          crmRepositoryProvider.overrideWithValue(_FakeCrmRepository(activities)),
        ],
        child: const MaterialApp(
          locale: Locale('en'),
          supportedLocales: [Locale('en'), Locale('ar')],
          localizationsDelegates: [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: ReportsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Clients'), findsOneWidget);
    expect(find.text('Completed tasks'), findsOneWidget);
    expect(find.text('Overdue tasks'), findsOneWidget);
    expect(find.text('Pending follow-ups'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Open follow-up'),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Open follow-up'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Completed delivery'),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Completed delivery'), findsOneWidget);

    await tester.drag(find.byType(Scrollable).first, const Offset(0, -1600));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Completed'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Completed delivery'),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Completed delivery'), findsOneWidget);
    expect(find.text('Open follow-up'), findsNothing);
    expect(find.text('Today review'), findsNothing);
  });
}

class _FakeClientsRepository implements ClientsRepository {
  @override
  Future<List<Client>> getClients() async => [
    const Client(id: 'c1', name: 'Client One', company: '', phone: '', email: '', status: ClientStatus.newLead, notes: ''),
  ];
  @override
  Future<void> saveClient(Client client) async {}
  @override
  Future<void> deleteClient(String id) async {}
}

class _FakeTasksRepository implements TasksRepository {
  _FakeTasksRepository(this.tasks);
  final List<TaskItem> tasks;
  @override
  Future<List<TaskItem>> getTasks() async => tasks;
  @override
  Future<void> saveTask(TaskItem task) async {}
  @override
  Future<void> deleteTask(String id) async {}
}

class _FakeCrmRepository implements CrmRepository {
  _FakeCrmRepository(this.activities);
  final List<CrmActivity> activities;
  @override
  Future<List<CrmActivity>> getActivities({String? clientId}) async => activities;
  @override
  Future<void> saveActivity(CrmActivity activity) async {}
  @override
  Future<void> deleteActivity(String id) async {}
}
