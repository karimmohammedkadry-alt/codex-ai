import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import '../../../core/theme/codex_theme.dart';
import '../../../core/utils/uuid.dart';
import '../../clients/domain/client.dart';
import '../../clients/presentation/clients_providers.dart';
import '../domain/task_item.dart';
import 'tasks_providers.dart';

class TasksPage extends ConsumerWidget {
  const TasksPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final tasks = ref.watch(tasksProvider);
    final policy = ref.watch(accessPolicyProvider);
    return Directionality(
      textDirection: (Localizations.localeOf(context).languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr),
      child: Scaffold(
        appBar: AppBar(title: Text(isArabic ? 'المهام والأنشطة' : 'Tasks & activities')),
        floatingActionButton: policy.maybeWhen(
          data: (access) => access.allows(CodexPermission.manageTasks)
              ? FloatingActionButton.extended(
                  onPressed: () => _createTask(context, ref),
                  icon: const Icon(Icons.add_task),
                  label: Text(isArabic ? 'مهمة جديدة' : 'New task'),
                )
              : null,
          orElse: () => null,
        ),
        body: tasks.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Center(child: Text(isArabic ? 'تعذر تحميل المهام: $error' : 'Could not load tasks: $error')),
          data: (items) {
            final open = items.where((t) => _isOpen(t)).length;
            final overdue = items.where((t) => _isOpen(t) && t.dueAt?.isBefore(DateTime.now()) == true).length;
            return ListView(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 96),
              children: [
                LayoutBuilder(builder: (context, constraints) {
                  final cardWidth = constraints.maxWidth < 390 ? (constraints.maxWidth - 10) / 2 : (constraints.maxWidth - 20) / 3;
                  return Wrap(spacing: 10, runSpacing: 10, children: [
                    SizedBox(width: cardWidth, child: _SummaryCard(label: isArabic ? 'كل المهام' : 'All tasks', value: '${items.length}', icon: Icons.checklist)),
                    SizedBox(width: cardWidth, child: _SummaryCard(label: isArabic ? 'مفتوحة' : 'Open', value: '$open', icon: Icons.pending_actions)),
                    SizedBox(width: cardWidth, child: _SummaryCard(label: isArabic ? 'متأخرة' : 'Overdue', value: '$overdue', icon: Icons.warning_amber_rounded)),
                  ]);
                }),
                const SizedBox(height: 16),
                if (items.isEmpty)
                  Card(child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(children: [
                      Icon(Icons.task_alt, size: 44, color: Theme.of(context).colorScheme.onSurfaceVariant),
                      SizedBox(height: 10),
                      Text(isArabic ? 'لا توجد مهام حتى الآن' : 'No tasks yet', style: TextStyle(fontWeight: FontWeight.w700)),
                      Text(isArabic ? 'أنشئ أول مهمة لتنظيم يومك' : 'Create your first task to organize your day', style: TextStyle(color: CodexColors.secondary)),
                    ]),
                  ))
                else
                  ...items.map((task) => Card(
                    margin: const EdgeInsets.only(bottom: 9),
                    child: ListTile(
                      leading: Checkbox(
                        value: task.status == TaskStatus.done,
                        onChanged: policy.valueOrNull?.allows(CodexPermission.manageTasks) == true
                            ? (checked) async {
                                await ref.read(tasksActionsProvider).save(_copyTask(task, status: checked == true ? TaskStatus.done : TaskStatus.todo));
                              }
                            : null,
                      ),
                      title: Text(task.title, style: TextStyle(
                        fontWeight: FontWeight.w700,
                        decoration: task.status == TaskStatus.done ? TextDecoration.lineThrough : null,
                      )),
                      subtitle: Text(
                        '${_taskStatusLabel(task.status, isArabic)} • ${isArabic ? 'أولوية' : 'Priority'} ${_priorityLabel(task.priority, isArabic)}\n${_date(task.dueAt, isArabic)}${task.clientName.isEmpty ? '' : ' • ${task.clientName}'}',
                        maxLines: 2,
                      ),
                      isThreeLine: true,
                      trailing: (policy.valueOrNull?.allows(CodexPermission.manageTeamTasks) == true)
                          ? PopupMenuButton<String>(
                              onSelected: (value) async {
                                if (value == 'delete') {
                                  final confirmed = await showDialog<bool>(
                                    context: context,
                                    builder: (dialogContext) => AlertDialog(
                                      title: Text(isArabic ? 'حذف المهمة؟' : 'Delete task?'),
                                      content: Text(isArabic ? 'لن يمكن استعادة المهمة بعد حذفها.' : 'This task cannot be recovered after deletion.'),
                                      actions: [
                                        TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(isArabic ? 'إلغاء' : 'Cancel')),
                                        FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(isArabic ? 'حذف' : 'Delete')),
                                      ],
                                    ),
                                  );
                                  if (confirmed == true) await ref.read(tasksActionsProvider).delete(task.id);
                                } else {
                                  final next = TaskStatus.values[(task.status.index + 1) % TaskStatus.values.length];
                                  await ref.read(tasksActionsProvider).save(_copyTask(task, status: next));
                                }
                              },
                              itemBuilder: (_) => [
                                PopupMenuItem(value: 'status', child: Text(isArabic ? 'تغيير الحالة' : 'Change status')),
                                PopupMenuItem(value: 'delete', child: Text(isArabic ? 'حذف' : 'Delete')),
                              ],
                            )
                          : null,
                    ),
                  )),
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _createTask(BuildContext context, WidgetRef ref) async {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final clients = ref.read(clientsProvider).valueOrNull ?? const <Client>[];
    final task = await showDialog<TaskItem>(
      context: context,
      builder: (_) => _TaskFormDialog(clients: clients),
    );
    if (task == null) return;
    try {
      await ref.read(tasksActionsProvider).save(task);
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(isArabic ? 'تعذر حفظ المهمة: $error' : 'Could not save task: $error')));
      }
    }
  }
}

