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
    return Directionality(
      textDirection: TextDirection.rtl,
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
            final overdue = data.tasks.where((t) => t.status != TaskStatus.done && t.status != TaskStatus.cancelled && t.dueAt.isBefore(now)).length;
            final dueToday = data.tasks.where((t) => t.status != TaskStatus.done && t.status != TaskStatus.cancelled && t.dueAt.year == now.year && t.dueAt.month == now.month && t.dueAt.day == now.day).length;
            final completion = data.tasks.isEmpty ? 0.0 : completed / data.tasks.length;
            return ListView(padding: const EdgeInsets.fromLTRB(16, 18, 16, 32), children: [
              Container(padding: const EdgeInsets.all(22), decoration: BoxDecoration(gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF08172E), Color(0xFF164A91), Color(0xFF087FC3)]), borderRadius: BorderRadius.circular(22)), child: const Row(children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('مركز التقارير والتحليلات', style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900)),
                  SizedBox(height: 6), Text('قراءة سريعة لمؤشرات التشغيل والأداء.', style: TextStyle(color: Color(0xFFDCEBFF), fontSize: 11)),
                ])),
                Icon(Icons.query_stats_rounded, color: Colors.white, size: 36),
              ])),
              const SizedBox(height: 10),
              const Text('البيانات المعروضة تُقرأ مباشرة من جداول العملاء والمهام وأنشطة CRM في Supabase، وفق صلاحيات حسابك.', style: TextStyle(color: CodexColors.secondary, fontSize: 11)),
              const SizedBox(height: 14),
              LayoutBuilder(builder: (context, box) {
                final columns = box.maxWidth >= 900 ? 3 : box.maxWidth >= 520 ? 2 : 1;
                final itemWidth = (box.maxWidth - (columns - 1) * 10) / columns;
                final metrics = [
                  _Metric(label: 'العملاء الظاهرون للمستخدم', value: '${data.clients}', icon: Icons.people_outline),
                  _Metric(label: 'إجمالي المهام', value: '${data.tasks.length}', icon: Icons.task_alt),
                  _Metric(label: 'مهام مكتملة', value: '$completed', icon: Icons.check_circle_outline),
                  _Metric(label: 'مهام متأخرة', value: '$overdue', icon: Icons.warning_amber_outlined),
                  _Metric(label: 'مهام مستحقة اليوم', value: '$dueToday', icon: Icons.today_outlined),
                  _Metric(label: 'أنشطة CRM', value: '${data.activities}', icon: Icons.forum_outlined),
                ];
                return Wrap(spacing: 10, runSpacing: 10, children: [
                  for (final metric in metrics) SizedBox(width: itemWidth, child: metric),
                ]);
              }),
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
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(width: 38, height: 38, decoration: BoxDecoration(color: CodexColors.primary.withOpacity(.09), borderRadius: BorderRadius.circular(12)), child: Icon(icon, color: CodexColors.primary, size: 20)),
        const SizedBox(height: 13),
        Text(value, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
        const SizedBox(height: 4),
        Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.35)),
      ]),
    ),
  );
}
