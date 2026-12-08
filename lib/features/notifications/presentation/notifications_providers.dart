import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';
import '../../tasks/presentation/tasks_providers.dart';
import '../data/notifications_repository.dart';

final notificationsRepositoryProvider = Provider<NotificationsRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) throw StateError('Supabase is not configured.');
  return NotificationsRepository(client);
});

final notificationsProvider = FutureProvider<List<CodexNotification>>((ref) async {
  final tasks = await ref.watch(tasksProvider.future);
  return ref.watch(notificationsRepositoryProvider).syncTaskNotices(tasks);
});
