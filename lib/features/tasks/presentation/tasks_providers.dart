import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import '../../../core/services/supabase_connection_monitor.dart';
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

final offlineTaskStatusQueueProvider =
    FutureProvider<List<OfflineTaskStatusOperation>>((ref) async {
  // Recompute on sign-in, sign-out, and account switch; never show another
  // session's queue merely because the SupabaseClient instance is unchanged.
  final user = ref.watch(sessionUserProvider).valueOrNull;
  final uid = user?.id;
  if (uid == null) return const <OfflineTaskStatusOperation>[];
  return ref.watch(encryptedTaskStatusOutboxProvider).read(uid);
});

/// Retries queued task-status operations while the task workspace is open
/// and the Auth health probe reports reachability. This is foreground retry,
/// not an OS background worker or a guarantee that Postgres is reachable.
final offlineTaskStatusAutoSyncProvider = Provider.autoDispose<void>((ref) {
  final uid = ref.watch(sessionUserProvider).valueOrNull?.id;
  final connection = ref.watch(supabaseConnectionStatusProvider).valueOrNull;
  if (uid == null || connection != SupabaseConnectionStatus.online) return;

  // Refresh a cached snapshot when Auth reachability returns.
  if (ref.read(offlineTaskSnapshotUidProvider) == uid) {
    unawaited(ref.read(tasksProvider.notifier).refreshQuietly());
  }

  var syncing = false;
  var retryTicks = 0;
  var disposed = false;
  final timer = Timer.periodic(const Duration(seconds: 30), (_) async {
    if (disposed || syncing || ref.read(sessionUserProvider).valueOrNull?.id != uid) return;
    syncing = true;
    try {
      final queued = await ref.read(offlineTaskStatusQueueProvider.future);
      if (disposed || ref.read(sessionUserProvider).valueOrNull?.id != uid) return;
      retryTicks++;
      final usingSnapshot = ref.read(offlineTaskSnapshotUidProvider) == uid;
      if (!queued.any((item) => item.state == 'pending')) {
        // Recheck the database periodically even when Auth health remains online.
        if (usingSnapshot && retryTicks % 3 == 0) unawaited(ref.read(tasksProvider.notifier).refreshQuietly());
        return;
      }
      final summary = await ref.read(offlineTaskStatusSyncProvider).syncPending();
      if (disposed || ref.read(sessionUserProvider).valueOrNull?.id != uid) return;
      ref.invalidate(offlineTaskStatusQueueProvider);
      if (summary.applied > 0 || (usingSnapshot && retryTicks % 3 == 0)) {
        unawaited(ref.read(tasksProvider.notifier).refreshQuietly());
      }
    } catch (error, stackTrace) {
      if (!disposed) ref.invalidate(offlineTaskStatusQueueProvider);
      AppLogger.warning('Foreground offline task retry deferred', error, stackTrace);
    } finally {
      syncing = false;
    }
  });
  ref.onDispose(() {
    disposed = true;
    timer.cancel();
  });
});

final offlineTaskSnapshotUidProvider = StateProvider<String?>((ref) => null);

final tasksProvider = AsyncNotifierProvider<TasksNotifier, List<TaskItem>>(
  TasksNotifier.new,
);

class TasksNotifier extends AsyncNotifier<List<TaskItem>> {
  bool _refreshRequested = false;
  bool _refreshing = false;

  @override
  Future<List<TaskItem>> build() async {
    // Keep these dependencies reactive while allowing quiet refreshes to use
    // read() outside build without putting the page back into a loading state.
    ref.watch(accessPolicyProvider);
    ref.watch(sessionUserProvider);
    ref.watch(supabaseClientProvider);
    ref.watch(encryptedTaskStatusOutboxProvider);
    var tasks = await _loadTasks(ref);
    // A write can finish while the first list request is still in flight.
    // Reconcile once so the just-created/edited task is not lost from the view.
    if (_refreshRequested) {
      _refreshRequested = false;
      try {
        tasks = await _loadTasks(ref);
      } catch (error, stackTrace) {
        AppLogger.warning('Post-write task reconciliation failed; keeping first successful load', error, stackTrace);
      }
    }
    return tasks;
  }

