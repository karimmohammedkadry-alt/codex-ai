import '../domain/task_item.dart';

abstract interface class TasksRepository {
  Future<List<TaskItem>> getTasks();
  Future<void> saveTask(TaskItem task);
  Future<void> deleteTask(String id);
}

class DemoTasksRepository implements TasksRepository {
  final List<TaskItem> _items = [];
  @override
  Future<List<TaskItem>> getTasks() async => List.unmodifiable(_items);
  @override
  Future<void> saveTask(TaskItem task) async { final i = _items.indexWhere((x) => x.id == task.id); if (i < 0) { _items.add(task); } else { _items[i] = task; } }
  @override
  Future<void> deleteTask(String id) async => _items.removeWhere((x) => x.id == id);
}
