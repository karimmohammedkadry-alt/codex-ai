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

Future<Set<String>> _fetchVisibleEntityIds(
  Future<List<Map<String, dynamic>>> Function(int from, int to) fetchPage,
) async {
  const pageSize = 1000;
  final ids = <String>{};
  var from = 0;
  while (true) {
    final rows = await fetchPage(from, from + pageSize - 1);
    ids.addAll(rows.map((row) => row['id'] as String));
    if (rows.length < pageSize) break;
    from += pageSize;
  }
  return ids;
}

bool _canViewNotification(CodexNotification item, AccessPolicy policy) {
  // Prefer the underlying business entity's permission. Automation-generated
  // notices about a task/client/project should follow that module's access,
  // while rule-execution notices without an entity require automation access.
  switch (item.relatedEntityType) {
    case 'task':
      return policy.allows(CodexPermission.viewTasks) ||
          policy.allows(CodexPermission.manageTasks);
    case 'client':
      return policy.allows(CodexPermission.viewClients);
    case 'client_activity':
      return policy.allows(CodexPermission.viewClients) &&
          policy.allows(CodexPermission.viewCrm);
    case 'project':
      return policy.allows(CodexPermission.viewProjects) ||
          policy.allows(CodexPermission.manageProjects);
    case 'contract':
      return policy.allows(CodexPermission.viewContracts) ||
          policy.allows(CodexPermission.manageContracts);
    case 'infrastructure_monitor':
      return policy.allows(CodexPermission.viewInfrastructure);
    case 'weekly_owner_report':
      return policy.role == CodexRole.owner &&
          policy.allows(CodexPermission.viewOwnerWeeklyReports);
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
    return policy.role == CodexRole.owner &&
        policy.allows(CodexPermission.viewOwnerWeeklyReports);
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

  final db = ref.watch(supabaseClientProvider);
  if (db == null) return const <CodexNotification>[];

  Set<String> visibleTaskIds = <String>{};
  Set<String> visibleClientIds = <String>{};
  Set<String> visibleClientActivityIds = <String>{};
  Set<String> visibleProjectIds = <String>{};
  Set<String> visibleContractIds = <String>{};
  if (canViewTasks) {
    final tasks = await ref.watch(tasksProvider.future);
    visibleTaskIds = tasks.map((task) => task.id).toSet();
    // Synchronize due-date notices only for tasks returned by the user's
    // current task RLS scope.
    await repository.syncTaskNotices(tasks);
  }

  // Resolve entity visibility through the same Supabase RLS policies used by
  // the destination modules. Section permission alone is not record access.
  if (policy.allows(CodexPermission.viewClients) ||
      policy.allows(CodexPermission.manageClients)) {
    visibleClientIds = await _fetchVisibleEntityIds((from, to) =>
        db.from('clients').select('id').eq('is_archived', false).order('id').range(from, to));
  }
  if (policy.allows(CodexPermission.viewClients) &&
      policy.allows(CodexPermission.viewCrm)) {
    visibleClientActivityIds = await _fetchVisibleEntityIds((from, to) =>
        db.from('client_activities').select('id').order('id').range(from, to));
  }
  if (policy.allows(CodexPermission.viewProjects) ||
      policy.allows(CodexPermission.manageProjects)) {
    visibleProjectIds = await _fetchVisibleEntityIds((from, to) =>
        db.from('projects').select('id').order('id').range(from, to));
  }
  if (policy.allows(CodexPermission.viewContracts) ||
      policy.allows(CodexPermission.manageContracts)) {
    visibleContractIds = await _fetchVisibleEntityIds((from, to) =>
        db.from('client_contracts').select('id').order('id').range(from, to));
  }

  final notifications = await repository.fetchNotifications();
  return notifications.where((item) {
    if (!_canViewNotification(item, policy)) return false;

    final entityId = item.relatedEntityId;
    switch (item.relatedEntityType) {
      case 'client':
        if (entityId == null || !visibleClientIds.contains(entityId)) return false;
        break;
      case 'client_activity':
        if (entityId == null || !visibleClientActivityIds.contains(entityId)) return false;
        break;
      case 'project':
        if (entityId == null || !visibleProjectIds.contains(entityId)) return false;
        break;
      case 'contract':
        if (entityId == null || !visibleContractIds.contains(entityId)) return false;
        break;
    }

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