  Future<void> refreshQuietly() async {
    if (ref.read(accessPolicyProvider).valueOrNull == null) return;
    if (state.isLoading || _refreshing) {
      _refreshRequested = true;
      return;
    }
    _refreshing = true;
    final previous = state.valueOrNull;
    try {
      final fresh = await _loadTasks(ref);
      state = AsyncData(fresh);
    } catch (error, stackTrace) {
      // Preserve the last visible list on a transient refresh failure.
      if (previous == null) state = AsyncError(error, stackTrace);
      AppLogger.warning('Quiet task refresh deferred; keeping current list', error, stackTrace);
    } finally {
      _refreshing = false;
      if (_refreshRequested && !state.isLoading) {
        _refreshRequested = false;
        unawaited(refreshQuietly());
      }
    }
  }

  void upsertLocal(TaskItem task) {
    final current = state.valueOrNull;
    if (current == null) return;
    final next = List<TaskItem>.of(current);
    final index = next.indexWhere((item) => item.id == task.id);
    if (index < 0) {
      next.add(task);
    } else {
      next[index] = task;
    }
    next.sort((a, b) {
      if (a.dueAt == null && b.dueAt == null) return a.id.compareTo(b.id);
      if (a.dueAt == null) return 1;
      if (b.dueAt == null) return -1;
      final byDueDate = a.dueAt!.compareTo(b.dueAt!);
      return byDueDate != 0 ? byDueDate : a.id.compareTo(b.id);
    });
    state = AsyncData(next);
  }

  void applyLocalStatus(String taskId, TaskStatus status) {
    final current = state.valueOrNull;
    if (current == null) return;
    state = AsyncData(current
        .map((task) => task.id == taskId ? task.withStatus(status) : task)
        .toList(growable: false));
  }

  void removeLocal(String taskId) {
    final current = state.valueOrNull;
    if (current == null) return;
    state = AsyncData(current.where((task) => task.id != taskId).toList(growable: false));
  }
}

Future<List<TaskItem>> _loadTasks(Ref ref) async {
  final policy = ref.read(accessPolicyProvider).valueOrNull;
  final client = ref.read(supabaseClientProvider);
  final sessionUid = ref.read(sessionUserProvider).valueOrNull?.id;
  final uid = sessionUid ?? client?.auth.currentUser?.id;
  final outbox = ref.read(encryptedTaskStatusOutboxProvider);
  final canViewTasks = policy != null &&
      (policy.allows(CodexPermission.viewTasks) ||
          policy.allows(CodexPermission.manageTasks));
  if (!canViewTasks) {
    ref.read(offlineTaskSnapshotUidProvider.notifier).state = null;
    return const <TaskItem>[];
  }

  try {
    try {
      await ref.read(offlineTaskStatusSyncProvider).syncPending();
    } catch (error, stackTrace) {
      AppLogger.warning('Offline task status replay deferred', error, stackTrace);
    } finally {
      ref.invalidate(offlineTaskStatusQueueProvider);
    }

    final tasks = await ref.read(tasksRepositoryProvider).getTasks();
    if (uid != null && client?.auth.currentUser?.id == uid) {
      try {
        await outbox.writeTaskSnapshot(uid, tasks);
      } catch (error, stackTrace) {
        AppLogger.warning('Encrypted task snapshot write skipped', error, stackTrace);
      }
    }
    ref.read(offlineTaskSnapshotUidProvider.notifier).state = null;
    return await _overlayPendingTaskStatuses(outbox, uid, tasks);
  } catch (error, stackTrace) {
    if (uid != null && _looksLikeNetworkFailure(error)) {
      try {
        final cached = await outbox.readTaskSnapshot(uid);
        if (cached != null) {
          ref.read(offlineTaskSnapshotUidProvider.notifier).state = uid;
          return await _overlayPendingTaskStatuses(outbox, uid, cached);
        }
      } catch (cacheError, cacheStackTrace) {
        AppLogger.warning('Encrypted offline task snapshot unavailable', cacheError, cacheStackTrace);
      }
    }
    ref.read(offlineTaskSnapshotUidProvider.notifier).state = null;
    AppLogger.error('Tasks list loading failed', error, stackTrace);
    Error.throwWithStackTrace(error, stackTrace);
  }
}

Future<List<TaskItem>> _overlayPendingTaskStatuses(
  EncryptedTaskStatusOutbox outbox,
  String? uid,
  List<TaskItem> tasks,
) async {
  if (uid == null) return tasks;
  try {
    final queued = await outbox.read(uid);
    final pendingStatuses = <String, TaskStatus>{};
    for (final operation in queued.where((item) => item.state == 'pending')) {
      pendingStatuses[operation.taskId] = TaskStatus.values.firstWhere(
        (status) => status.databaseValue == operation.newStatus,
      );
    }
    if (pendingStatuses.isEmpty) return tasks;
    return tasks.map((task) {
      final status = pendingStatuses[task.id];
      return status == null ? task : task.withStatus(status);
    }).toList(growable: false);
  } catch (error, stackTrace) {
    AppLogger.warning('Pending task status overlay unavailable', error, stackTrace);
    return tasks;
  }
}

