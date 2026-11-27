import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'notifications_providers.dart';

class NotificationsPage extends ConsumerWidget {
  const NotificationsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifications = ref.watch(notificationsProvider);
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    return Directionality(
      textDirection: (Localizations.localeOf(context).languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr),
      child: Scaffold(
        appBar: AppBar(title: Text(isArabic ? 'مركز الإشعارات' : 'Notifications'), actions: [
          TextButton(
            onPressed: notifications.valueOrNull?.any((item) => !item.isRead) == true
                ? () async {
                    try { await ref.read(notificationsActionsProvider).markAllRead(); }
                    catch (error) { _showError(context, error); }
                  }
                : null,
            child: Text(isArabic ? 'قراءة الكل' : 'Mark all read'),
          ),
        ]),
        body: notifications.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(isArabic ? 'تعذر تحميل الإشعارات' : 'Unable to load notifications'),
            TextButton(onPressed: () => ref.invalidate(notificationsProvider), child: Text(isArabic ? 'إعادة المحاولة' : 'Retry')),
          ])),
          data: (items) => items.isEmpty
              ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.notifications_none, size: 54),
                  const SizedBox(height: 12),
                  Text(isArabic ? 'لا توجد إشعارات حتى الآن' : 'No notifications yet', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
                ]))
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 96),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final item = items[index];
                    return Card(
                      color: item.isRead ? null : Theme.of(context).colorScheme.primaryContainer.withOpacity(.28),
                      child: ListTile(
                        leading: Icon(item.isRead ? Icons.notifications_none : Icons.notifications_active_outlined),
                        title: Text(item.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: item.isRead ? FontWeight.w500 : FontWeight.w800)),
                        subtitle: Text('${item.body}\n${_date(item.createdAt)}', maxLines: 3),
                        isThreeLine: true,
                        contentPadding: const EdgeInsetsDirectional.fromSTEB(10, 8, 4, 8),
                        trailing: item.isRead ? Icon(Icons.done, color: Theme.of(context).colorScheme.primary) : IconButton(
                          tooltip: isArabic ? 'تمييز كمقروء' : 'Mark as read',
                          icon: const Icon(Icons.mark_email_read_outlined),
                          onPressed: () async {
                            try { await ref.read(notificationsActionsProvider).markRead(item.id); }
                            catch (error) { _showError(context, error); }
                          },
                        ),
                        onTap: item.relatedEntityType == 'project'
                            ? () => context.push('/projects')
                            : item.relatedEntityType == 'task'
                                ? () => context.push('/tasks')
                                : null,
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }

  static String _date(DateTime value) =>
      '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year} • ${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';

  static void _showError(BuildContext context, Object error) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(Localizations.localeOf(context).languageCode == 'ar' ? 'تعذر تحديث الإشعار: $error' : 'Could not update notification: $error')));
  }
}
