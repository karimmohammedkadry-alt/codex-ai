import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import '../../tasks/presentation/tasks_providers.dart';
import '../data/notifications_repository.dart';

final notificationsRepositoryProvider = Provider<NotificationsRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) throw StateError('Supabase is not configured.');
  return NotificationsRepository(client);
});

final notificationsProvider = FutureProvider<List<CodexNotification>>((ref) async {
  try {
    final policy = ref.watch(accessPolicyProvider).valueOrNull;
    final canViewNotifications =
        policy?.allows(CodexPermission.viewNotifications) ?? false;
    if (!canViewNotifications) return const <CodexNotification>[];

    final repository = ref.watch(notificationsRepositoryProvider);
    final canViewTasks = policy != null &&
        (policy.allows(CodexPermission.viewTasks) ||
            policy.allows(CodexPermission.manageTasks));
    if (!canViewTasks) return await repository.fetchNotifications();
    final tasks = await ref.watch(tasksProvider.future);
    // A cached offline snapshot is suitable for display, but it is not a
    // complete authoritative task set. Never use it to retire live notices.
    if (ref.read(offlineTaskSnapshotUidProvider) != null) {
      return await repository.fetchNotifications();
    }
    return await repository.syncTaskNotices(tasks);
  } catch (error, stackTrace) {
    AppLogger.error('Notification loading or synchronization failed', error, stackTrace);
    rethrow;
  }
});
