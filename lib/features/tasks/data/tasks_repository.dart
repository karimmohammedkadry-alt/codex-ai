import '../domain/task_item.dart';

/// Contract for the persistent task data source.
/// No in-memory or sample-data implementation is provided.
abstract interface class TasksRepository {
  Future<List<TaskItem>> getTasks();
  Future<void> saveTask(TaskItem task);
  Future<void> deleteTask(String id);
}
