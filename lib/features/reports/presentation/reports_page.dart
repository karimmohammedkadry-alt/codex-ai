import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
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
              const SizedBox(height: 18),
              const EmployeeTargetsPanel(),
            ]);
          },
        ),
      ),
    );
  }
}


class EmployeeTargetsPanel extends ConsumerStatefulWidget {
  const EmployeeTargetsPanel({super.key});
  @override
  ConsumerState<EmployeeTargetsPanel> createState() => _EmployeeTargetsPanelState();
}
class _EmployeeTargetsPanelState extends ConsumerState<EmployeeTargetsPanel> {
  Future<List<Map<String, dynamic>>>? _future;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= _load();
  }
  Future<List<Map<String, dynamic>>> _load() async {
    final client = ref.read(supabaseClientProvider);
    if (client == null) throw StateError('Supabase غير متصل');
    final rows = await client.from('employee_targets').select('id,employee_uid,metric_label,period_type,period_start,period_end,target_value,actual_value,unit').order('period_start', ascending: false).limit(100);
    final contacts = await client.rpc('get_chat_contacts') as List;
    final names = <String,String>{};
    for (final item in contacts) {
      final row = Map<String,dynamic>.from(item as Map);
      names[row['firebase_uid'] as String] = (row['full_name'] as String?) ?? (row['username'] as String?) ?? 'موظف';
    }
    return rows.map((row) => <String,dynamic>{...Map<String,dynamic>.from(row), 'employee_name': names[row['employee_uid']] ?? 'موظف'}).toList();
  }
  Future<void> _addTarget() async {
    final client = ref.read(supabaseClientProvider);
    if (client == null) return;
    try {
      final contacts = await client.rpc('get_chat_contacts') as List;
      final employees = contacts.map((e) => Map<String,dynamic>.from(e as Map)).toList();
      if (!mounted) return;
      final data = await showDialog<Map<String,dynamic>>(context: context, builder: (_) => _TargetDialog(employees: employees));
      if (data == null) return;
      await client.from('employee_targets').insert({
        ...data,
        'created_by_uid': client.auth.currentUser!.id,
      });
      setState(() => _future = _load());
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر حفظ الهدف: $error')));
    }
  }

  Future<void> _updateActual(Map<String, dynamic> target) async {
    final client = ref.read(supabaseClientProvider);
    if (client == null) return;
    final controller = TextEditingController(text: (target['actual_value'] ?? 0).toString());
    try {
      final value = await showDialog<double>(context: context, builder: (dialogContext) => AlertDialog(
        title: Text('تحديث إنجاز ${target['metric_label']}'),
        content: TextField(controller: controller, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'القيمة المحققة')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إلغاء')),
          FilledButton(onPressed: () {
            final parsed = double.tryParse(controller.text.trim());
            if (parsed != null && parsed >= 0) Navigator.pop(dialogContext, parsed);
          }, child: const Text('حفظ')),
        ],
      ));
      if (value == null) return;
      await client.from('employee_targets').update({'actual_value': value, 'updated_at': DateTime.now().toUtc().toIso8601String()}).eq('id', target['id']);
      if (mounted) setState(() => _future = _load());
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر تحديث الإنجاز: $error')));
    } finally {
      controller.dispose();
    }
  }
  @override
  Widget build(BuildContext context) {
    final canManage = ref.watch(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageTargets) ?? false;
    return Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        const Expanded(child: Text('الأهداف الأسبوعية والشهرية', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16))),
        if (canManage) IconButton(onPressed: _addTarget, icon: const Icon(Icons.add_circle_outline), tooltip: 'إضافة هدف'),
        IconButton(onPressed: () => setState(() => _future = _load()), icon: const Icon(Icons.refresh), tooltip: 'تحديث'),
      ]),
      const SizedBox(height: 8),
      FutureBuilder<List<Map<String,dynamic>>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) return const Padding(padding: EdgeInsets.all(18), child: Center(child: CircularProgressIndicator()));
          if (snapshot.hasError) return Text('تعذر تحميل الأهداف: ${snapshot.error}');
          final rows = snapshot.data ?? [];
          if (rows.isEmpty) return const Text('لم يتم تحديد أهداف للفريق بعد.');
          return Column(children: rows.map((row) {
            final target = (row['target_value'] as num?)?.toDouble() ?? 0;
            final actual = (row['actual_value'] as num?)?.toDouble() ?? 0;
            final ratio = target <= 0 ? 0.0 : (actual / target).clamp(0.0, 1.0).toDouble();
            final period = row['period_type'] == 'weekly' ? 'أسبوعي' : 'شهري';
            return Padding(padding: const EdgeInsets.only(top: 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text('${row['metric_label']} • ${row['employee_name']}', style: const TextStyle(fontWeight: FontWeight.w700))),
                Text(period, style: Theme.of(context).textTheme.bodySmall),
                if (canManage) IconButton(onPressed: () => _updateActual(row), icon: const Icon(Icons.edit_outlined, size: 18), tooltip: 'تحديث الإنجاز'),
              ]),
              const SizedBox(height: 6),
              LinearProgressIndicator(value: ratio, minHeight: 7, borderRadius: BorderRadius.circular(8)),
              const SizedBox(height: 4),
              Text('${actual.toStringAsFixed(0)} / ${target.toStringAsFixed(0)} ${row['unit']}', style: Theme.of(context).textTheme.bodySmall),
            ]));
          }).toList());
        },
      ),
    ])));
  }
}

