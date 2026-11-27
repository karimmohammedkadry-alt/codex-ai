import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/config/app_config.dart';
import '../../../core/providers/core_providers.dart';
import '../data/demo_tasks_repository.dart';
import '../data/tasks_repository.dart';
import '../domain/task_item.dart';

final tasksRepositoryProvider = Provider<TasksRepository>((ref) {
  if (AppConfig.useDemoData) return DemoTasksRepository();
  final client = ref.watch(supabaseClientProvider);
  if (client == null) throw StateError('Supabase غير مهيأ. لا يمكن استخدام تخزين تجريبي للمهام.');
  return SupabaseTasksRepository(client);
});
final tasksProvider = FutureProvider<List<TaskItem>>(
  (ref) => ref.watch(tasksRepositoryProvider).getTasks(),
);
final tasksActionsProvider = Provider<TasksActions>((ref) => TasksActions(ref));

class TasksActions {
  TasksActions(this.ref);
  final Ref ref;

  Future<void> save(TaskItem task) async {
    await ref.read(tasksRepositoryProvider).saveTask(task);
    ref.invalidate(tasksProvider);
  }

  Future<void> delete(String id) async {
    await ref.read(tasksRepositoryProvider).deleteTask(id);
    ref.invalidate(tasksProvider);
  }
}
