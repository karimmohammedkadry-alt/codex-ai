import 'package:flutter_test/flutter_test.dart';
import 'package:codex_system/features/tasks/domain/task_item.dart';

void main() {
  test('task statuses expose a completed state for notification filtering', () {
    expect(TaskStatus.values.contains(TaskStatus.done), isTrue);
    expect(TaskStatus.values.contains(TaskStatus.todo), isTrue);
  });
}