class _TargetDialog extends StatefulWidget {
  const _TargetDialog({required this.employees});
  final List<Map<String,dynamic>> employees;
  @override
  State<_TargetDialog> createState() => _TargetDialogState();
}
class _TargetDialogState extends State<_TargetDialog> {
  final _label = TextEditingController();
  final _value = TextEditingController();
  String _period = 'weekly';
  String? _employee;
  @override
  void dispose() { _label.dispose(); _value.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => Directionality(textDirection: TextDirection.rtl, child: AlertDialog(
    title: const Text('تحديد هدف للموظف'),
    content: SizedBox(width: 420, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
      TextField(controller: _label, decoration: const InputDecoration(labelText: 'اسم المؤشر (مثل عدد العملاء الجدد)')),
      const SizedBox(height: 10),
      TextField(controller: _value, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'القيمة المستهدفة')),
      const SizedBox(height: 10),
      DropdownButtonFormField<String>(initialValue: _period, decoration: const InputDecoration(labelText: 'الفترة'), items: const [
        DropdownMenuItem(value: 'weekly', child: Text('أسبوعي')),
        DropdownMenuItem(value: 'monthly', child: Text('شهري')),
      ], onChanged: (v) => setState(() => _period = v ?? 'weekly')),
      const SizedBox(height: 10),
      DropdownButtonFormField<String>(initialValue: _employee, decoration: const InputDecoration(labelText: 'الموظف'), items: widget.employees.map((e) => DropdownMenuItem(value: e['firebase_uid'] as String, child: Text((e['full_name'] as String?) ?? (e['username'] as String?) ?? 'موظف'))).toList(), onChanged: (v) => setState(() => _employee = v)),
    ]))),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
      FilledButton(onPressed: () {
        final value = double.tryParse(_value.text.trim());
        if (_label.text.trim().isEmpty || value == null || value <= 0 || _employee == null) return;
        final now = DateTime.now();
        final start = _period == 'weekly' ? DateTime(now.year, now.month, now.day - (now.weekday - 1)) : DateTime(now.year, now.month, 1);
        final end = _period == 'weekly' ? start.add(const Duration(days: 6)) : DateTime(now.year, now.month + 1, 0);
        Navigator.pop(context, {
          'employee_uid': _employee, 'metric_key': _label.text.trim().toLowerCase().replaceAll(' ', '_'),
          'metric_label': _label.text.trim(), 'period_type': _period,
          'period_start': start.toIso8601String().substring(0,10), 'period_end': end.toIso8601String().substring(0,10),
          'target_value': value, 'unit': 'count',
        });
      }, child: const Text('حفظ الهدف')),
    ],
  ));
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
