import 'package:flutter_test/flutter_test.dart';
import 'package:codex_system/features/clients/data/demo_clients_repository.dart';
import 'package:codex_system/features/crm/data/demo_crm_repository.dart';
import 'package:codex_system/features/crm/domain/crm_activity.dart';
import 'package:codex_system/features/clients/domain/client.dart';
import 'package:codex_system/features/notifications/data/demo_notifications_repository.dart';
import 'package:codex_system/features/projects/data/demo_projects_repository.dart';
import 'package:codex_system/features/projects/domain/project.dart';
import 'package:codex_system/features/tasks/data/demo_tasks_repository.dart';
import 'package:codex_system/features/tasks/domain/task_item.dart';

void main() {
  group('Local demo repositories', () {
    test('clients support read, create, update, and delete in memory', () async {
      final repository = DemoClientsRepository();
      expect((await repository.getClients()).single.id, 'demo-client-001');
      const client = Client(
        id: 'client-local-1',
        name: 'اختبار',
        company: '',
        phone: '',
        email: '',
        status: ClientStatus.newLead,
        notes: '',
      );
      await repository.saveClient(client);
      expect((await repository.getClients()).any((item) => item.id == client.id), isTrue);
      await repository.deleteClient(client.id);
      expect((await repository.getClients()).any((item) => item.id == client.id), isFalse);
    });

    test('tasks support read and create in memory', () async {
      final repository = DemoTasksRepository();
      final task = TaskItem(
        id: 'task-local-1',
        title: 'اختبار',
        description: '',
        status: TaskStatus.todo,
        priority: TaskPriority.low,
      );
      await repository.saveTask(task);
      expect((await repository.getTasks()).any((item) => item.id == task.id), isTrue);
    });

    test('projects support read and create in memory', () async {
      final repository = DemoProjectsRepository();
      const project = CodexProject(id: 'project-local-1', name: 'اختبار');
      await repository.saveProject(project);
      expect((await repository.getProjects()).any((item) => item.id == project.id), isTrue);
    });

    test('CRM activities support read, create, and delete in memory', () async {
      final repository = DemoCrmRepository();
      expect((await repository.getActivities()).single.id, 'demo-crm-activity-001');
      final activity = CrmActivity(
        id: 'crm-local-1',
        clientId: 'demo-client-001',
        clientName: 'عميل تجريبي',
        title: 'اختبار',
        description: '',
        type: CrmActivityType.note,
        createdAt: DateTime.now(),
      );
      await repository.saveActivity(activity);
      expect((await repository.getActivities()).any((item) => item.id == activity.id), isTrue);
      await repository.deleteActivity(activity.id);
      expect((await repository.getActivities()).any((item) => item.id == activity.id), isFalse);
    });

    test('notifications can be marked read in memory', () async {
      final repository = DemoNotificationsRepository();
      final notification = (await repository.getNotifications()).single;
      expect(notification.isRead, isFalse);
      await repository.markRead(notification.id);
      expect((await repository.getNotifications()).single.isRead, isTrue);
    });
  });
}
