import 'package:flutter_test/flutter_test.dart';
import 'package:codex_system/features/clients/domain/client.dart';
import 'package:codex_system/features/tasks/domain/task_item.dart';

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
}
