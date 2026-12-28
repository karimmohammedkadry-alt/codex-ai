import '../../../core/localization/codex_localization.dart';
import 'package:flutter/material.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/widgets/codex_loading_skeleton.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../settings/presentation/settings_providers.dart';
import 'notifications_providers.dart';
import '../data/notifications_repository.dart';

class NotificationsPage extends ConsumerStatefulWidget {
  const NotificationsPage({super.key});

  @override
  ConsumerState<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends ConsumerState<NotificationsPage> {
  final List<CodexNotification> _olderNotifications = [];
  bool _loadingOlder = false;
  bool _hasMore = true;

  void _markOlderRead(String id) {
    if (!mounted) return;
    final index = _olderNotifications.indexWhere((item) => item.id == id);
    if (index < 0) return;
    final item = _olderNotifications[index];
    setState(() => _olderNotifications[index] = item.copyWithReadAt(DateTime.now().toUtc()));
  }

  Future<void> _loadOlder(List<CodexNotification> currentItems) async {
    if (_loadingOlder || !_hasMore) return;
    setState(() => _loadingOlder = true);
    try {
      final cursor = _olderNotifications.isNotEmpty
          ? _olderNotifications.last
          : currentItems.last;
      final page = await ref.read(notificationsRepositoryProvider).fetchNotifications(
        beforeCreatedAt: cursor.createdAt,
        beforeId: cursor.id,
      );
      if (!mounted) return;
      setState(() {
        _olderNotifications.addAll(page);
        _hasMore = page.length == 100;
      });
    } catch (error, stackTrace) {
      AppLogger.error('Loading older notifications failed', error, stackTrace);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(codexText(context, 'تعذر تحميل الإشعارات الأقدم. حاول مرة أخرى.'))),
      );
    } finally {
      if (mounted) setState(() => _loadingOlder = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = ref.watch(notificationsEnabledProvider);
    final notifications = ref.watch(notificationsProvider);
    return Directionality(
      textDirection: Directionality.of(context),
      child: Scaffold(
        appBar: AppBar(
          title: Text(codexText(context, 'مركز الإشعارات')),
          actions: [
            TextButton(
              onPressed: !enabled ? null : () async {
                try {
                  await ref.read(notificationsRepositoryProvider).markAllRead();
                  if (!mounted) return;
                  _olderNotifications.clear();
                  _hasMore = true;
                  ref.invalidate(notificationsProvider);
                } catch (error, stackTrace) {
                  AppLogger.error('Mark all notifications as read failed', error, stackTrace);
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(codexText(context, 'تعذر تحديث الإشعارات الآن. حاول مرة أخرى.'))),
                  );
                }
              },
              child: Text(codexText(context, 'قراءة الكل')),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const _NotificationsHero(),
            const SizedBox(height: 12),
            if (!enabled)
              Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: Text(codexText(context, 'الإشعارات داخل التطبيق متوقفة من الإعدادات.'))),
              )
            else
              notifications.when(
                loading: () => const CodexLoadingSkeleton(),
                error: (_, __) => Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(codexText(context, 'تعذر تحميل الإشعارات الآن.')),
                    TextButton(onPressed: () => ref.invalidate(notificationsProvider), child: Text(codexText(context, 'إعادة المحاولة'))),
                  ]),
                ),
                data: (items) {
                  final allItems = [...items, ..._olderNotifications];
                  final hasMore = _hasMore && (items.length == 100 || _olderNotifications.isNotEmpty);
                  if (allItems.isEmpty) return const _EmptyNotifications(hasAny: false);
                  return Column(
                    children: [
                      for (var index = 0; index < allItems.length; index++) ...[
                        if (index > 0) const SizedBox(height: 10),
                        _NotificationTile(item: allItems[index], ref: ref, onRead: () => _markOlderRead(allItems[index].id)),
                      ],
                      if (hasMore) ...[
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: _loadingOlder ? null : () => _loadOlder(items),
                          icon: _loadingOlder
                              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Icon(Icons.expand_more_rounded),
                          label: Text(_loadingOlder ? codexText(context, 'جارٍ تحميل الأقدم...') : codexText(context, 'تحميل إشعارات أقدم')),
                        ),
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
  const _NotificationTile({required this.item, required this.ref, required this.onRead});
  final CodexNotification item;
  final WidgetRef ref;
  final VoidCallback onRead;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final overdue = const {'task_overdue', 'client_follow_up_overdue', 'sales_follow_up_overdue'}.contains(item.category);
    final color = overdue ? colors.error : colors.primary;
    final date = item.createdAt.toLocal();
    final dateText = date.day.toString() + '/' +
        date.month.toString() + '/' + date.year.toString() +
        ' • ' + date.hour.toString().padLeft(2, '0') +
        ':' + date.minute.toString().padLeft(2, '0');
    return Card(
      margin: EdgeInsets.zero,
      color: colors.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: colors.outlineVariant.withOpacity(.72))),
      clipBehavior: Clip.antiAlias,
      child: Container(
        decoration: BoxDecoration(
          border: BorderDirectional(
            start: BorderSide(
              color: item.isRead ? colors.outlineVariant : color,
              width: item.isRead ? 2 : 4,
            ),
          ),
        ),
        child: ListTile(
          contentPadding: const EdgeInsetsDirectional.fromSTEB(14, 10, 10, 10),
          leading: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: color.withOpacity(.09),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(
              overdue ? Icons.warning_amber_rounded : Icons.notifications_none_rounded,
              color: color,
            ),
          ),
          title: Text(
            item.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: item.isRead ? FontWeight.w600 : FontWeight.w900,
            ),
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Text(item.body + '\n' + dateText, maxLines: 3, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant, height: 1.4)),
          ),
          isThreeLine: true,
          trailing: item.isRead
              ? Icon(Icons.done_all_rounded, color: colors.tertiary)
              : IconButton(
                  tooltip: codexText(context, 'تمييز كمقروء'),
                  icon: const Icon(Icons.check_circle_outline_rounded),
                  onPressed: () async {
                    try {
                      await ref.read(notificationsRepositoryProvider).markRead(item.id);
                      if (!context.mounted) return;
                      onRead();
                      ref.invalidate(notificationsProvider);
                    } catch (error, stackTrace) {
                      AppLogger.error('Mark notification as read failed', error, stackTrace);
                      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(codexText(context, 'تعذر حفظ حالة القراءة.'))),
                      );
                    }
                  },
                ),
          onTap: () {
            final destination = notificationRouteFor(item);
            if (destination != null) context.push(destination);
          },
        ),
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
        Text(hasAny ? codexText(context, 'كل الإشعارات مقروءة') : codexText(context, 'لا توجد تنبيهات حالياً'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
        const SizedBox(height: 6),
        Text(codexText(context, 'ستظهر هنا تنبيهات المهام المتأخرة ومواعيد التسليم القريبة.')),
      ]),
    ),
  );
}


class _NotificationsHero extends StatelessWidget {
  const _NotificationsHero();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.outlineVariant.withOpacity(.65)),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: colors.primary.withOpacity(.09),
              borderRadius: BorderRadius.circular(15),
            ),
            child: Icon(Icons.notifications_active_outlined, color: colors.primary, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'WORKSPACE UPDATES',
                  style: TextStyle(
                    color: colors.primary,
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.0,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  codexText(context, 'مركز الإشعارات'),
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 4),
                Text(
                  codexText(context, 'تنبيهات المهام والمتابعات ومواعيد التسليم في مكان واحد.'),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
