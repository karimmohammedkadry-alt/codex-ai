import 'package:flutter/material.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/widgets/codex_loading_skeleton.dart';
import '../../../core/widgets/codex_page_header.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../settings/presentation/settings_providers.dart';
import 'notifications_providers.dart';

class NotificationsPage extends ConsumerWidget {
  const NotificationsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(notificationsEnabledProvider);
    final notifications = ref.watch(notificationsProvider);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('مركز الإشعارات'),
          actions: [
            TextButton(
              onPressed: !enabled ? null : () async {
                final unread = notifications.valueOrNull?.where((n) => !n.isRead).toList() ?? [];
                try {
                  await ref.read(notificationsRepositoryProvider)
                      .markAllRead(unread.map((n) => n.id).toList());
                  ref.invalidate(notificationsProvider);
                } catch (error, stackTrace) {
                  AppLogger.error('Mark all notifications as read failed', error, stackTrace);
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('تعذر تحديث الإشعارات الآن. حاول مرة أخرى.')),
                  );
                }
              },
              child: const Text('قراءة الكل'),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const CodexPageHeader(
              icon: Icons.notifications_active_outlined,
              title: 'مركز الإشعارات',
              subtitle: 'تابع تنبيهات المهام ومواعيد التسليم وحالة قراءتها.',
            ),
            const SizedBox(height: 12),
            if (!enabled)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: Text('الإشعارات داخل التطبيق متوقفة من الإعدادات.')),
              )
            else
              notifications.when(
                loading: () => const CodexLoadingSkeleton(),
                error: (_, __) => Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Text('تعذر تحميل الإشعارات الآن.'),
                    TextButton(onPressed: () => ref.invalidate(notificationsProvider), child: const Text('إعادة المحاولة')),
                  ]),
                ),
                data: (items) {
                  if (items.isEmpty) return const _EmptyNotifications(hasAny: false);
                  return Column(
                    children: [
                      for (var index = 0; index < items.length; index++) ...[
                        if (index > 0) const SizedBox(height: 10),
                        _NotificationTile(item: items[index], ref: ref),
                      ],
                    ],
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({required this.item, required this.ref});
  final dynamic item;
  final WidgetRef ref;

  @override
  Widget build(BuildContext context) {
    final overdue = item.category == 'task_overdue';
    final color = overdue ? Colors.red : Colors.orange;
    final date = item.createdAt.toLocal();
    final dateText = date.day.toString() + '/' +
        date.month.toString() + '/' + date.year.toString() +
        ' • ' + date.hour.toString().padLeft(2, '0') +
        ':' + date.minute.toString().padLeft(2, '0');
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color.withOpacity(.12),
          child: Icon(overdue ? Icons.warning_amber_rounded : Icons.schedule, color: color),
        ),
        title: Text(item.title, style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Text(item.body + '\n' + dateText),
        isThreeLine: true,
        trailing: item.isRead
            ? const Icon(Icons.done_all, color: Colors.green)
            : IconButton(
                tooltip: 'تمييز كمقروء',
                icon: const Icon(Icons.done),
                onPressed: () async {
                  try {
                    await ref.read(notificationsRepositoryProvider).markRead(item.id);
                    ref.invalidate(notificationsProvider);
                  } catch (error, stackTrace) {
                    AppLogger.error('Mark notification as read failed', error, stackTrace);
                    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('تعذر حفظ حالة القراءة.')),
                    );
                  }
                },
              ),
        onTap: () => context.push('/tasks'),
      ),
    );
  }
}

class _EmptyNotifications extends StatelessWidget {
  const _EmptyNotifications({required this.hasAny});
  final bool hasAny;
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(hasAny ? Icons.mark_email_read_outlined : Icons.notifications_none, size: 54, color: Theme.of(context).colorScheme.primary),
        const SizedBox(height: 12),
        Text(hasAny ? 'كل الإشعارات مقروءة' : 'لا توجد تنبيهات حالياً', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
        const SizedBox(height: 6),
        const Text('ستظهر هنا تنبيهات المهام المتأخرة ومواعيد التسليم القريبة.'),
      ]),
    ),
  );
}
