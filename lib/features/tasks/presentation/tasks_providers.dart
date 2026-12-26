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
    ref.invalidate(tasksProvider);
    ref.invalidate(tasksDashboardProvider);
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
        if (usingSnapshot && retryTicks % 3 == 0) {
          ref.invalidate(tasksProvider);
          ref.invalidate(tasksDashboardProvider);
        }
        return;
      }
      final summary = await ref.read(offlineTaskStatusSyncProvider).syncPending();
      if (disposed || ref.read(sessionUserProvider).valueOrNull?.id != uid) return;
      ref.invalidate(offlineTaskStatusQueueProvider);
      if (summary.applied > 0 || (usingSnapshot && retryTicks % 3 == 0)) {
        ref.invalidate(tasksProvider);
        ref.invalidate(tasksDashboardProvider);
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

class TasksDashboardData {
  const TasksDashboardData({
    required this.total,
    required this.open,
    required this.overdue,
    required this.recent,
  });
  final int total;
  final int open;
  final int overdue;
  final List<TaskItem> recent;
}

final tasksDashboardProvider = FutureProvider<TasksDashboardData>((ref) async {
  final policy = ref.watch(accessPolicyProvider).valueOrNull;
  final canViewTasks = policy != null &&
      (policy.allows(CodexPermission.viewTasks) ||
          policy.allows(CodexPermission.manageTasks));
  if (!canViewTasks) {
    return const TasksDashboardData(total: 0, open: 0, overdue: 0, recent: []);
  }

  final uid = ref.watch(sessionUserProvider).valueOrNull?.id;
  final outbox = ref.watch(encryptedTaskStatusOutboxProvider);

  // Avoid replaying an empty outbox on every dashboard load. The sync service
  // reads the queue again internally, so only invoke it when work is pending.
  List<OfflineTaskStatusOperation> queued = const <OfflineTaskStatusOperation>[];
  if (uid != null) {
    try {
      queued = await outbox.read(uid);
      final hasPendingOperations = queued.any((item) => item.state == 'pending');
      if (hasPendingOperations) {
        try {
          await ref.read(offlineTaskStatusSyncProvider).syncPending();
        } catch (error, stackTrace) {
          AppLogger.warning('Dashboard task sync deferred', error, stackTrace);
        } finally {
          ref.invalidate(offlineTaskStatusQueueProvider);
        }
        // Refresh the local view after successful or partial replay so the
        // dashboard overlays only operations that remain pending.
        queued = await outbox.read(uid);
      }
    } catch (error, stackTrace) {
      // A damaged local queue must not prevent the server-backed dashboard
      // from loading; the queue remains untouched for explicit recovery.
      AppLogger.warning('Dashboard offline queue read skipped', error, stackTrace);
      queued = const <OfflineTaskStatusOperation>[];
    }
  }
  final pendingStatuses = <String, String>{
    for (final item in queued.where((item) => item.state == 'pending'))
      item.taskId: item.newStatus,
  };
  final repository = ref.watch(tasksRepositoryProvider);
  try {
    final results = await Future.wait([
      repository.getDashboardSummary(pendingStatuses: pendingStatuses),
      repository.getDashboardRecentTasks(pendingStatuses: pendingStatuses, limit: 100),
    ]);
    final summary = results[0] as Map<String, int>;
    final recentTasks = results[1] as List<TaskItem>;
    if (uid != null) {
      try {
        await outbox.writeDashboardSnapshot(uid, summary, recentTasks);
      } catch (cacheError, cacheStackTrace) {
        AppLogger.warning('Encrypted dashboard task snapshot write skipped', cacheError, cacheStackTrace);
      }
    }
    return TasksDashboardData(
      total: summary['total'] ?? 0,
      open: summary['open'] ?? 0,
      overdue: summary['overdue'] ?? 0,
      recent: recentTasks.take(4).toList(growable: false),
    );
  } catch (error, stackTrace) {
    if (uid != null && _looksLikeNetworkFailure(error)) {
      try {
        final dashboardCache = await outbox.readDashboardSnapshot(uid);
        if (dashboardCache != null) {
          final visible = await _overlayPendingTaskStatuses(outbox, uid, dashboardCache.tasks);
          final summary = Map<String, int>.from(dashboardCache.summary);
          for (final task in dashboardCache.tasks) {
            final nextValue = pendingStatuses[task.id];
            if (nextValue == null) continue;
            final nextStatus = TaskStatus.values.firstWhere(
              (status) => status.databaseValue == nextValue,
            );
            final wasOpen = task.status != TaskStatus.done && task.status != TaskStatus.cancelled;
            final willBeOpen = nextStatus != TaskStatus.done && nextStatus != TaskStatus.cancelled;
            final isOverdue = task.dueAt?.isBefore(DateTime.now()) == true;
            if (wasOpen != willBeOpen) {
              summary['open'] = (summary['open'] ?? 0) + (willBeOpen ? 1 : -1);
              if (isOverdue) {
                summary['overdue'] = (summary['overdue'] ?? 0) + (willBeOpen ? 1 : -1);
              }
            }
          }
          final open = visible.where((task) =>
            task.status != TaskStatus.done && task.status != TaskStatus.cancelled
          ).toList(growable: false);
          final recent = [...open]..sort((a, b) {
            if (a.dueAt == null && b.dueAt == null) return a.id.compareTo(b.id);
            if (a.dueAt == null) return 1;
            if (b.dueAt == null) return -1;
            final dueOrder = a.dueAt!.compareTo(b.dueAt!);
            return dueOrder != 0 ? dueOrder : a.id.compareTo(b.id);
          });
          return TasksDashboardData(
            total: summary['total'] ?? visible.length,
            open: (summary['open'] ?? open.length).clamp(0, summary['total'] ?? open.length).toInt(),
            overdue: (summary['overdue'] ?? 0).clamp(0, summary['total'] ?? 0).toInt(),
            recent: recent.take(4).toList(growable: false),
          );
        }
        // Read snapshots written by earlier versions when no dashboard cache
        // exists yet, preserving the existing offline fallback during upgrade.
        final legacyCache = await outbox.readTaskSnapshot(uid);
        if (legacyCache != null) {
          final visible = await _overlayPendingTaskStatuses(outbox, uid, legacyCache);
          final open = visible.where((task) =>
            task.status != TaskStatus.done && task.status != TaskStatus.cancelled
          ).toList(growable: false);
          final recent = [...open]..sort((a, b) {
            if (a.dueAt == null && b.dueAt == null) return a.id.compareTo(b.id);
            if (a.dueAt == null) return 1;
            if (b.dueAt == null) return -1;
            final dueOrder = a.dueAt!.compareTo(b.dueAt!);
            return dueOrder != 0 ? dueOrder : a.id.compareTo(b.id);
          });
          return TasksDashboardData(
            total: visible.length,
            open: open.length,
            overdue: open.where((task) => task.dueAt?.isBefore(DateTime.now()) == true).length,
            recent: recent.take(4).toList(growable: false),
          );
        }
      } catch (cacheError, cacheStackTrace) {
        AppLogger.warning('Dashboard task snapshot unavailable', cacheError, cacheStackTrace);
      }
    }
    AppLogger.error('Dashboard task summary failed', error, stackTrace);
    Error.throwWithStackTrace(error, stackTrace);
  }
});

final tasksProvider = FutureProvider<List<TaskItem>>((ref) async {
  final policy = ref.watch(accessPolicyProvider).valueOrNull;
  final client = ref.watch(supabaseClientProvider);
  final sessionUid = ref.watch(sessionUserProvider).valueOrNull?.id;
  final uid = sessionUid ?? client?.auth.currentUser?.id;
  final outbox = ref.watch(encryptedTaskStatusOutboxProvider);
  final canViewTasks = policy != null &&
      (policy.allows(CodexPermission.viewTasks) ||
          policy.allows(CodexPermission.manageTasks));
  if (!canViewTasks) {
    ref.read(offlineTaskSnapshotUidProvider.notifier).state = null;
    return const <TaskItem>[];
  }

  try {
    // Replay queued status changes before loading the authoritative task list.
    try {
      await ref.read(offlineTaskStatusSyncProvider).syncPending();
    } catch (error, stackTrace) {
      AppLogger.warning('Offline task status replay deferred', error, stackTrace);
    } finally {
      ref.invalidate(offlineTaskStatusQueueProvider);
    }

    final tasks = await ref.watch(tasksRepositoryProvider).getTasks();
    if (uid != null && client?.auth.currentUser?.id == uid) {
      try {
        await outbox.writeTaskSnapshot(uid, tasks);
      } catch (error, stackTrace) {
        // A cache write must never make an online task list unavailable.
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
});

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
      ref.invalidate(tasksProvider);
      ref.invalidate(tasksDashboardProvider);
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
      ref.invalidate(tasksDashboardProvider);
      ref.invalidate(offlineTaskStatusQueueProvider);
      return summary;
    } on TimeoutException catch (error, stackTrace) {
      return _pendingSummary(outbox, uid, error, stackTrace);
    } on PostgrestException catch (error, stackTrace) {
      // Structured Postgres errors are server rejections, not offline states.
      if (error.code != null && error.code!.isNotEmpty) {
        ref.invalidate(offlineTaskStatusQueueProvider);
        ref.invalidate(tasksProvider);
        ref.invalidate(tasksDashboardProvider);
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
      ref.invalidate(tasksProvider);
    ref.invalidate(tasksDashboardProvider);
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
    ref.invalidate(tasksProvider);
    ref.invalidate(tasksDashboardProvider);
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
      ref.invalidate(tasksProvider);
      ref.invalidate(tasksDashboardProvider);
    } catch (error, stackTrace) {
      AppLogger.error('Task deletion failed', error, stackTrace);
      rethrow;
    }
  }
}
