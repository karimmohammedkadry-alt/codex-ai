import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import '../../../core/utils/uuid.dart';
import '../domain/project.dart';
import 'projects_providers.dart';

class ProjectsPage extends ConsumerWidget {
  const ProjectsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final projects = ref.watch(projectsProvider);
    final policy = ref.watch(accessPolicyProvider);
    final canManage = policy.valueOrNull?.allows(CodexPermission.manageProjects) == true;
    return Directionality(
      textDirection: (Localizations.localeOf(context).languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr),
      child: Scaffold(
        appBar: AppBar(title: Text(isArabic ? 'إدارة المشاريع' : 'Projects')),
        floatingActionButton: canManage
            ? FloatingActionButton.extended(
                onPressed: () => _editProject(context, ref),
                icon: const Icon(Icons.add),
                label: Text(isArabic ? 'مشروع جديد' : 'New project'),
              )
            : null,
        body: projects.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Center(child: Text(isArabic ? 'تعذر تحميل المشاريع: $error' : 'Could not load projects: $error')),
          data: (items) => items.isEmpty
              ? Center(child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.work_outline, size: 54, color: Theme.of(context).colorScheme.onSurfaceVariant),
                    const SizedBox(height: 12),
                    Text(isArabic ? 'لا توجد مشاريع حتى الآن' : 'No projects yet', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
                    const SizedBox(height: 6),
                    Text(isArabic ? 'ستظهر هنا المشاريع التي تملك صلاحية الوصول إليها.' : 'Projects you have access to will appear here.'),
                  ]),
                ))
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 96),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final project = items[index];
                    return Card(clipBehavior: Clip.antiAlias, child: ListTile(
                      contentPadding: const EdgeInsetsDirectional.fromSTEB(12, 8, 4, 8),
                      leading: CircleAvatar(child: Icon(_statusIcon(project.status))),
                      title: Text(project.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text(
                        '${_projectStatusLabel(project.status, isArabic)} • ${isArabic ? 'أولوية' : 'Priority'} ${_projectPriorityLabel(project.priority, isArabic)}\n'
                        '${_date(project.startDate, isArabic)} ← ${_date(project.dueDate, isArabic)}'
                        '${project.description == null ? '' : '\n${project.description}'}',
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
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
                                title: Text(isArabic ? 'حذف المشروع؟' : 'Delete project?'),
                                content: Text(isArabic ? 'سيؤدي حذف المشروع إلى حذف ارتباطات أعضائه حسب قيود قاعدة البيانات.' : 'Deleting this project will also remove its member associations according to database constraints.'),
                                actions: [
                                  TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(isArabic ? 'إلغاء' : 'Cancel')),
                                  FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(isArabic ? 'حذف' : 'Delete')),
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
                        itemBuilder: (_) => [
                          PopupMenuItem(value: 'edit', child: Text(isArabic ? 'تعديل' : 'Edit')),
                          PopupMenuItem(value: 'delete', child: Text(isArabic ? 'حذف' : 'Delete')),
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

  static String _date(DateTime? value, bool isArabic) => value == null
      ? (isArabic ? 'بدون تاريخ' : 'No date')
      : '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year}';

  static void _showError(BuildContext context, Object error) {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(isArabic ? 'تعذر تنفيذ العملية: $error' : 'Could not complete the operation: $error')));
  }

  static Future<void> _editProject(BuildContext context, WidgetRef ref, [CodexProject? project]) async {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final name = TextEditingController(text: project?.name ?? '');
    final description = TextEditingController(text: project?.description ?? '');
    var status = project?.status ?? ProjectStatus.planned;
    var priority = project?.priority ?? ProjectPriority.medium;
    DateTime? start = project?.startDate;
    DateTime? due = project?.dueDate;
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (context, setDialogState) => AlertDialog(
        title: Text(project == null ? (isArabic ? 'إضافة مشروع' : 'Add project') : (isArabic ? 'تعديل المشروع' : 'Edit project')),
        content: SizedBox(width: 460, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, decoration: InputDecoration(labelText: isArabic ? 'اسم المشروع *' : 'Project name *')),
          const SizedBox(height: 10),
          TextField(controller: description, minLines: 2, maxLines: 4, decoration: InputDecoration(labelText: isArabic ? 'الوصف' : 'Description')),
          const SizedBox(height: 10),
          DropdownButtonFormField<ProjectStatus>(
            value: status,
            decoration: InputDecoration(labelText: isArabic ? 'الحالة' : 'Status'),
            items: ProjectStatus.values.map((value) => DropdownMenuItem(value: value, child: Text(_projectStatusLabel(value, isArabic)))).toList(),
            onChanged: (value) { if (value != null) setDialogState(() => status = value); },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<ProjectPriority>(
            value: priority,
            decoration: InputDecoration(labelText: isArabic ? 'الأولوية' : 'Priority'),
            items: ProjectPriority.values.map((value) => DropdownMenuItem(value: value, child: Text(_projectPriorityLabel(value, isArabic)))).toList(),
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
              label: Text(start == null ? (isArabic ? 'تاريخ البداية' : 'Start date') : _date(start, isArabic)),
            )),
            const SizedBox(width: 8),
            Expanded(child: OutlinedButton.icon(
              onPressed: () async {
                final picked = await showDatePicker(context: context, initialDate: due ?? start ?? DateTime.now(), firstDate: start ?? DateTime(2020), lastDate: DateTime(2100));
                if (picked != null) setDialogState(() => due = picked);
              },
              icon: const Icon(Icons.event),
              label: Text(due == null ? (isArabic ? 'موعد التسليم' : 'Due date') : _date(due, isArabic)),
            )),
          ]),
          if (start != null && due != null && due!.isBefore(start!))
            Padding(padding: const EdgeInsets.only(top: 8), child: Text(isArabic ? 'تاريخ التسليم يجب ألا يسبق تاريخ البداية.' : 'Due date cannot be earlier than the start date.', style: TextStyle(color: Theme.of(context).colorScheme.error))),
        ]))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(isArabic ? 'إلغاء' : 'Cancel')),
          FilledButton(
            onPressed: name.text.trim().isEmpty || (start != null && due != null && due!.isBefore(start!))
                ? null
                : () => Navigator.pop(dialogContext, true),
            child: Text(isArabic ? 'حفظ' : 'Save'),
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

String _projectStatusLabel(ProjectStatus status, bool isArabic) => switch (status) {
  ProjectStatus.planned => isArabic ? 'مخطط' : 'Planned',
  ProjectStatus.active => isArabic ? 'نشط' : 'Active',
  ProjectStatus.onHold => isArabic ? 'متوقف مؤقتًا' : 'On hold',
  ProjectStatus.completed => isArabic ? 'مكتمل' : 'Completed',
  ProjectStatus.cancelled => isArabic ? 'ملغي' : 'Cancelled',
};

String _projectPriorityLabel(ProjectPriority priority, bool isArabic) => switch (priority) {
  ProjectPriority.low => isArabic ? 'منخفضة' : 'Low',
  ProjectPriority.medium => isArabic ? 'متوسطة' : 'Medium',
  ProjectPriority.high => isArabic ? 'عالية' : 'High',
  ProjectPriority.urgent => isArabic ? 'عاجلة' : 'Urgent',
};
