import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../tasks/domain/task_item.dart';
import '../../tasks/presentation/tasks_providers.dart';
import '../../settings/presentation/settings_providers.dart';

class NotificationsPage extends ConsumerStatefulWidget {
  const NotificationsPage({super.key});
  @override
  ConsumerState<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends ConsumerState<NotificationsPage> {
  final Set<String> _dismissed = <String>{};

  @override
  Widget build(BuildContext context) {
    final tasks = ref.watch(tasksProvider);
    final enabled = ref.watch(notificationsEnabledProvider);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('مركز الإشعارات'), actions: [
          TextButton(onPressed: () => setState(() => _dismissed.addAll(_notificationIds(tasks.valueOrNull ?? const []))), child: const Text('قراءة الكل')),
        ]),
        body: !enabled
            ? const Center(child: Text('الإشعارات داخل التطبيق متوقفة من الإعدادات.'))
            : tasks.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, __) => Center(child: Column(mainAxisSize: MainAxisSize.min, children: [const Text('تعذر تحميل التنبيهات'), TextButton(onPressed: () => ref.invalidate(tasksProvider), child: const Text('إعادة المحاولة'))])),
          data: (items) {
            final now = DateTime.now();
            final notifications = <_TaskNotice>[];
            for (final task in items.where((t) => t.status != TaskStatus.done && t.status != TaskStatus.cancelled)) {
              final overdue = task.dueAt.isBefore(DateTime(now.year, now.month, now.day));
              final dueSoon = !overdue && task.dueAt.difference(now).inHours <= 24;
              if (overdue) notifications.add(_TaskNotice(id: 'overdue-${task.id}', title: 'مهمة متأخرة', message: 'موعد «${task.title}» فات بالفعل', task: task, icon: Icons.warning_amber_rounded, color: Colors.red));
              else if (dueSoon) notifications.add(_TaskNotice(id: 'soon-${task.id}', title: 'موعد تسليم قريب', message: 'مهمة «${task.title}» موعدها خلال 24 ساعة', task: task, icon: Icons.schedule, color: Colors.orange));
            }
            notifications.sort((a,b) => a.task.dueAt.compareTo(b.task.dueAt));
            final visible = notifications.where((n) => !_dismissed.contains(n.id)).toList();
            if (visible.isEmpty) return _EmptyNotifications(hasAny: notifications.isNotEmpty);
            return ListView.separated(
              padding: const EdgeInsets.all(16), itemCount: visible.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final item = visible[index];
                return Card(
                  child: ListTile(
                  leading: CircleAvatar(backgroundColor: item.color.withOpacity(.12), child: Icon(item.icon, color: item.color)),
                  title: Text(item.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text('${item.message}\n${item.task.dueAt.day}/${item.task.dueAt.month}/${item.task.dueAt.year}'),
                  isThreeLine: true,
                  trailing: IconButton(tooltip: 'تمييز كمقروء', icon: const Icon(Icons.done), onPressed: () => setState(() => _dismissed.add(item.id))),
                  onTap: () => context.push('/tasks'),
                ));
              },
            );
          },
        ),
      ),
    );
  }

  List<String> _notificationIds(List<TaskItem> tasks) {
    final now = DateTime.now();
    return tasks.where((t) => t.status != TaskStatus.done && t.status != TaskStatus.cancelled).expand((t) {
      final overdue = t.dueAt.isBefore(DateTime(now.year, now.month, now.day));
      final soon = !overdue && t.dueAt.difference(now).inHours <= 24;
      if (overdue) return ['overdue-${t.id}'];
      if (soon) return ['soon-${t.id}'];
      return <String>[];
    }).toList();
  }
}

class _TaskNotice {
  const _TaskNotice({required this.id, required this.title, required this.message, required this.task, required this.icon, required this.color});
  final String id, title, message;
  final TaskItem task;
  final IconData icon;
  final Color color;
}

class _EmptyNotifications extends StatelessWidget {
  const _EmptyNotifications({required this.hasAny});
  final bool hasAny;
  @override
  Widget build(BuildContext context) => Center(child: Padding(padding: const EdgeInsets.all(28), child: Column(mainAxisSize: MainAxisSize.min, children: [
    Icon(hasAny ? Icons.mark_email_read_outlined : Icons.notifications_none, size: 54, color: Theme.of(context).colorScheme.primary),
    const SizedBox(height: 12), Text(hasAny ? 'لا توجد إشعارات غير مقروءة' : 'لا توجد تنبيهات حالياً', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
    const SizedBox(height: 6), const Text('ستظهر هنا تنبيهات المهام المتأخرة ومواعيد التسليم القريبة.'),
  ])));
}
