import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/layout/responsive.dart';
import '../../../core/providers/core_providers.dart';
import '../../tasks/domain/task_item.dart';
import '../../tasks/presentation/tasks_providers.dart';

class NotificationsPage extends ConsumerStatefulWidget {
  const NotificationsPage({super.key});
  @override
  ConsumerState<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends ConsumerState<NotificationsPage> {
  @override
  Widget build(BuildContext context) {
    final tasks = ref.watch(tasksProvider);
    final preferences = ref.watch(userPreferencesProvider);
    return Directionality(
      textDirection: Directionality.of(context),
      child: Scaffold(
        appBar: AppBar(title: const Text('مركز الإشعارات'), actions: [IconButton(tooltip: 'تحديث', onPressed: () => ref.invalidate(tasksProvider), icon: const Icon(Icons.refresh))]),
        body: tasks.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, __) => const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('تعذر تحميل تنبيهات المهام من قاعدة البيانات. تحقق من اتصالك وصلاحيات الوصول ثم أعد المحاولة.', textAlign: TextAlign.center))),
          data: (items) {
            if (preferences.valueOrNull?.notificationsEnabled == false) {
              return const _NotificationsDisabled();
            }
            final now = DateTime.now();
            final notifications = <_TaskNotice>[];
            for (final task in items.where((t) => t.status != TaskStatus.done && t.status != TaskStatus.cancelled)) {
              final overdue = task.dueAt.isBefore(now);
              final dueSoon = !overdue && task.dueAt.difference(now) <= const Duration(hours: 24);
              if (overdue) notifications.add(_TaskNotice(title: 'مهمة متأخرة', message: 'موعد «${task.title}» فات بالفعل', task: task, icon: Icons.warning_amber_rounded, color: Colors.red));
              else if (dueSoon) notifications.add(_TaskNotice(title: 'موعد تسليم قريب', message: 'مهمة «${task.title}» موعدها خلال 24 ساعة', task: task, icon: Icons.schedule, color: Colors.orange));
            }
            notifications.sort((a,b) => a.task.dueAt.compareTo(b.task.dueAt));
            if (notifications.isEmpty) return const _EmptyNotifications();
            return ResponsiveContent(child: ListView.separated(
              padding: const EdgeInsets.all(16), itemCount: notifications.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final item = notifications[index];
                return Card(child: ListTile(
                  leading: CircleAvatar(backgroundColor: item.color.withOpacity(.12), child: Icon(item.icon, color: item.color)),
                  title: Text(item.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text('${item.message}\n${item.task.dueAt.day}/${item.task.dueAt.month}/${item.task.dueAt.year}'),
                  isThreeLine: true,
                  onTap: () => context.push('/tasks'),
                ));
              },
            ));
          },
        ),
      ),
    );
  }

}

class _TaskNotice {
  const _TaskNotice({required this.title, required this.message, required this.task, required this.icon, required this.color});
  final String title, message;
  final TaskItem task;
  final IconData icon;
  final Color color;
}

class _EmptyNotifications extends StatelessWidget {
  const _EmptyNotifications();
  @override
  Widget build(BuildContext context) => Center(child: Padding(padding: const EdgeInsets.all(28), child: Column(mainAxisSize: MainAxisSize.min, children: [
    Icon(Icons.notifications_none, size: 54, color: Theme.of(context).colorScheme.primary),
    const SizedBox(height: 12), const Text('لا توجد تنبيهات حالياً', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
    const SizedBox(height: 6), const Text('ستظهر هنا تنبيهات المهام المتأخرة ومواعيد التسليم القريبة.'),
  ])));
}

class _NotificationsDisabled extends StatelessWidget {
  const _NotificationsDisabled();

  @override
  Widget build(BuildContext context) => const Center(
        child: Padding(
          padding: EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.notifications_off_outlined, size: 52),
              SizedBox(height: 12),
              Text('تنبيهات المهام متوقفة من الإعدادات.'),
              SizedBox(height: 6),
              Text('يمكنك إعادة تفعيلها في أي وقت من تفضيلات التطبيق.', textAlign: TextAlign.center),
            ],
          ),
        ),
      );
}
