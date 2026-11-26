import 'package:flutter_test/flutter_test.dart';
import 'package:codex_system/features/tasks/domain/task_item.dart';

void main() {
  test('task statuses and priorities expose expected labels', () {
    final task = TaskItem(id: 't1', title: 'متابعة عميل', description: '', status: TaskStatus.inProgress, priority: TaskPriority.high, dueAt: DateTime(2026, 11, 20));
    expect(task.statusLabel, 'جارية');
    expect(task.priorityLabel, 'عالية');
    expect(TaskStatus.inProgress.databaseValue, 'in_progress');
    expect(TaskPriority.urgent.databaseValue, 'urgent');
  });
}
