import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import '../../tasks/presentation/tasks_providers.dart';
import '../../settings/presentation/settings_providers.dart';
import '../data/notifications_repository.dart';

final notificationsRepositoryProvider = Provider<NotificationsRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) throw StateError('Supabase is not configured.');
  return NotificationsRepository(client);
});

final notificationsProvider = FutureProvider<List<CodexNotification>>((ref) async {
  // Resolve the persisted preference before any notification query to avoid
  // briefly fetching notices while the default in-memory value is still true.
  final preferences = await ref.watch(userPreferencesProvider.future);
  if (!preferences.notificationsEnabled) return const <CodexNotification>[];
  final policy = ref.watch(accessPolicyProvider).valueOrNull;
  final repository = ref.watch(notificationsRepositoryProvider);
  final canViewTasks = policy != null &&
      (policy.allows(CodexPermission.viewTasks) ||
          policy.allows(CodexPermission.manageTasks));
  if (!canViewTasks) {
    final notifications = await repository.fetchNotifications();
    // A notification must not reveal task titles, due dates, or task metadata
    // when the current user cannot access the task module.
    return notifications
        .where((item) =>
            item.relatedEntityType != 'task' &&
            !item.category.startsWith('task_'))
        .toList(growable: false);
  }
  final tasks = await ref.watch(tasksProvider.future);
  return repository.syncTaskNotices(tasks);
});