final tasksActionsProvider = Provider<TasksActions>((ref) => TasksActions(ref));

bool _looksLikeNetworkFailure(Object error) {
  final message = error.toString().toLowerCase();
  return message.contains('socketexception') ||
      message.contains('connection refused') ||
      message.contains('connection reset') ||
      message.contains('failed host lookup') ||
      message.contains('network is unreachable') ||
      message.contains('clientexception');
}

class TasksActions {
  TasksActions(this.ref);
  final Ref ref;
  Future<void> save(TaskItem task) async {
    try {
      await ref.read(tasksRepositoryProvider).saveTask(task);
      final uid = ref.read(supabaseClientProvider)?.auth.currentUser?.id;
      final savedTask = task.createdByUid == null && uid != null
          ? task.withCreator(uid)
          : task;
      ref.read(tasksProvider.notifier).upsertLocal(savedTask);
      unawaited(ref.read(tasksProvider.notifier).refreshQuietly());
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
    ref.read(tasksProvider.notifier).applyLocalStatus(task.id, status);
    try {
      final summary = await ref.read(offlineTaskStatusSyncProvider).syncPending();
      unawaited(ref.read(tasksProvider.notifier).refreshQuietly());
      ref.invalidate(offlineTaskStatusQueueProvider);
      return summary;
    } on TimeoutException catch (error, stackTrace) {
      return _pendingSummary(outbox, uid, error, stackTrace);
    } on PostgrestException catch (error, stackTrace) {
      // Structured Postgres errors are server rejections, not offline states.
      if (error.code != null && error.code!.isNotEmpty) {
        // A structured Postgres rejection is definitive: remove the optimistic
        // status locally before attempting a background reconciliation.
        ref.read(tasksProvider.notifier).applyLocalStatus(task.id, task.status);
        ref.invalidate(offlineTaskStatusQueueProvider);
        unawaited(ref.read(tasksProvider.notifier).refreshQuietly());
        rethrow;
      }
      return _pendingSummary(outbox, uid, error, stackTrace);
    } catch (error, stackTrace) {
      // Keep the client portable to Flutter Web (dart:io is unavailable there).
      if (_looksLikeNetworkFailure(error)) {
        return _pendingSummary(outbox, uid, error, stackTrace);
      }
      Error.throwWithStackTrace(error, stackTrace);
    }
  }

  Future<OfflineTaskSyncSummary> reapplyConflict(String operationId) async {
    final client = ref.read(supabaseClientProvider);
    final uid = client?.auth.currentUser?.id;
    if (uid == null) throw StateError('يجب تسجيل الدخول أولاً.');
    final outbox = ref.read(encryptedTaskStatusOutboxProvider);
    await outbox.rebaseConflict(uid, operationId);
    try {
      final summary = await ref.read(offlineTaskStatusSyncProvider).syncPending();
      unawaited(ref.read(tasksProvider.notifier).refreshQuietly());
      ref.invalidate(offlineTaskStatusQueueProvider);
      return summary;
    } catch (error, stackTrace) {
      ref.invalidate(offlineTaskStatusQueueProvider);
      if (error is TimeoutException || _looksLikeNetworkFailure(error)) {
        return _pendingSummary(outbox, uid, error, stackTrace);
      }
      rethrow;
    }
  }

  Future<OfflineTaskSyncSummary> _pendingSummary(
    EncryptedTaskStatusOutbox outbox,
    String uid,
    Object error,
    StackTrace stackTrace,
  ) async {
    // The server may have applied an operation before the connection failed;
    // its stable operation ID makes the next replay idempotent.
    AppLogger.warning('Task status queued for retry', error, stackTrace);
    ref.invalidate(offlineTaskStatusQueueProvider);
    final remaining = await outbox.read(uid);
    return OfflineTaskSyncSummary(
      applied: 0,
      conflicts: remaining.where((item) => item.state == 'conflict').length,
      pending: remaining.where((item) => item.state == 'pending').length,
    );
  }

  Future<void> delete(String id) async {
    try {
      await ref.read(tasksRepositoryProvider).deleteTask(id);
      ref.read(tasksProvider.notifier).removeLocal(id);
    } catch (error, stackTrace) {
      AppLogger.error('Task deletion failed', error, stackTrace);
      rethrow;
    }
  }
}
