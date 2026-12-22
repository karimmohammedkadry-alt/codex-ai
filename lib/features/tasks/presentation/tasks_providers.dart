import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import '../data/tasks_repository.dart';
import '../domain/task_item.dart';

final tasksRepositoryProvider = Provider<TasksRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) throw StateError('Supabase is not configured; demo data is disabled.');
  return SupabaseTasksRepository(client);
});
final tasksProvider = FutureProvider<List<TaskItem>>((ref) async {
  final policy = ref.watch(accessPolicyProvider).valueOrNull;
  final canViewTasks = policy != null &&
      (policy.allows(CodexPermission.viewTasks) ||
          policy.allows(CodexPermission.manageTasks));
  if (!canViewTasks) return const <TaskItem>[];

  try {
    return await ref.watch(tasksRepositoryProvider).getTasks();
  } catch (error, stackTrace) {
    AppLogger.error('Tasks list loading failed', error, stackTrace);
    rethrow;
  }
});
final tasksActionsProvider = Provider<TasksActions>((ref) => TasksActions(ref));

class TasksActions {
  TasksActions(this.ref);
  final Ref ref;
  Future<void> save(TaskItem task) async {
    try {
      await ref.read(tasksRepositoryProvider).saveTask(task);
      ref.invalidate(tasksProvider);
    } catch (error, stackTrace) {
      AppLogger.error('Task save failed', error, stackTrace);
      rethrow;
    }
  }
  Future<void> delete(String id) async {
    try {
      await ref.read(tasksRepositoryProvider).deleteTask(id);
      ref.invalidate(tasksProvider);
    } catch (error, stackTrace) {
      AppLogger.error('Task deletion failed', error, stackTrace);
      rethrow;
    }
  }
}
