import 'package:flutter_riverpod/flutter_riverpod.dart';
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
  final policy = ref.watch(accessPolicyProvider).valueOrNull;
  final repository = ref.watch(notificationsRepositoryProvider);
  final canViewTasks = policy != null &&
      (policy.allows(CodexPermission.viewTasks) ||
          policy.allows(CodexPermission.manageTasks) ||
          policy.allows(CodexPermission.manageTeamTasks));
  if (!canViewTasks) return repository.fetchNotifications();
  final tasks = await ref.watch(tasksProvider.future);
  return repository.syncTaskNotices(tasks);
});
