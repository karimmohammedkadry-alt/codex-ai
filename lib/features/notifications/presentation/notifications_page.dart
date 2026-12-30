import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/widgets/codex_loading_skeleton.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../settings/presentation/settings_providers.dart';
import '../data/notifications_repository.dart';
import 'notifications_providers.dart';
import '../../../core/providers/core_providers.dart';

enum _NotificationFilter { all, unread, tasks, automation, general }

class NotificationsPage extends ConsumerStatefulWidget {
  const NotificationsPage({super.key});

  @override
  ConsumerState<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends ConsumerState<NotificationsPage>
    with WidgetsBindingObserver {
  _NotificationFilter _filter = _NotificationFilter.all;
  Timer? _permissionRefreshTimer;
  bool _refreshingAccess = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startPermissionRefresh();
  }

  void _startPermissionRefresh() {
    _permissionRefreshTimer?.cancel();
    _permissionRefreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted || WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        return;
      }
      _refreshAccessAndNotifications();
    });
  }

  Future<void> _refreshAccessAndNotifications() async {
    if (!mounted || _refreshingAccess) return;
    _refreshingAccess = true;
    if (mounted) setState(() {});
    try {
      // Resolve the new policy first. Refreshing both providers at once could
      // let notificationsProvider observe the previous cached policy while
      // the policy request is still in flight.
      ref.invalidate(accessPolicyProvider);
      await ref.read(accessPolicyProvider.future);
      if (!mounted) return;
      ref.invalidate(notificationsProvider);
    } catch (_) {
      // Fail closed: notificationsProvider already returns an empty list when
      // no current policy is available. A later timer/resume retries.
      if (mounted) ref.invalidate(notificationsProvider);
    } finally {
      _refreshingAccess = false;
      if (mounted) setState(() {});
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshAccessAndNotifications();
    }
  }

  @override
  void dispose() {
    _permissionRefreshTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  String _filterLabel(_NotificationFilter filter) => switch (filter) {
    _NotificationFilter.all => 'الكل',
    _NotificationFilter.unread => 'غير مقروء',
    _NotificationFilter.tasks => 'المهام',
    _NotificationFilter.automation => 'الأتمتة',
    _NotificationFilter.general => 'أخرى',
  };

  List<CodexNotification> _filtered(List<CodexNotification> items) {
    return items.where((item) => switch (_filter) {
      _NotificationFilter.all => true,
      _NotificationFilter.unread => !item.isRead,
      _NotificationFilter.tasks =>
        !item.category.startsWith('automation') &&
        (item.relatedEntityType == 'task' || item.category.startsWith('task_')),
      _NotificationFilter.automation => item.category.startsWith('automation'),
      _NotificationFilter.general =>
        !item.category.startsWith('automation') &&
        item.relatedEntityType != 'task' &&
        !item.category.startsWith('task_'),
    }).toList();
  }

  String _destination(CodexNotification item) => switch (item.relatedEntityType) {
    'client' => '/clients',
    'client_activity' => '/crm',
    'project' => '/projects',
    'task' => '/tasks',
    'contract' => '/contracts',
    'infrastructure_monitor' => '/infrastructure',
    'weekly_owner_report' => '/reports',
    _ => '/notifications',
  };

  IconData _icon(CodexNotification item) {
    if (item.category == 'task_overdue') return Icons.warning_amber_rounded;
    if (item.category == 'task_due_soon') return Icons.schedule_rounded;
    if (item.category.startsWith('automation')) return Icons.auto_mode_rounded;
    if (item.relatedEntityType == 'client_activity') {
      return Icons.forum_outlined;
    }
    if (item.relatedEntityType == 'client') {
      return Icons.person_outline_rounded;
    }
    if (item.relatedEntityType == 'project') return Icons.folder_outlined;
    if (item.relatedEntityType == 'infrastructure_monitor') {
      return Icons.monitor_heart_outlined;
    }
    if (item.relatedEntityType == 'weekly_owner_report') {
      return Icons.assessment_outlined;
    }
    return Icons.notifications_outlined;
  }

  Color _accent(CodexNotification item, BuildContext context) {
    if (item.category == 'task_overdue') return Colors.red;
    if (item.category == 'task_due_soon') return Colors.orange;
    return Theme.of(context).colorScheme.primary;
  }

  Future<void> _markAllRead(List<CodexNotification> items) async {
    final unreadIds = items.where((item) => !item.isRead).map((item) => item.id).toList();
    if (unreadIds.isEmpty) return;
    try {
      await ref.read(notificationsRepositoryProvider).markAllRead(unreadIds);
      ref.invalidate(notificationsProvider);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر تحديث حالة الإشعارات في قاعدة البيانات.')),
        );
      }
    }
  }

  Future<void> _openNotification(CodexNotification item) async {
    if (!item.isRead) {
      try {
        await ref.read(notificationsRepositoryProvider).markRead(item.id);
        ref.invalidate(notificationsProvider);
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تعذر حفظ حالة القراءة.')),
          );
        }
        return;
      }
    }
    if (!mounted) return;
    final destination = _destination(item);
    if (destination != '/notifications') context.push(destination);
  }

  @override
  Widget build(BuildContext context) {
    final preferences = ref.watch(userPreferencesProvider);
    final enabled = preferences.valueOrNull?.notificationsEnabled ?? false;
    final notifications = ref.watch(notificationsProvider);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('مركز الإشعارات'),
          actions: [
            notifications.when(
              loading: () => const SizedBox.shrink(),
              error: (_, __) => const SizedBox.shrink(),
              data: (items) => TextButton(
                onPressed: !enabled || items.every((item) => item.isRead)
                    ? null
                    : () => _markAllRead(items),
                child: const Text('قراءة الكل'),
              ),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: preferences.isLoading
            ? const CodexLoadingSkeleton()
            : preferences.hasError
                ? const Center(child: Text('تعذر تحميل تفضيلات الإشعارات.'))
                : !enabled
                    ? const Center(child: Text('الإشعارات داخل التطبيق متوقفة من الإعدادات.'))
                    : _refreshingAccess
                ? const CodexLoadingSkeleton()
                : notifications.when(
                loading: () => const CodexLoadingSkeleton(),
                error: (_, __) => Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Text('تعذر تحميل الإشعارات من قاعدة البيانات'),
                    TextButton(
                      onPressed: () => ref.invalidate(notificationsProvider),
                      child: const Text('إعادة المحاولة'),
                    ),
                  ]),
                ),
                data: (items) {
                  final unreadCount = items.where((item) => !item.isRead).length;
                  final visibleItems = _filtered(items);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                        child: Row(
                          children: [
                            Text(
                              '$unreadCount غير مقروء',
                              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              '${items.length} إشعار',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        child: Row(
                          children: _NotificationFilter.values.map((filter) {
                            return Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 4),
                              child: FilterChip(
                                label: Text(_filterLabel(filter)),
                                selected: _filter == filter,
                                onSelected: (_) => setState(() => _filter = filter),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                      Expanded(
                        child: visibleItems.isEmpty
                            ? _EmptyNotifications(
                                hasAny: items.isNotEmpty,
                                filtered: items.isNotEmpty,
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                                itemCount: visibleItems.length,
                                separatorBuilder: (_, __) => const SizedBox(height: 10),
                                itemBuilder: (context, index) {
                                  final item = visibleItems[index];
                                  final color = _accent(item, context);
                                  final date = item.createdAt.toLocal();
                                  final dateText = date.day.toString() + '/' +
                                      date.month.toString() + '/' + date.year.toString() +
                                      ' • ' + date.hour.toString().padLeft(2, '0') +
                                      ':' + date.minute.toString().padLeft(2, '0');
                                  return Card(
                                    child: ListTile(
                                      leading: CircleAvatar(
                                        backgroundColor: color.withOpacity(.12),
                                        child: Icon(_icon(item), color: color),
                                      ),
                                      title: Text(
                                        item.title,
                                        style: TextStyle(
                                          fontWeight: item.isRead
                                              ? FontWeight.w600
                                              : FontWeight.w900,
                                        ),
                                      ),
                                      subtitle: Text(item.body + '\n' + dateText),
                                      isThreeLine: true,
                                      trailing: item.isRead
                                          ? const Icon(Icons.done_all, color: Colors.green)
                                          : const Icon(Icons.circle, size: 9, color: Colors.blue),
                                      onTap: () => _openNotification(item),
                                    ),
                                  );
                                },
                              ),
                      ),
                    ],
                  );
                },
              ),
      ),
    );
  }
}

class _EmptyNotifications extends StatelessWidget {
  const _EmptyNotifications({required this.hasAny, required this.filtered});
  final bool hasAny;
  final bool filtered;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(
          hasAny ? Icons.mark_email_read_outlined : Icons.notifications_none,
          size: 54,
          color: Theme.of(context).colorScheme.primary,
        ),
        const SizedBox(height: 12),
        Text(
          filtered ? 'مفيش إشعارات في التصنيف ده' : 'لا توجد تنبيهات حالياً',
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
        ),
        const SizedBox(height: 6),
        const Text('هتظهر هنا تنبيهات المهام والأحداث المهمة داخل CODEX.'),
      ]),
    ),
  );
}
