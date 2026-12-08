import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/layout/responsive.dart';
import '../../../core/security/access_policy.dart';
import '../../../core/theme/codex_theme.dart';
import '../domain/task_item.dart';
import 'tasks_providers.dart';

class TasksPage extends ConsumerWidget {
  const TasksPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tasks = ref.watch(tasksProvider);
    final policy = ref.watch(accessPolicyProvider);
    final currentUserId = ref.watch(sessionUserProvider).valueOrNull?.id;
    final canViewTeamTasks = policy.valueOrNull?.allows(CodexPermission.manageTeamTasks) == true;
    final canUpdateTasks = policy.valueOrNull?.allows(CodexPermission.manageTasks) == true;
    return Directionality(
      textDirection: Directionality.of(context),
      child: Scaffold(
        appBar: AppBar(title: const Text('المهام والأنشطة'), actions: [IconButton(tooltip: 'تحديث', onPressed: () => ref.invalidate(tasksProvider), icon: const Icon(Icons.refresh))]),
        floatingActionButton: policy.valueOrNull?.allows(CodexPermission.manageTasks) == true ? FloatingActionButton.extended(onPressed: () => context.push('/tasks/new'), icon: const Icon(Icons.add_task), label: const Text('إنشاء مهمة')) : null,
        body: tasks.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('تعذر تحميل المهام من قاعدة البيانات. تحقق من اتصالك وصلاحيات الوصول ثم أعد المحاولة.', textAlign: TextAlign.center))),
          data: (items) {
            final visibleItems = tasksVisibleToUser(
              tasks: items,
              userId: currentUserId,
              canViewTeamTasks: canViewTeamTasks,
            );
            final open = visibleItems.where((t) => _isOpen(t)).length;
            final overdue = visibleItems.where((t) => _isOpen(t) && t.dueAt.isBefore(DateTime.now())).length;
            return ResponsiveContent(child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
              children: [
                LayoutBuilder(builder: (context, constraints) { final columns = constraints.maxWidth >= 760 ? 3 : constraints.maxWidth >= 420 ? 2 : 1; final width = (constraints.maxWidth - (columns - 1) * 10) / columns; return Wrap(spacing: 10, runSpacing: 10, children: [ _SummaryCard(label: 'كل المهام', value: '${visibleItems.length}', icon: Icons.checklist), _SummaryCard(label: 'مفتوحة', value: '$open', icon: Icons.pending_actions), _SummaryCard(label: 'متأخرة', value: '$overdue', icon: Icons.warning_amber_rounded), ].map((card) => SizedBox(width: width, child: card)).toList()); }),
                const SizedBox(height: 16),
                if (visibleItems.isEmpty)
                  const Card(child: Padding(
                    padding: EdgeInsets.all(28),
                    child: Column(children: [
                      Icon(Icons.task_alt, size: 44, color: CodexColors.secondary),
                      SizedBox(height: 10),
                      Text('لا توجد مهام معروضة', style: TextStyle(fontWeight: FontWeight.w700)),
                      Text('ستظهر هنا المهام المسندة إليك بعد توزيعها من المدير.', style: TextStyle(color: CodexColors.secondary), textAlign: TextAlign.center),
                    ]),
                  ))
                else
                  ...visibleItems.map((task) => Card(
                    margin: const EdgeInsets.only(bottom: 9),
                    child: ListTile(
                      leading: Checkbox(
                        value: task.status == TaskStatus.done,
                        onChanged: canUpdateTasks ? (checked) async {
                          try {
                            await ref.read(tasksActionsProvider).save(_copyTask(task, status: checked == true ? TaskStatus.done : TaskStatus.todo));
                          } catch (e) {
                            if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر تحديث المهمة: $e')));
                          }
                        } : null,
                      ),
                      title: Text(task.title, style: TextStyle(
                        fontWeight: FontWeight.w700,
                        decoration: task.status == TaskStatus.done ? TextDecoration.lineThrough : null,
                      )),
                      subtitle: Text(
                        '${task.statusLabel} • أولوية ${task.priorityLabel}\n${_date(task.dueAt)}${task.clientName.isEmpty ? '' : ' • ${task.clientName}'}',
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
                                      title: const Text('حذف المهمة؟'),
                                      content: const Text('لن يمكن استعادة المهمة بعد حذفها.'),
                                      actions: [
                                        TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('إلغاء')),
                                        FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('حذف')),
                                      ],
                                    ),
                                  );
                                  if (confirmed == true) { try { await ref.read(tasksActionsProvider).delete(task.id); } catch (e) { if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر حذف المهمة: $e'))); } }
                                } else {
                                  final next = TaskStatus.values[(task.status.index + 1) % TaskStatus.values.length];
                                  try { await ref.read(tasksActionsProvider).save(_copyTask(task, status: next)); } catch (e) { if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر تحديث المهمة: $e'))); }
                                }
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(value: 'status', child: Text('تغيير الحالة')),
                                PopupMenuItem(value: 'delete', child: Text('حذف')),
                              ],
                            )
                          : null,
                    ),
                  )),
              ],
            ));
          },
        ),
      ),
    );
  }
}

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
String _date(DateTime date) => '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';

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
        Text(label, style: const TextStyle(fontSize: 11, color: CodexColors.secondary)),
      ]),
    ),
  );
}
