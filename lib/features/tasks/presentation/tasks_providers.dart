import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import '../data/tasks_repository.dart';
import '../data/offline_task_status_sync.dart';
import '../domain/task_item.dart';

final tasksRepositoryProvider = Provider<TasksRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) throw StateError('Supabase is not configured; demo data is disabled.');
  return SupabaseTasksRepository(client);
});
final encryptedTaskStatusOutboxProvider = Provider<EncryptedTaskStatusOutbox>((ref) => EncryptedTaskStatusOutbox());
final offlineTaskStatusSyncProvider = Provider<OfflineTaskStatusSyncService>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) throw StateError('Supabase is not configured.');
  return OfflineTaskStatusSyncService(client, ref.watch(encryptedTaskStatusOutboxProvider));
});

final tasksProvider = FutureProvider<List<TaskItem>>((ref) async {
  final policy = ref.watch(accessPolicyProvider).valueOrNull;
  final canViewTasks = policy != null &&
      (policy.allows(CodexPermission.viewTasks) ||
          policy.allows(CodexPermission.manageTasks));
  if (!canViewTasks) return const <TaskItem>[];

  try {
    // Replays only previously queued task-status changes when the task workspace opens.
    // Network/server failures leave encrypted operations intact for a later retry.
    try {
      await ref.read(offlineTaskStatusSyncProvider).syncPending();
    } catch (error, stackTrace) {
      AppLogger.warning('Offline task status replay deferred', error, stackTrace);
    }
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
  Future<OfflineTaskSyncSummary> changeStatus(TaskItem task, TaskStatus status) async {
    final client = ref.read(supabaseClientProvider);
    final uid = client?.auth.currentUser?.id;
    final updatedAt = task.updatedAt;
    if (uid == null) throw StateError('يجب تسجيل الدخول أولاً.');
    if (updatedAt == null) {
      throw StateError('تعذر قراءة إصدار المهمة الحالي. حدّث قائمة المهام ثم حاول مرة أخرى.');
    }
    final outbox = ref.read(encryptedTaskStatusOutboxProvider);
    final operation = OfflineTaskStatusOperation.create(
      ownerUid: uid,
      taskId: task.id,
      expectedUpdatedAt: updatedAt,
      newStatus: status,
    );
    await outbox.enqueue(operation);
    try {
      final summary = await ref.read(offlineTaskStatusSyncProvider).syncPending();
      ref.invalidate(tasksProvider);
      return summary;
    } catch (error, stackTrace) {
      // Keep the encrypted operation: retrying the same operation ID is safe
      // even if the server applied it but the response was lost.
      AppLogger.warning('Task status queued for retry', error, stackTrace);
      final remaining = await outbox.read(uid);
      return OfflineTaskSyncSummary(
        applied: 0,
        conflicts: remaining.where((item) => item.state == 'conflict').length,
        pending: remaining.where((item) => item.state == 'pending').length,
      );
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
