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

bool _canViewNotification(CodexNotification item, AccessPolicy policy) {
  // Prefer the underlying business entity's permission. Automation-generated
  // notices about a task/client/project should follow that module's access,
  // while rule-execution notices without an entity require automation access.
  switch (item.relatedEntityType) {
    case 'task':
      return policy.allows(CodexPermission.viewTasks) ||
          policy.allows(CodexPermission.manageTasks);
    case 'client':
    case 'client_activity':
      return policy.allows(CodexPermission.viewClients);
    case 'project':
      return policy.allows(CodexPermission.viewProjects);
    case 'contract':
      return policy.allows(CodexPermission.viewContracts);
    case 'infrastructure_monitor':
      return policy.allows(CodexPermission.viewInfrastructure);
    case 'weekly_owner_report':
      return policy.allows(CodexPermission.viewOwnerWeeklyReports) ||
          policy.allows(CodexPermission.viewAllReports);
    case 'payment':
    case 'invoice':
    case 'finance':
      return policy.allows(CodexPermission.viewFinance);
    case 'automation':
      return policy.allows(CodexPermission.viewAutomation);
  }

  if (item.category.startsWith('automation')) {
    return policy.allows(CodexPermission.viewAutomation);
  }

  // Category-based fallback for older notifications without an entity type.
  if (item.category.startsWith('task_')) {
    return policy.allows(CodexPermission.viewTasks) ||
        policy.allows(CodexPermission.manageTasks);
  }
  if (item.category == 'client_follow_up_overdue') {
    return policy.allows(CodexPermission.viewClients);
  }
  if (item.category == 'infrastructure') {
    return policy.allows(CodexPermission.viewInfrastructure);
  }
  if (item.category == 'weekly_report') {
    return policy.allows(CodexPermission.viewOwnerWeeklyReports) ||
        policy.allows(CodexPermission.viewAllReports);
  }
  return policy.allows(CodexPermission.viewNotifications);
}

final notificationsProvider = FutureProvider<List<CodexNotification>>((ref) async {
  // Resolve the persisted preference before any notification query to avoid
  // briefly fetching notices while the default in-memory value is still true.
  final preferences = await ref.watch(userPreferencesProvider.future);
  if (!preferences.notificationsEnabled) return const <CodexNotification>[];

  final policy = ref.watch(accessPolicyProvider).valueOrNull;
  // Fail closed while permissions are loading or unavailable. This prevents
  // stale notices from appearing during account/role changes.
  if (policy == null || !policy.allows(CodexPermission.viewNotifications)) {
    return const <CodexNotification>[];
  }

  final repository = ref.watch(notificationsRepositoryProvider);
  final canViewTasks = policy.allows(CodexPermission.viewTasks) ||
      policy.allows(CodexPermission.manageTasks);

  Set<String> visibleTaskIds = <String>{};
  if (canViewTasks) {
    final tasks = await ref.watch(tasksProvider.future);
    visibleTaskIds = tasks.map((task) => task.id).toSet();
    // Synchronize due-date notices only for tasks returned by the user's
    // current task RLS scope.
    await repository.syncTaskNotices(tasks);
  }

  final notifications = await repository.fetchNotifications();
  return notifications.where((item) {
    if (!_canViewNotification(item, policy)) return false;

    final isTaskNotice = item.relatedEntityType == 'task' ||
        item.category == 'task' ||
        item.category.startsWith('task_');
    if (!isTaskNotice) return true;

    // A task permission alone is not enough: the underlying task must still
    // be visible to this user after reassignment or permission changes.
    return canViewTasks &&
        item.relatedEntityId != null &&
        visibleTaskIds.contains(item.relatedEntityId);
  }).toList(growable: false);
});
