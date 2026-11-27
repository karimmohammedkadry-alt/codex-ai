import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import '../../../core/theme/codex_theme.dart';
import '../../../core/utils/uuid.dart';
import '../domain/project.dart';
import 'projects_providers.dart';

class ProjectsPage extends ConsumerWidget {
  const ProjectsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final projects = ref.watch(projectsProvider);
    final policy = ref.watch(accessPolicyProvider);
    final canManage = policy.valueOrNull?.allows(CodexPermission.manageProjects) == true;
    return Directionality(
      textDirection: (Localizations.localeOf(context).languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr),
      child: Scaffold(
        appBar: AppBar(title: const Text('إدارة المشاريع')),
        floatingActionButton: canManage
            ? FloatingActionButton.extended(
                onPressed: () => _editProject(context, ref),
                icon: const Icon(Icons.add),
                label: const Text('مشروع جديد'),
              )
            : null,
        body: projects.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Center(child: Text('تعذر تحميل المشاريع: $error')),
          data: (items) => items.isEmpty
              ? const Center(child: Padding(
                  padding: EdgeInsets.all(28),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.work_outline, size: 54, color: CodexColors.secondary),
                    SizedBox(height: 12),
                    Text('لا توجد مشاريع حتى الآن', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
                    SizedBox(height: 6),
                    Text('ستظهر هنا المشاريع التي تملك صلاحية الوصول إليها.'),
                  ]),
                ))
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final project = items[index];
                    return Card(child: ListTile(
                      leading: CircleAvatar(child: Icon(_statusIcon(project.status))),
                      title: Text(project.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text(
                        '${project.status.label} • أولوية ${project.priority.label}\n'
                        '${_date(project.startDate)} ← ${_date(project.dueDate)}'
                        '${project.description == null ? '' : '\n${project.description}'}',
                        maxLines: 3,
                      ),
                      isThreeLine: true,
                      trailing: canManage ? PopupMenuButton<String>(
                        onSelected: (value) async {
                          if (value == 'edit') {
                            await _editProject(context, ref, project);
                          } else if (value == 'delete') {
                            final confirmed = await showDialog<bool>(
                              context: context,
                              builder: (dialogContext) => AlertDialog(
                                title: const Text('حذف المشروع؟'),
                                content: const Text('سيؤدي حذف المشروع إلى حذف ارتباطات أعضائه حسب قيود قاعدة البيانات.'),
                                actions: [
                                  TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('إلغاء')),
                                  FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('حذف')),
                                ],
                              ),
                            );
                            if (confirmed == true && context.mounted) {
                              try {
                                await ref.read(projectsActionsProvider).delete(project.id);
                              } catch (error) {
                                _showError(context, error);
                              }
                            }
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'edit', child: Text('تعديل')),
                          PopupMenuItem(value: 'delete', child: Text('حذف')),
                        ],
                      ) : null,
                    ));
                  },
                ),
        ),
      ),
    );
  }

  static IconData _statusIcon(ProjectStatus status) => switch (status) {
    ProjectStatus.planned => Icons.event_note,
    ProjectStatus.active => Icons.play_circle_outline,
    ProjectStatus.onHold => Icons.pause_circle_outline,
    ProjectStatus.completed => Icons.task_alt,
    ProjectStatus.cancelled => Icons.cancel_outlined,
  };

  static String _date(DateTime? value) => value == null
      ? 'بدون تاريخ'
      : '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year}';

  static void _showError(BuildContext context, Object error) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر تنفيذ العملية: $error')));
  }

  static Future<void> _editProject(BuildContext context, WidgetRef ref, [CodexProject? project]) async {
    final name = TextEditingController(text: project?.name ?? '');
    final description = TextEditingController(text: project?.description ?? '');
    var status = project?.status ?? ProjectStatus.planned;
    var priority = project?.priority ?? ProjectPriority.medium;
    DateTime? start = project?.startDate;
    DateTime? due = project?.dueDate;
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (context, setDialogState) => AlertDialog(
        title: Text(project == null ? 'إضافة مشروع' : 'تعديل المشروع'),
        content: SizedBox(width: 460, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم المشروع *')),
          const SizedBox(height: 10),
          TextField(controller: description, minLines: 2, maxLines: 4, decoration: const InputDecoration(labelText: 'الوصف')),
          const SizedBox(height: 10),
          DropdownButtonFormField<ProjectStatus>(
            value: status,
            decoration: const InputDecoration(labelText: 'الحالة'),
            items: ProjectStatus.values.map((value) => DropdownMenuItem(value: value, child: Text(value.label))).toList(),
            onChanged: (value) { if (value != null) setDialogState(() => status = value); },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<ProjectPriority>(
            value: priority,
            decoration: const InputDecoration(labelText: 'الأولوية'),
            items: ProjectPriority.values.map((value) => DropdownMenuItem(value: value, child: Text(value.label))).toList(),
            onChanged: (value) { if (value != null) setDialogState(() => priority = value); },
          ),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: OutlinedButton.icon(
              onPressed: () async {
                final picked = await showDatePicker(context: context, initialDate: start ?? DateTime.now(), firstDate: DateTime(2020), lastDate: DateTime(2100));
                if (picked != null) setDialogState(() => start = picked);
              },
              icon: const Icon(Icons.calendar_today),
              label: Text(start == null ? 'تاريخ البداية' : _date(start)),
            )),
            const SizedBox(width: 8),
            Expanded(child: OutlinedButton.icon(
              onPressed: () async {
                final picked = await showDatePicker(context: context, initialDate: due ?? start ?? DateTime.now(), firstDate: start ?? DateTime(2020), lastDate: DateTime(2100));
                if (picked != null) setDialogState(() => due = picked);
              },
              icon: const Icon(Icons.event),
              label: Text(due == null ? 'موعد التسليم' : _date(due)),
            )),
          ]),
          if (start != null && due != null && due!.isBefore(start!))
            const Padding(padding: EdgeInsets.only(top: 8), child: Text('تاريخ التسليم يجب ألا يسبق تاريخ البداية.', style: TextStyle(color: Colors.red))),
        ]))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('إلغاء')),
          FilledButton(
            onPressed: name.text.trim().isEmpty || (start != null && due != null && due!.isBefore(start!))
                ? null
                : () => Navigator.pop(dialogContext, true),
            child: const Text('حفظ'),
          ),
        ],
      )),
    );
    if (result == true && name.text.trim().isNotEmpty) {
      try {
        await ref.read(projectsActionsProvider).save(CodexProject(
          id: project?.id ?? generateUuidV4(),
          name: name.text.trim(),
          description: description.text.trim().isEmpty ? null : description.text.trim(),
          status: status,
          priority: priority,
          startDate: start,
          dueDate: due,
          ownerUid: project?.ownerUid,
          createdByUid: project?.createdByUid,
        ));
      } catch (error) {
        if (context.mounted) _showError(context, error);
      }
    }
    name.dispose();
    description.dispose();
  }
}
