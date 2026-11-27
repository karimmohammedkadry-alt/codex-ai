import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/codex_theme.dart';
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
        appBar: AppBar(title: const Text('تقارير الأداء'), actions: [
          IconButton(tooltip: 'تحديث', onPressed: () => ref.invalidate(operationsSnapshotProvider), icon: const Icon(Icons.refresh)),
        ]),
        body: snapshot.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, __) => Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('تعذر تحميل مؤشرات الأداء'),
            TextButton(onPressed: () => ref.invalidate(operationsSnapshotProvider), child: const Text('إعادة المحاولة')),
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
            return ListView(padding: const EdgeInsets.all(16), children: [
              Text('مؤشرات تشغيل CODEX', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              const Text('ملخص العملاء والمهام ونشاط التواصل من قاعدة البيانات.', style: TextStyle(color: CodexColors.secondary)),
              const SizedBox(height: 16),
              _Metric(label: 'العملاء الظاهرون للمستخدم', value: '${data.clients}', icon: Icons.people_outline),
              _Metric(label: 'إجمالي المهام', value: '${data.tasks.length}', icon: Icons.task_alt),
              _Metric(label: 'مهام مكتملة', value: '$completed', icon: Icons.check_circle_outline),
              _Metric(label: 'مهام متأخرة', value: '$overdue', icon: Icons.warning_amber_outlined),
              _Metric(label: 'مهام مستحقة اليوم', value: '$dueToday', icon: Icons.today_outlined),
              _Metric(label: 'أنشطة CRM', value: '${data.activities}', icon: Icons.forum_outlined),
              const SizedBox(height: 16),
              Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('معدل إنجاز المهام', style: TextStyle(fontWeight: FontWeight.w800)),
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
  Widget build(BuildContext context) => Card(child: ListTile(leading: Icon(icon, color: CodexColors.primary), title: Text(label), trailing: Text(value, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800))));
}
