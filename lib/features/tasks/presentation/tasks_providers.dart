import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/tasks_repository.dart';
import '../domain/task_item.dart';

/// Demo-only until the approved backend integration phase.
/// Do not switch to remote storage without the matching security policies.
final tasksRepositoryProvider = Provider<TasksRepository>((ref) => DemoTasksRepository());
final tasksProvider = FutureProvider<List<TaskItem>>((ref) => ref.watch(tasksRepositoryProvider).getTasks());
final tasksActionsProvider = Provider<TasksActions>((ref) => TasksActions(ref));
class TasksActions {
  TasksActions(this.ref);
  final Ref ref;
  Future<void> save(TaskItem task) async { await ref.read(tasksRepositoryProvider).saveTask(task); ref.invalidate(tasksProvider); }
  Future<void> delete(String id) async { await ref.read(tasksRepositoryProvider).deleteTask(id); ref.invalidate(tasksProvider); }
}
