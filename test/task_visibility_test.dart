import 'package:flutter_test/flutter_test.dart';
import 'package:codex_system/features/tasks/domain/task_item.dart';

TaskItem _task(String id, String? assignee) => TaskItem(
  id: id,
  title: id,
  description: '',
  status: TaskStatus.todo,
  priority: TaskPriority.medium,
  dueAt: DateTime(2026, 12, 8),
  assignedToUid: assignee,
);

void main() {
  final tasks = <TaskItem>[
    _task('assigned-to-a', 'user-a'),
    _task('assigned-to-b', 'user-b'),
    _task('unassigned', null),
  ];

  test('employee sees only tasks assigned to their account', () {
    final visible = tasksVisibleToUser(
      tasks: tasks,
      userId: 'user-a',
      canViewTeamTasks: false,
    );

    expect(visible.map((task) => task.id).toList(), ['assigned-to-a']);
  });

  test('manager with team permission sees all team tasks', () {
    final visible = tasksVisibleToUser(
      tasks: tasks,
      userId: 'manager',
      canViewTeamTasks: true,
    );

    expect(visible.map((task) => task.id).toList(), [
      'assigned-to-a',
      'assigned-to-b',
      'unassigned',
    ]);
  });

  test('missing user identity cannot see assigned tasks', () {
    final visible = tasksVisibleToUser(
      tasks: tasks,
      userId: null,
      canViewTeamTasks: false,
    );

    expect(visible, isEmpty);
  });
}
