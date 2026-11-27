import '../domain/task_item.dart';
import 'tasks_repository.dart';

/// In-memory sample data. Changes are discarded when the app process ends.
class DemoTasksRepository implements TasksRepository {
  final List<TaskItem> _items = [
    TaskItem(
      id: 'demo-task-001',
      title: 'مراجعة بيانات عميل تجريبي',
      description: 'مهمة توضيحية لاختبار واجهة إدارة المهام.',
      status: TaskStatus.todo,
      priority: TaskPriority.medium,
    ),
  ];

  @override
  Future<List<TaskItem>> getTasks() async => List.unmodifiable(_items);

  @override
  Future<void> saveTask(TaskItem task) async {
    final index = _items.indexWhere((item) => item.id == task.id);
    if (index == -1) {
      _items.add(task);
    } else {
      _items[index] = task;
    }
  }

  @override
  Future<void> deleteTask(String id) async {
    _items.removeWhere((item) => item.id == id);
  }
}
