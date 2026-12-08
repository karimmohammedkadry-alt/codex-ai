import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/layout/responsive.dart';
import '../../../core/security/access_policy.dart';
import '../../../core/utils/uuid.dart';
import '../../clients/presentation/clients_providers.dart';
import '../../users/data/user_management_repository.dart';
import '../../projects/presentation/projects_providers.dart';
import '../domain/task_item.dart';
import 'tasks_providers.dart';

final taskAssigneesProvider = FutureProvider<List<ManagedUser>>((ref) async {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) throw StateError('Supabase غير متاح');
  final rows = await client.from('app_users').select('firebase_uid,full_name,role,is_active').eq('is_active', true).order('full_name');
  return rows.map((row) => ManagedUser(uid: row['firebase_uid'] as String, fullName: row['full_name'] as String? ?? '—', role: row['role'] as String? ?? 'member', isActive: row['is_active'] as bool? ?? false)).toList();
});

class TaskFormPage extends ConsumerStatefulWidget {
  const TaskFormPage({super.key});
  @override
  ConsumerState<TaskFormPage> createState() => _TaskFormPageState();
}

class _TaskFormPageState extends ConsumerState<TaskFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _estimate = TextEditingController();
  TaskPriority _priority = TaskPriority.medium;
  DateTime _dueAt = DateTime.now().add(const Duration(days: 1));
  String? _clientId;
  String? _projectId;
  String? _assignee;
  bool _saving = false;

  @override
  void dispose() { _title.dispose(); _description.dispose(); _estimate.dispose(); super.dispose(); }

  Future<void> _pickDueDate() async {
    final now = DateTime.now();
    final date = await showDatePicker(context: context, initialDate: _dueAt, firstDate: DateTime(now.year - 1), lastDate: DateTime(now.year + 5));
    if (date != null && mounted) setState(() => _dueAt = DateTime(date.year, date.month, date.day, _dueAt.hour, _dueAt.minute));
    if (!mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_dueAt));
    if (time != null) setState(() => _dueAt = DateTime(_dueAt.year, _dueAt.month, _dueAt.day, time.hour, time.minute));
  }

  Future<void> _save() async {
    final currentPolicy = await ref.read(accessPolicyProvider.future);
    if (!currentPolicy.allows(CodexPermission.manageTasks)) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ليس لديك صلاحية إنشاء المهام.')),
      );
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final currentUid = ref.read(sessionUserProvider).valueOrNull?.id;
      final policy = await ref.read(accessPolicyProvider.future);
      final canAssignTeam = policy.allows(CodexPermission.manageTeamTasks);
      String? assignee = currentUid;
      if (canAssignTeam) {
        final availableAssignees = await ref.read(taskAssigneesProvider.future);
        assignee = _assignee ?? (availableAssignees.any((u) => u.uid == currentUid) ? currentUid : null);
      }
      if (assignee == null) throw StateError('اختر الموظف المسؤول عن المهمة.');
      String clientName = '';
      if (_clientId != null) {
        final clients = await ref.read(clientsProvider.future);
        clientName = clients.firstWhere((c) => c.id == _clientId).name;
      }
      final estimate = int.tryParse(_estimate.text.trim());
      final task = TaskItem(
        id: generateUuidV4(), title: _title.text.trim(), description: _description.text.trim(),
        status: TaskStatus.todo, priority: _priority, dueAt: _dueAt,
        clientId: _clientId ?? '', clientName: clientName,
        projectId: _projectId,
        assignedToUid: assignee, estimatedMinutes: estimate,
      );
      await ref.read(tasksActionsProvider).save(task);
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر حفظ المهمة: $e')));
    } finally { if (mounted) setState(() => _saving = false); }
  }

  @override
  Widget build(BuildContext context) {
    final policy = ref.watch(accessPolicyProvider).valueOrNull;
    final canCreateTasks = policy?.allows(CodexPermission.manageTasks) == true;
    final canAssignTeam = policy?.allows(CodexPermission.manageTeamTasks) == true;
    if (!canCreateTasks) {
      return const Scaffold(body: Center(child: Padding(
        padding: EdgeInsets.all(24),
        child: Text('ليس لديك صلاحية إنشاء المهام.'),
      )));
    }
    final clients = ref.watch(clientsProvider);
    final projects = ref.watch(projectsProvider);
    final users = canAssignTeam ? ref.watch(taskAssigneesProvider) : const AsyncData<List<ManagedUser>>([]);
    final currentUid = ref.watch(sessionUserProvider).valueOrNull?.id;
    return Directionality(textDirection: Directionality.of(context), child: Scaffold(
      appBar: AppBar(title: const Text('إنشاء مهمة')),
      body: ResponsiveContent(maxWidth: 760, child: Form(key: _formKey, child: ListView(padding: const EdgeInsets.all(16), children: [
        TextFormField(controller: _title, decoration: const InputDecoration(labelText: 'عنوان المهمة *'), validator: (v) => v == null || v.trim().isEmpty ? 'اكتب عنوان المهمة' : null),
        const SizedBox(height: 12),
        TextFormField(controller: _description, maxLines: 3, decoration: const InputDecoration(labelText: 'وصف وتعليمات المهمة')),
        const SizedBox(height: 12),
        DropdownButtonFormField<TaskPriority>(value: _priority, decoration: const InputDecoration(labelText: 'الأولوية'), items: TaskPriority.values.map((v) => DropdownMenuItem(value: v, child: Text(v.name == 'urgent' ? 'عاجلة' : v == TaskPriority.high ? 'عالية' : v == TaskPriority.medium ? 'متوسطة' : 'منخفضة'))).toList(), onChanged: (v) { if (v != null) setState(() => _priority = v); }),
        const SizedBox(height: 12),
        OutlinedButton.icon(onPressed: _pickDueDate, icon: const Icon(Icons.calendar_month), label: Text('موعد التسليم: ${_dueAt.day}/${_dueAt.month}/${_dueAt.year} - ${TimeOfDay.fromDateTime(_dueAt).format(context)}')),
        const SizedBox(height: 12),
        clients.when(
          loading: () => const LinearProgressIndicator(),
          error: (_, __) => const Text('تعذر تحميل قائمة العملاء. يمكنك حفظ المهمة دون ربط عميل.'),
          data: (items) => DropdownButtonFormField<String>(value: _clientId, isExpanded: true, decoration: const InputDecoration(labelText: 'ربط بعميل (اختياري)'), items: [const DropdownMenuItem(value: null, child: Text('بدون عميل')), ...items.map((c) => DropdownMenuItem(value: c.id, child: Text(c.name, overflow: TextOverflow.ellipsis)))], onChanged: (v) => setState(() => _clientId = v)),
        ),
        const SizedBox(height: 12),
        projects.when(
          loading: () => const LinearProgressIndicator(),
          error: (_, __) => const Text('تعذر تحميل المشاريع؛ يمكنك حفظ المهمة دون ربط مشروع.'),
          data: (items) => DropdownButtonFormField<String>(
            value: items.any((project) => project.id == _projectId) ? _projectId : null,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'ربط بمشروع (اختياري)'),
            items: [
              const DropdownMenuItem(value: null, child: Text('بدون مشروع')),
              ...items.map((project) => DropdownMenuItem(
                value: project.id,
                child: Text(project.name, overflow: TextOverflow.ellipsis),
              )),
            ],
            onChanged: (value) => setState(() => _projectId = value),
          ),
        ),
        const SizedBox(height: 12),
        if (canAssignTeam)
          users.when(
            loading: () => const LinearProgressIndicator(),
            error: (_, __) => const Text('تعذر تحميل الموظفين؛ لا يمكن اختيار موظف حتى تتوفر قائمة موثوقة.'),
            data: (items) { final selected = items.any((u) => u.uid == _assignee) ? _assignee : (items.any((u) => u.uid == currentUid) ? currentUid : null); return DropdownButtonFormField<String>(value: selected, isExpanded: true, decoration: const InputDecoration(labelText: 'إسناد المهمة إلى *'), items: items.map((u) => DropdownMenuItem(value: u.uid, child: Text('${u.fullName} • ${u.role}', overflow: TextOverflow.ellipsis))).toList(), onChanged: (v) => setState(() => _assignee = v), validator: (v) => v == null ? 'اختر الموظف' : null); },
          )
        else
          const ListTile(leading: Icon(Icons.person_outline), title: Text('سيتم إسناد المهمة إلى حسابك الحالي')),
        const SizedBox(height: 12),
        TextFormField(controller: _estimate, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'الوقت المتوقع بالدقائق (اختياري)'), validator: (v) => v != null && v.trim().isNotEmpty && int.tryParse(v.trim()) == null ? 'أدخل عدد دقائق صحيح' : null),
        const SizedBox(height: 24),
        FilledButton.icon(onPressed: _saving ? null : _save, icon: const Icon(Icons.save_outlined), label: Text(_saving ? 'جارٍ الحفظ...' : 'حفظ المهمة')),
      ]))),
    ));
  }
}
