import '../../../core/localization/codex_localization.dart';
import 'package:flutter/material.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/providers/core_providers.dart';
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
  String? _activeUid;

  void _markOlderRead(String id) {
    final index = _olderNotifications.indexWhere((item) => item.id == id);
    if (index < 0) return;
    final item = _olderNotifications[index];
    setState(() => _olderNotifications[index] = item.copyWithReadAt(DateTime.now().toUtc()));
  }

  Future<void> _loadOlder(List<CodexNotification> currentItems) async {
    if (_loadingOlder || !_hasMore) return;
    setState(() => _loadingOlder = true);
    final requestedUid = _activeUid;
    try {
      final page = await ref.read(notificationsRepositoryProvider).fetchNotifications(
        offset: currentItems.length + _olderNotifications.length,
      );
      if (!mounted || requestedUid != _activeUid) return;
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
  void initState() {
    super.initState();
    _activeUid = ref.read(supabaseClientProvider)?.auth.currentUser?.id;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(sessionUserProvider, (previous, next) {
      final nextUid = next.valueOrNull?.id;
      if (nextUid == _activeUid) return;
      _activeUid = nextUid;
      if (!mounted) return;
      setState(() {
        _olderNotifications.clear();
        _hasMore = true;
        _loadingOlder = false;
      });
    });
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
                tooltip: codexText(context, 'تمييز كمقروء'),
                icon: const Icon(Icons.done),
                onPressed: () async {
                  try {
                    await ref.read(notificationsRepositoryProvider).markRead(item.id);
                    if (context.mounted) onRead();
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
  Widget build(BuildContext context) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [Color(0xFF2563EB), Color(0xFF173B86), Color(0xFF080A0F)],
      ),
      borderRadius: BorderRadius.circular(24),
      boxShadow: [
        BoxShadow(color: const Color(0xFF2563EB).withValues(alpha: .13), blurRadius: 22, offset: const Offset(0, 10)),
      ],
    ),
    child: Stack(
      children: [
        PositionedDirectional(
          end: -28,
          top: -45,
          child: Container(
            width: 160,
            height: 160,
            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white.withValues(alpha: .09), width: 1.2)),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: .13), borderRadius: BorderRadius.circular(15), border: Border.all(color: Colors.white.withValues(alpha: .14))),
                child: const Icon(Icons.notifications_active_outlined, color: Colors.white, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('CODEX NOTIFICATION CENTER', style: TextStyle(color: Color(0xFFBFD4FF), fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: 1.0)),
                    SizedBox(height: 7),
                    Text(codexText(context, 'مركز الإشعارات'), style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
                    SizedBox(height: 5),
                    Text(codexText(context, 'تنبيهات المهام والمتابعات ومواعيد التسليم في مكان واحد.'), style: TextStyle(color: Color(0xFFDCE8FF), fontSize: 11, height: 1.6)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
