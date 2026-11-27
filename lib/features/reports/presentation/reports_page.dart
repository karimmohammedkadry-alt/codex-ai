import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../clients/presentation/clients_providers.dart';
import '../../crm/presentation/crm_providers.dart';
import '../../tasks/domain/task_item.dart';
import '../../tasks/presentation/tasks_providers.dart';

class _OperationsSnapshot {
  const _OperationsSnapshot({required this.clients, required this.tasks, required this.activities});
  final int clients;
  final List<TaskItem> tasks;
  final int activities;
}

final operationsSnapshotProvider = FutureProvider<_OperationsSnapshot>((ref) async {
  final results = await Future.wait<Object>([
    ref.watch(clientsRepositoryProvider).getClients(),
    ref.watch(tasksRepositoryProvider).getTasks(),
    ref.watch(crmRepositoryProvider).getActivities(),
  ]);
  return _OperationsSnapshot(
    clients: (results[0] as List).length,
    tasks: results[1] as List<TaskItem>,
    activities: (results[2] as List).length,
  );
});

class ReportsPage extends ConsumerWidget {
  const ReportsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapshot = ref.watch(operationsSnapshotProvider);
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    return Directionality(
      textDirection: (Localizations.localeOf(context).languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr),
      child: Scaffold(
        appBar: AppBar(title: Text(isArabic ? 'تقارير الأداء' : 'Reports'), actions: [
          IconButton(tooltip: isArabic ? 'تحديث' : 'Refresh', onPressed: () => ref.invalidate(operationsSnapshotProvider), icon: const Icon(Icons.refresh)),
        ]),
        body: snapshot.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, __) => Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(isArabic ? 'تعذر تحميل مؤشرات الأداء' : 'Unable to load performance metrics'),
            TextButton(onPressed: () => ref.invalidate(operationsSnapshotProvider), child: Text(isArabic ? 'إعادة المحاولة' : 'Retry')),
          ])),
          data: (data) {
            final now = DateTime.now();
            final completed = data.tasks.where((t) => t.status == TaskStatus.done).length;
            final overdue = data.tasks.where((task) {
              final dueAt = task.dueAt;
              return task.status != TaskStatus.done && task.status != TaskStatus.cancelled && dueAt != null && dueAt.isBefore(now);
            }).length;
            final dueToday = data.tasks.where((task) {
              final dueAt = task.dueAt;
              return task.status != TaskStatus.done && task.status != TaskStatus.cancelled && dueAt != null && dueAt.year == now.year && dueAt.month == now.month && dueAt.day == now.day;
            }).length;
            final completion = data.tasks.isEmpty ? 0.0 : completed / data.tasks.length;
            return ListView(padding: const EdgeInsets.fromLTRB(12, 10, 12, 96), children: [
              Text(isArabic ? 'مؤشرات تشغيل CODEX' : 'CODEX Operations Overview', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Text(isArabic ? 'ملخص العملاء والمهام ونشاط التواصل من قاعدة البيانات.' : 'Summary of clients, tasks, and communication activity from the database.', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
              const SizedBox(height: 16),
              _Metric(label: isArabic ? 'العملاء الظاهرون للمستخدم' : 'Clients visible to you', value: '${data.clients}', icon: Icons.people_outline),
              _Metric(label: isArabic ? 'إجمالي المهام' : 'Total tasks', value: '${data.tasks.length}', icon: Icons.task_alt),
              _Metric(label: isArabic ? 'مهام مكتملة' : 'Completed tasks', value: '$completed', icon: Icons.check_circle_outline),
              _Metric(label: isArabic ? 'مهام متأخرة' : 'Overdue tasks', value: '$overdue', icon: Icons.warning_amber_outlined),
              _Metric(label: isArabic ? 'مهام مستحقة اليوم' : 'Tasks due today', value: '$dueToday', icon: Icons.today_outlined),
              _Metric(label: isArabic ? 'أنشطة CRM' : 'CRM activities', value: '${data.activities}', icon: Icons.forum_outlined),
              const SizedBox(height: 16),
              Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(isArabic ? 'معدل إنجاز المهام' : 'Task completion rate', style: TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                LinearProgressIndicator(value: completion, minHeight: 9, borderRadius: BorderRadius.circular(9)),
                const SizedBox(height: 8),
                Text('${(completion * 100).toStringAsFixed(0)}%'),
              ]))),
            ]);
          },
        ),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value, required this.icon});
  final String label;
  final String value;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Card(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(icon, color: Theme.of(context).colorScheme.primary), const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(label), const SizedBox(height: 4), Text(value, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800))]))])));
}