class _TaskFormDialog extends StatefulWidget {
  const _TaskFormDialog({required this.clients});
  final List<Client> clients;
  @override
  State<_TaskFormDialog> createState() => _TaskFormDialogState();
}

class _TaskFormDialogState extends State<_TaskFormDialog> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();
  TaskPriority _priority = TaskPriority.medium;
  DateTime _due = DateTime.now().add(const Duration(days: 1));
  String _clientId = '';
  String _clientName = '';

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    return Directionality(
    textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
    child: AlertDialog(
      title: Text(isArabic ? 'إنشاء مهمة' : 'Create task'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextFormField(
                controller: _title,
                decoration: InputDecoration(labelText: isArabic ? 'عنوان المهمة' : 'Task title'),
                validator: (value) => value == null || value.trim().isEmpty ? (isArabic ? 'اكتب عنوان المهمة' : 'Enter a task title') : null,
              ),
              const SizedBox(height: 10),
              TextField(controller: _description, maxLines: 2, decoration: InputDecoration(labelText: isArabic ? 'الوصف (اختياري)' : 'Description (optional)')),
              const SizedBox(height: 10),
              DropdownButtonFormField<TaskPriority>(
                value: _priority,
                decoration: InputDecoration(labelText: isArabic ? 'الأولوية' : 'Priority'),
                items: TaskPriority.values.map((value) => DropdownMenuItem(value: value, child: Text(_priorityLabel(value, isArabic)))).toList(),
                onChanged: (value) { if (value != null) setState(() => _priority = value); },
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: _clientId,
                decoration: InputDecoration(labelText: isArabic ? 'ربط بعميل (اختياري)' : 'Link client (optional)'),
                items: [
                  DropdownMenuItem(value: '', child: Text(isArabic ? 'بدون عميل' : 'No client')),
                  ...widget.clients.map((client) => DropdownMenuItem(value: client.id, child: Text(client.name))),
                ],
                onChanged: (value) {
                  setState(() {
                    _clientId = value ?? '';
                    final matches = widget.clients.where((client) => client.id == _clientId);
                    _clientName = matches.isEmpty ? '' : matches.first.name;
                  });
                },
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: context,
                    firstDate: DateTime.now().subtract(const Duration(days: 365)),
                    lastDate: DateTime.now().add(const Duration(days: 3650)),
                    initialDate: _due,
                  );
                  if (picked != null) setState(() => _due = picked);
                },
                icon: const Icon(Icons.calendar_month),
                label: Text('${isArabic ? 'موعد التسليم' : 'Due date'}: ${_date(_due, isArabic)}'),
              ),
            ]),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(isArabic ? 'إلغاء' : 'Cancel')),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(context, TaskItem(
              id: generateUuidV4(),
              title: _title.text.trim(),
              description: _description.text.trim(),
              status: TaskStatus.todo,
              priority: _priority,
              dueAt: _due,
              clientId: _clientId,
              clientName: _clientName,
            ));
          },
          child: Text(isArabic ? 'حفظ' : 'Save'),
        ),
      ],
    ),
  );
  }
}

String _priorityLabel(TaskPriority priority, bool isArabic) => switch (priority) {
  TaskPriority.low => isArabic ? 'منخفضة' : 'Low',
  TaskPriority.medium => isArabic ? 'متوسطة' : 'Medium',
  TaskPriority.high => isArabic ? 'عالية' : 'High',
  TaskPriority.urgent => isArabic ? 'عاجلة' : 'Urgent',
};

String _taskStatusLabel(TaskStatus status, bool isArabic) => switch (status) {
  TaskStatus.todo => isArabic ? 'قيد الانتظار' : 'To do',
  TaskStatus.inProgress => isArabic ? 'قيد التنفيذ' : 'In progress',
  TaskStatus.blocked => isArabic ? 'متوقفة' : 'Blocked',
  TaskStatus.done => isArabic ? 'مكتملة' : 'Done',
  TaskStatus.cancelled => isArabic ? 'ملغاة' : 'Cancelled',
};

bool _isOpen(TaskItem task) => task.status != TaskStatus.done && task.status != TaskStatus.cancelled;
TaskItem _copyTask(TaskItem task, {TaskStatus? status}) => TaskItem(
  id: task.id,
  title: task.title,
  description: task.description,
  status: status ?? task.status,
  priority: task.priority,
  dueAt: task.dueAt,
  clientId: task.clientId,
  clientName: task.clientName,
  assignedToUid: task.assignedToUid,
  createdByUid: task.createdByUid,
  projectId: task.projectId,
  estimatedMinutes: task.estimatedMinutes,
  actualMinutes: task.actualMinutes,
);
String _date(DateTime? date, bool isArabic) => date == null ? (isArabic ? 'بدون موعد' : 'No due date') : '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.label, required this.value, required this.icon});
  final String label;
  final String value;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(children: [
        Icon(icon, color: CodexColors.primary),
        const SizedBox(height: 5),
        Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        Text(label, style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ]),
    ),
  );
}
