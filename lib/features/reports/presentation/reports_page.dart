import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../clients/presentation/clients_providers.dart';
import '../../crm/domain/crm_activity.dart';
import '../../crm/presentation/crm_providers.dart';
import '../../tasks/domain/task_item.dart';
import '../../tasks/presentation/tasks_providers.dart';

class _OperationsSnapshot {
  const _OperationsSnapshot({
    required this.clients,
    required this.tasks,
    required this.activities,
  });

  final int clients;
  final List<TaskItem> tasks;
  final List<CrmActivity> activities;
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
    activities: results[2] as List<CrmActivity>,
  );
});

class ReportsPage extends ConsumerStatefulWidget {
  const ReportsPage({super.key});

  @override
  ConsumerState<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends ConsumerState<ReportsPage> {
  TaskStatus? _taskFilter;

  String _t(bool ar, String arabic, String english) => ar ? arabic : english;

  @override
  Widget build(BuildContext context) {
    final snapshot = ref.watch(operationsSnapshotProvider);
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    return Directionality(
      textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_t(isArabic, 'تقارير الأداء', 'Reports')),
          actions: [
            IconButton(
              tooltip: _t(isArabic, 'تحديث', 'Refresh'),
              onPressed: () => ref.invalidate(operationsSnapshotProvider),
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: snapshot.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, __) => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_t(isArabic, 'تعذر تحميل مؤشرات الأداء', 'Unable to load performance metrics')),
                TextButton(
                  onPressed: () => ref.invalidate(operationsSnapshotProvider),
                  child: Text(_t(isArabic, 'إعادة المحاولة', 'Retry')),
                ),
              ],
            ),
          ),
          data: (data) => _buildReport(context, data, isArabic),
        ),
      ),
    );
  }

  Widget _buildReport(BuildContext context, _OperationsSnapshot data, bool isArabic) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final activeTasks = data.tasks.where((task) => task.status != TaskStatus.cancelled).toList();
    final completed = data.tasks.where((task) => task.status == TaskStatus.done).length;
    final overdue = activeTasks.where((task) {
      final dueAt = task.dueAt;
      return task.status != TaskStatus.done && dueAt != null && dueAt.isBefore(today);
    }).length;
    final dueToday = activeTasks.where((task) {
      final dueAt = task.dueAt;
      return task.status != TaskStatus.done && dueAt != null &&
          dueAt.year == today.year && dueAt.month == today.month && dueAt.day == today.day;
    }).length;
    final completion = activeTasks.isEmpty ? 0.0 : completed / activeTasks.length;
    final pendingFollowUps = data.activities.where((activity) =>
        activity.isFollowUp && activity.status == CrmFollowUpStatus.pending).length;
    final completedFollowUps = data.activities.where((activity) =>
        activity.isFollowUp && activity.status == CrmFollowUpStatus.completed).length;
    final filteredTasks = _taskFilter == null
        ? data.tasks
        : data.tasks.where((task) => task.status == _taskFilter).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 28),
      children: [
        Text(
          _t(isArabic, 'مؤشرات تشغيل CODEX', 'CODEX Operations Overview'),
          style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        Text(
          _t(isArabic, 'الأرقام التالية محسوبة من السجلات المتاحة لحسابك.', 'Metrics below are calculated from records available to your account.'),
          style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 16),
        LayoutBuilder(builder: (context, constraints) {
          final columns = constraints.maxWidth >= 760 ? 3 : 2;
          final width = (constraints.maxWidth - (columns - 1) * 8) / columns;
          final metrics = <Widget>[
            _Metric(label: _t(isArabic, 'العملاء', 'Clients'), value: '${data.clients}', icon: Icons.people_outline),
            _Metric(label: _t(isArabic, 'إجمالي المهام', 'Total tasks'), value: '${data.tasks.length}', icon: Icons.task_alt),
            _Metric(label: _t(isArabic, 'مهام مكتملة', 'Completed tasks'), value: '$completed', icon: Icons.check_circle_outline),
            _Metric(label: _t(isArabic, 'مهام متأخرة', 'Overdue tasks'), value: '$overdue', icon: Icons.warning_amber_outlined),
            _Metric(label: _t(isArabic, 'مستحقة اليوم', 'Due today'), value: '$dueToday', icon: Icons.today_outlined),
            _Metric(label: _t(isArabic, 'متابعات معلقة', 'Pending follow-ups'), value: '$pendingFollowUps', icon: Icons.pending_actions_outlined),
          ];
          return Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [for (final metric in metrics) SizedBox(width: width, child: metric)],
          );
        }),
        const SizedBox(height: 18),
        _sectionTitle(context, _t(isArabic, 'إنجاز المهام', 'Task completion')),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  Expanded(child: Text(_t(isArabic, 'معدل الإنجاز من المهام غير الملغاة', 'Completion rate of non-cancelled tasks'))),
                  Text('${(completion * 100).toStringAsFixed(0)}%', style: const TextStyle(fontWeight: FontWeight.w800)),
                ]),
                const SizedBox(height: 12),
                LinearProgressIndicator(value: completion, minHeight: 9, borderRadius: BorderRadius.circular(9)),
                const SizedBox(height: 14),
                _statusRow(context, _t(isArabic, 'جديدة', 'To do'), data.tasks.where((t) => t.status == TaskStatus.todo).length, activeTasks.length),
                _statusRow(context, _t(isArabic, 'جارية', 'In progress'), data.tasks.where((t) => t.status == TaskStatus.inProgress).length, activeTasks.length),
                _statusRow(context, _t(isArabic, 'متوقفة', 'Blocked'), data.tasks.where((t) => t.status == TaskStatus.blocked).length, activeTasks.length),
                _statusRow(context, _t(isArabic, 'مكتملة', 'Completed'), completed, activeTasks.length),
                _statusRow(context, _t(isArabic, 'ملغاة', 'Cancelled'), data.tasks.where((t) => t.status == TaskStatus.cancelled).length, data.tasks.length),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        _sectionTitle(context, _t(isArabic, 'قائمة المهام', 'Task register')),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            ChoiceChip(
              label: Text(_t(isArabic, 'الكل', 'All')),
              selected: _taskFilter == null,
              onSelected: (_) => setState(() => _taskFilter = null),
            ),
            for (final status in TaskStatus.values)
              ChoiceChip(
                label: Text(_statusLabel(status, isArabic)),
                selected: _taskFilter == status,
                onSelected: (_) => setState(() => _taskFilter = status),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (filteredTasks.isEmpty)
          Card(child: Padding(
            padding: const EdgeInsets.all(18),
            child: Center(child: Text(_t(isArabic, 'لا توجد مهام بهذه الحالة', 'No tasks in this status'))),
          )),
        for (final task in filteredTasks)
          Card(
            child: ListTile(
              leading: Icon(_statusIcon(task.status), color: Theme.of(context).colorScheme.primary),
              title: Text(task.title, maxLines: 2, overflow: TextOverflow.ellipsis),
              subtitle: Text([
                _statusLabel(task.status, isArabic),
                _priorityLabel(task.priority, isArabic),
                if (task.dueAt != null) '${task.dueAt!.year}-${task.dueAt!.month.toString().padLeft(2, '0')}-${task.dueAt!.day.toString().padLeft(2, '0')}',
                if (task.clientName.trim().isNotEmpty) task.clientName,
              ].join(' • ')),
            ),
          ),
        const SizedBox(height: 18),
        _sectionTitle(context, _t(isArabic, 'نشاط CRM', 'CRM activity')),
        LayoutBuilder(builder: (context, constraints) {
          final columns = constraints.maxWidth >= 560 ? 2 : 1;
          final width = (constraints.maxWidth - (columns - 1) * 8) / columns;
          return Wrap(spacing: 8, runSpacing: 8, children: [
            SizedBox(width: width, child: _Metric(label: _t(isArabic, 'إجمالي الأنشطة', 'Total activities'), value: '${data.activities.length}', icon: Icons.forum_outlined)),
            SizedBox(width: width, child: _Metric(label: _t(isArabic, 'متابعات مكتملة', 'Completed follow-ups'), value: '$completedFollowUps', icon: Icons.task_alt_outlined)),
          ]);
        }),
        const SizedBox(height: 8),
        Text(
          _t(isArabic, 'المؤشرات لا تعرض بيانات مالية أو أداءً غير موجود في مصادر البيانات.', 'No financial or unsupported performance figures are inferred in these reports.'),
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }

  Widget _sectionTitle(BuildContext context, String title) => Text(
    title,
    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
  );

  Widget _statusRow(BuildContext context, String label, int count, int total) {
    final ratio = total == 0 ? 0.0 : (count / total).clamp(0.0, 1.0).toDouble();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(children: [
        SizedBox(width: 105, child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis)),
        Expanded(child: LinearProgressIndicator(value: ratio, minHeight: 7, borderRadius: BorderRadius.circular(8))),
        const SizedBox(width: 10),
        SizedBox(width: 28, child: Text('$count', textAlign: TextAlign.end)),
      ]),
    );
  }

  String _statusLabel(TaskStatus status, bool ar) => switch (status) {
    TaskStatus.todo => _t(ar, 'جديدة', 'To do'),
    TaskStatus.inProgress => _t(ar, 'جارية', 'In progress'),
    TaskStatus.blocked => _t(ar, 'متوقفة', 'Blocked'),
    TaskStatus.done => _t(ar, 'مكتملة', 'Completed'),
    TaskStatus.cancelled => _t(ar, 'ملغاة', 'Cancelled'),
  };

  String _priorityLabel(TaskPriority priority, bool ar) => switch (priority) {
    TaskPriority.low => _t(ar, 'أولوية منخفضة', 'Low priority'),
    TaskPriority.medium => _t(ar, 'أولوية متوسطة', 'Medium priority'),
    TaskPriority.high => _t(ar, 'أولوية عالية', 'High priority'),
    TaskPriority.urgent => _t(ar, 'عاجلة', 'Urgent'),
  };

  IconData _statusIcon(TaskStatus status) => switch (status) {
    TaskStatus.todo => Icons.radio_button_unchecked,
    TaskStatus.inProgress => Icons.pending_outlined,
    TaskStatus.blocked => Icons.pause_circle_outline,
    TaskStatus.done => Icons.check_circle_outline,
    TaskStatus.cancelled => Icons.cancel_outlined,
  };
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value, required this.icon});

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label),
          const SizedBox(height: 4),
          Text(value, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
        ])),
      ]),
    ),
  );
}
