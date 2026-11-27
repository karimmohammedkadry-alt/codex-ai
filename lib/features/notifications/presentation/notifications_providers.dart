import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/config/app_config.dart';
import '../../../core/providers/core_providers.dart';
import '../data/demo_notifications_repository.dart';
import '../data/notifications_repository.dart';

final notificationsRepositoryProvider = Provider<NotificationsRepository>((ref) {
  if (AppConfig.useDemoData) return DemoNotificationsRepository();
  final client = ref.watch(supabaseClientProvider);
  if (client == null) throw StateError('Supabase غير مهيأ.');
  return SupabaseNotificationsRepository(client);
});
final notificationsProvider = FutureProvider<List<CodexNotification>>(
  (ref) => ref.watch(notificationsRepositoryProvider).getNotifications(),
);
final notificationsActionsProvider = Provider<NotificationsActions>((ref) => NotificationsActions(ref));

class NotificationsActions {
  NotificationsActions(this.ref);
  final Ref ref;
  Future<void> markRead(String id) async {
    await ref.read(notificationsRepositoryProvider).markRead(id);
    ref.invalidate(notificationsProvider);
  }
  Future<void> markAllRead() async {
    await ref.read(notificationsRepositoryProvider).markAllRead();
    ref.invalidate(notificationsProvider);
  }
}
