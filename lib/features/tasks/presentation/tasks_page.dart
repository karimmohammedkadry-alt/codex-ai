import '../../../core/localization/codex_localization.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/codex_loading_skeleton.dart';
import 'package:file_picker/file_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:storage_client/storage_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import '../../../core/theme/codex_theme.dart';
import '../../../core/utils/uuid.dart';
import '../../clients/domain/client.dart';
import '../../clients/presentation/clients_providers.dart';
import '../domain/task_item.dart';
import 'tasks_providers.dart';

class _TasksHero extends StatelessWidget {
  const _TasksHero({required this.total, required this.open, required this.overdue});
  final int total, open, overdue;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: scheme.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: scheme.outlineVariant.withOpacity(.72)), boxShadow: [BoxShadow(color: scheme.shadow.withOpacity(.035), blurRadius: 18, offset: const Offset(0, 7))]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 46, height: 46, decoration: BoxDecoration(color: scheme.primary.withOpacity(.11), borderRadius: BorderRadius.circular(14), border: Border.all(color: scheme.primary.withOpacity(.12))), child: Icon(Icons.task_alt_rounded, color: scheme.primary)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(codexText(context, 'مركز العمليات / المهام'), style: theme.textTheme.labelSmall?.copyWith(color: scheme.primary, fontWeight: FontWeight.w900, letterSpacing: .5)),
            const SizedBox(height: 4),
            Text(codexText(context, 'لوحة تنفيذ المهام'), style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
          ])),
        ]),
        const SizedBox(height: 8),
        Text(codexText(context, 'رتّب الأولويات، راقب مواعيد التسليم، واعرف مسؤول كل مهمة وما يحتاج تدخل منك.'), style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant, height: 1.5)),
        const SizedBox(height: 14),
        LayoutBuilder(builder: (context, constraints) {
          final columns = constraints.maxWidth < 420 ? 2 : 3;
          const gap = 8.0;
          final itemWidth = (constraints.maxWidth - gap * (columns - 1)) / columns;
          final metrics = <Widget>[
            _SummaryCard(label: codexText(context, 'كل المهام'), value: '$total', icon: Icons.checklist_rounded),
            _SummaryCard(label: codexText(context, 'مفتوحة'), value: '$open', icon: Icons.pending_actions_rounded),
            _SummaryCard(label: codexText(context, 'متأخرة'), value: '$overdue', icon: Icons.warning_amber_rounded, danger: overdue > 0),
          ];
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [for (final metric in metrics) SizedBox(width: itemWidth, child: metric)],
          );
        }),
      ]),
    );
  }
}
String _offlineTaskStatusLabel(BuildContext context, String status) =>
    switch (status) {
      'todo' => codexText(context, 'جديدة'),
      'in_progress' => codexText(context, 'جارية'),
      'blocked' => codexText(context, 'متوقفة'),
      'done' => codexText(context, 'مكتملة'),
      'cancelled' => codexText(context, 'ملغاة'),
      _ => codexText(context, 'غير معروفة'),
    };

class TasksPage extends ConsumerWidget {
  const TasksPage({super.key, this.initialTaskId});
  final String? initialTaskId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(offlineTaskStatusAutoSyncProvider);
    final tasks = ref.watch(tasksProvider);
    final policy = ref.watch(accessPolicyProvider);
    final currentUid = ref.watch(supabaseClientProvider)?.auth.currentUser?.id;
    final offlineSnapshotUid = ref.watch(offlineTaskSnapshotUidProvider);
    final offlineSnapshot = currentUid != null && offlineSnapshotUid == currentUid;
    final offlineQueue = ref.watch(offlineTaskStatusQueueProvider);
    final canManageTasks = policy.valueOrNull?.allows(CodexPermission.manageTasks) == true;
    final canManageTeamTasks = policy.valueOrNull?.allows(CodexPermission.manageTeamTasks) == true;
    return Directionality(
      textDirection: Directionality.of(context),
      child: Scaffold(
        appBar: AppBar(title: Text(codexText(context, 'المهام والأنشطة'))),
        floatingActionButton: canManageTasks && !offlineSnapshot
            ? FloatingActionButton.extended(
                onPressed: () => _createTask(context, ref),
                icon: const Icon(Icons.add_task),
                label: Text(codexText(context, 'مهمة جديدة')),
              )
            : null,
        body: tasks.when(
          loading: () => const CodexLoadingSkeleton(),
          error: (error, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(codexText(context, 'تعذر تحميل المهام. تحقق من اتصالك وصلاحياتك ثم حاول مرة أخرى.'), textAlign: TextAlign.center),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () => ref.invalidate(tasksProvider),
                  icon: const Icon(Icons.refresh),
                  label: Text(codexText(context, 'إعادة المحاولة')),
                ),
              ]),
            ),
          ),
          data: (items) {
            final open = items.where((t) => _isOpen(t)).length;
            final overdue = items.where((t) => _isOpen(t) && t.dueAt != null && t.dueAt!.isBefore(DateTime.now())).length;
            var searchQuery = '';
            var filter = 'all';
            var assignmentFilter = 'all';
            var priorityFilter = 'all';
            var projectFilter = 'all';
            var clientFilter = 'all';
            var visibleCount = 50;
            final projectOptions = <String, String>{
              for (final task in items)
                if (task.projectId?.isNotEmpty == true)
                  task.projectId!: task.projectName.isNotEmpty
                      ? task.projectName
                      : 'مشروع ${task.projectId!.substring(0, task.projectId!.length > 6 ? 6 : task.projectId!.length)}',
            };
            final clientOptions = <String, String>{
              for (final task in items)
                if (task.clientId.isNotEmpty)
                  task.clientId: task.clientName.isNotEmpty ? task.clientName : 'عميل',
            };
            return StatefulBuilder(builder: (context, setLocalState) {
              final normalized = searchQuery.trim().toLowerCase();
              final visibleItems = items.where((task) {
                final matchesSearch = initialTaskId != null
                    ? task.id == initialTaskId
                    : normalized.isEmpty ||
                        task.title.toLowerCase().contains(normalized) ||
                        task.description.toLowerCase().contains(normalized) ||
                        task.clientName.toLowerCase().contains(normalized);
                final matchesFilter = switch (filter) {
                  'open' => _isOpen(task),
                  'overdue' => _isOpen(task) && task.dueAt != null && task.dueAt!.isBefore(DateTime.now()),
                  'done' => task.status == TaskStatus.done,
                  _ => true,
                };
                final matchesAssignment = switch (assignmentFilter) {
                  'mine' => currentUid != null && task.assignedToUid == currentUid,
                  'unassigned' => task.assignedToUid == null,
                  'others' => currentUid != null && task.assignedToUid != null && task.assignedToUid != currentUid,
                  _ => true,
                };
                final matchesPriority = priorityFilter == 'all' || task.priority.databaseValue == priorityFilter;
                final matchesProject = projectFilter == 'all' || task.projectId == projectFilter;
                final matchesClient = clientFilter == 'all' || task.clientId == clientFilter;
                return matchesSearch && matchesFilter && matchesAssignment &&
                    matchesPriority && matchesProject && matchesClient;
              }).toList();
              return ListView(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 100),
              children: [
                _TasksHero(total: items.length, open: open, overdue: overdue),
                if (initialTaskId != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primaryContainer.withOpacity(.45),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(children: [
                      const Icon(Icons.event_available_rounded),
                      SizedBox(width: 9),
                      Expanded(child: Text(codexText(context, 'تم فتح المهمة المحددة من التقويم.'), style: TextStyle(fontWeight: FontWeight.w700))),
                    ]),
                  ),
                ],
                if (offlineSnapshot)
                  Card(
                    color: Theme.of(context).colorScheme.tertiaryContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          const Icon(Icons.offline_pin_rounded),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              codexText(context, 'أنت بتعرض نسخة مشفّرة محفوظة من آخر اتصال. التعديل والتفاصيل والمرفقات متوقفة مؤقتًا؛ تقدر تغيّر حالة المهمة فقط وسيتم حفظها للمزامنة.'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (offlineQueue.hasError)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          const Icon(Icons.lock_outline_rounded),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(codexText(context, 'تعذر قراءة قائمة المزامنة المشفّرة. بياناتها لم تتحول إلى نص عادي ولم يتم حذفها.')),
                          ),
                          IconButton(
                            tooltip: codexText(context, 'إعادة المحاولة'),
                            onPressed: () => ref.invalidate(offlineTaskStatusQueueProvider),
                            icon: const Icon(Icons.refresh_rounded),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (offlineQueue.valueOrNull?.isNotEmpty == true)
                  Card(
                    color: Theme.of(context).colorScheme.surfaceContainerHighest,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            codexText(context, 'مزامنة تغييرات المهام'),
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            '${codexText(context, 'التغييرات المنتظرة')}: ${offlineQueue.valueOrNull!.where((item) => item.state == 'pending').length} • ${codexText(context, 'التعارضات')}: ${offlineQueue.valueOrNull!.where((item) => item.state == 'conflict').length}',
                          ),
                          for (final operation in offlineQueue.valueOrNull!.where((item) => item.state == 'conflict'))
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(Icons.sync_problem_rounded),
                              title: Text(codexText(context, 'تعارض في مهمة')),
                              subtitle: Text('${codexText(context, 'الحالة المطلوبة')}: ${_offlineTaskStatusLabel(context, operation.newStatus)}'),
                              trailing: TextButton(
                                onPressed: () async {
                                  final confirmed = await showDialog<bool>(
                                    context: context,
                                    builder: (dialogContext) => AlertDialog(
                                      title: Text(codexText(context, 'إعادة تطبيق الحالة؟')),
                                      content: Text(codexText(context, 'سيتم تطبيق الحالة المطلوبة على أحدث إصدار محفوظ للمهمة. لو فيه تعديل أحدث من موظف آخر، التغيير ده هيكون هو المعتمد.')),
                                      actions: [
                                        TextButton(
                                          onPressed: () => Navigator.pop(dialogContext, false),
                                          child: Text(codexText(context, 'إلغاء')),
                                        ),
                                        FilledButton(
                                          onPressed: () => Navigator.pop(dialogContext, true),
                                          child: Text(codexText(context, 'إعادة التطبيق')),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (confirmed == true && context.mounted) {
                                    try {
                                      await ref.read(tasksActionsProvider).reapplyConflict(operation.operationId);
                                    } catch (error) {
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(content: Text(codexText(context, _safeTaskError(error, 'تعذر إعادة تطبيق الحالة.')))),
                                        );
                                      }
                                    }
                                  }
                                },
                                child: Text(codexText(context, 'مراجعة وإعادة التطبيق')),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                TextField(
                  onChanged: (value) => setLocalState(() { searchQuery = value; visibleCount = 50; }),
                  textDirection: Directionality.of(context),
                  decoration: InputDecoration(
                    prefixIcon: Icon(Icons.search_rounded),
                    hintText: codexText(context, 'ابحث عن مهمة أو عميل أو وصف...'),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final option in const [
                      ('all', 'كل المهام'),
                      ('open', 'مفتوحة'),
                      ('overdue', 'متأخرة'),
                      ('done', 'مكتملة'),
                    ])
                      ChoiceChip(
                        label: Text(option.$2),
                        selected: filter == option.$1,
                        onSelected: (_) => setLocalState(() { filter = option.$1; visibleCount = 50; }),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final option in const [
                      ('all', 'كل المسؤوليات'),
                      ('mine', 'مهامي'),
                      ('unassigned', 'غير مسندة'),
                      ('others', 'مهام الفريق'),
                    ])
                      if (option.$1 != 'others' || canManageTeamTasks)
                        FilterChip(
                          label: Text(option.$2),
                          selected: assignmentFilter == option.$1,
                          onSelected: (_) => setLocalState(() {
                            assignmentFilter = option.$1;
                            visibleCount = 50;
                          }),
                        ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final option in const [
                      ('all', 'كل الأولويات'),
                      ('low', 'منخفضة'),
                      ('medium', 'متوسطة'),
                      ('high', 'عالية'),
                      ('urgent', 'عاجلة'),
                    ])
                      ChoiceChip(
                        label: Text(option.$2),
                        selected: priorityFilter == option.$1,
                        onSelected: (_) => setLocalState(() {
                          priorityFilter = option.$1;
                          visibleCount = 50;
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    DropdownButton<String>(
                      value: projectFilter,
                      hint: Text(codexText(context, 'المشروع')),
                      items: [
                        DropdownMenuItem(value: 'all', child: Text(codexText(context, 'كل المشروعات'))),
                        ...projectOptions.entries.map((entry) => DropdownMenuItem(
                          value: entry.key,
                          child: Text(entry.value, overflow: TextOverflow.ellipsis),
                        )),
                      ],
                      onChanged: (value) => setLocalState(() {
                        projectFilter = value ?? 'all';
                        visibleCount = 50;
                      }),
                    ),
                    DropdownButton<String>(
                      value: clientFilter,
                      hint: Text(codexText(context, 'العميل')),
                      items: [
                        DropdownMenuItem(value: 'all', child: Text(codexText(context, 'كل العملاء'))),
                        ...clientOptions.entries.map((entry) => DropdownMenuItem(
                          value: entry.key,
                          child: Text(entry.value, overflow: TextOverflow.ellipsis),
                        )),
                      ],
                      onChanged: (value) => setLocalState(() {
                        clientFilter = value ?? 'all';
                        visibleCount = 50;
                      }),
                    ),
                    if (projectFilter != 'all' || clientFilter != 'all')
                      TextButton.icon(
                        onPressed: () => setLocalState(() {
                          projectFilter = 'all';
                          clientFilter = 'all';
                          visibleCount = 50;
                        }),
                        icon: const Icon(Icons.filter_alt_off_outlined),
                        label: Text(codexText(context, 'مسح ربط المشروع والعميل')),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                if (items.isEmpty)
                  Card(child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(children: [
                      Icon(Icons.task_alt, size: 44, color: CodexColors.secondary),
                      SizedBox(height: 10),
                      Text(codexText(context, 'لا توجد مهام حتى الآن'), style: TextStyle(fontWeight: FontWeight.w700)),
                      Text(codexText(context, 'أنشئ أول مهمة لتنظيم يومك'), style: TextStyle(color: CodexColors.secondary)),
                    ]),
                  ))
                else if (visibleItems.isEmpty)
                  Card(child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: Text(codexText(context, 'لا توجد مهام تطابق البحث أو التصفية.'))),
                  ))
                else
                  ...visibleItems.take(visibleCount).map((task) => Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    clipBehavior: Clip.antiAlias,
                    surfaceTintColor: Colors.transparent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(17),
                      side: BorderSide(
                        color: task.status == TaskStatus.done
                            ? Theme.of(context).colorScheme.primary.withOpacity(.28)
                            : task.dueAt != null &&
                                    task.dueAt!.isBefore(DateTime.now()) &&
                                    _isOpen(task)
                                ? Theme.of(context).colorScheme.error.withOpacity(.42)
                                : Theme.of(context).colorScheme.outlineVariant.withOpacity(.72),
                      ),
                    ),
                    child: ListTile(
                      contentPadding: const EdgeInsetsDirectional.fromSTEB(10, 5, 12, 5),
                      minVerticalPadding: 9,
                      leading: Checkbox(
                        value: task.status == TaskStatus.done,
                        onChanged: canManageTasks &&
                                (canManageTeamTasks || task.assignedToUid == currentUid)
                            ? (checked) async {
                                try {
                                  final summary = await ref.read(tasksActionsProvider).changeStatus(task, checked == true ? TaskStatus.done : TaskStatus.todo);
                                  if (context.mounted && (summary.pending > 0 || summary.conflicts > 0)) {
                                    final message = summary.conflicts > 0
                                        ? 'فيه تعارض في حالة مهمة؛ محتاج مراجعة قبل إعادة المحاولة.'
                                        : 'التغيير محفوظ مشفّرًا، ولسه ما اتأكدش وصوله للخادم. هنجرب تاني عند فتح المهام.';
                                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, message))));
                                  }
                                } catch (error) {
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, _safeTaskError(error, 'تعذر تحديث المهمة. تحقق من المتطلبات والصلاحيات وحاول مرة أخرى.')))));
                                  }
                                }
                              }
                            : null,
                      ),
                      onTap: offlineSnapshot ? null : () => _manageAttachments(context, ref, task),
                      title: Text(
                        task.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: task.status == TaskStatus.done
                              ? Theme.of(context).colorScheme.onSurfaceVariant
                              : Theme.of(context).colorScheme.onSurface,
                          decoration: task.status == TaskStatus.done ? TextDecoration.lineThrough : null,
                        ),
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          '${task.statusLabel} • ${codexText(context, 'أولوية')} ${task.priorityLabel}\n${task.dueAt == null ? codexText(context, 'بدون موعد تسليم') : _date(task.dueAt!)}${task.clientName.isEmpty ? '' : ' • ${task.clientName}'}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            height: 1.45,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      isThreeLine: true,
                      trailing: (canManageTasks &&
                              (canManageTeamTasks || task.assignedToUid == currentUid))
                          ? PopupMenuButton<String>(
                              onSelected: (value) async {
                                if (value == 'edit') {
                                  await _editTask(context, ref, task);
                                } else if (value == 'delete') {
                                  if (!canManageTeamTasks) return;
                                  final confirmed = await showDialog<bool>(
                                    context: context,
                                    builder: (dialogContext) => AlertDialog(
                                      title: Text(codexText(context, 'حذف المهمة؟')),
                                      content: Text(codexText(context, 'لن يمكن استعادة المهمة بعد حذفها.')),
                                      actions: [
                                        TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(codexText(context, 'إلغاء')),
                                        ),
                                        FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(codexText(context, 'حذف'))),
                                      ],
                                    ),
                                  );
                                  if (confirmed == true && context.mounted) {
                                    try {
                                      await ref.read(tasksActionsProvider).delete(task.id);
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(content: Text(codexText(context, 'تم حذف المهمة.'))),
                                        );
                                      }
                                    } catch (error) {
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(content: Text(codexText(context, 'تعذر حذف المهمة. تحقق من الصلاحيات وحاول مرة أخرى.'))),
                                        );
                                      }
                                    }
                                  }
                                } else {
                                  final next = TaskStatus.values[(task.status.index + 1) % TaskStatus.values.length];
                                  try {
                                    final summary = await ref.read(tasksActionsProvider).changeStatus(task, next);
                                    if (context.mounted && (summary.pending > 0 || summary.conflicts > 0)) {
                                      final message = summary.conflicts > 0
                                          ? 'فيه تعارض في حالة مهمة؛ محتاج مراجعة قبل إعادة المحاولة.'
                                          : 'التغيير محفوظ مشفّرًا، ولسه ما اتأكدش وصوله للخادم. هنجرب تاني عند فتح المهام.';
                                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, message))));
                                    }
                                  } catch (error) {
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, _safeTaskError(error, 'تعذر تحديث المهمة. تحقق من المتطلبات والصلاحيات وحاول مرة أخرى.')))));
                                    }
                                  }
                                }
                              },
                              itemBuilder: (_) => [
                                if (!offlineSnapshot)
                                  PopupMenuItem(value: 'edit', child: Text(codexText(context, 'تعديل التفاصيل'))),
                                PopupMenuItem(value: 'status', child: Text(codexText(context, 'تغيير الحالة'))),
                                if (!offlineSnapshot && canManageTeamTasks)
                                  PopupMenuItem(value: 'delete', child: Text(codexText(context, 'حذف'))),
                              ],
                            )
                          : null,
                    ),
                  )),
                if (visibleItems.length > visibleCount)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Center(
                      child: OutlinedButton.icon(
                        onPressed: () => setLocalState(() => visibleCount += 50),
                        icon: const Icon(Icons.expand_more_rounded),
                        label: Text('${codexText(context, 'عرض 50 مهمة إضافية')} (${visibleItems.length - visibleCount} ${codexText(context, 'متبقية')})'),
                      ),
                    ),
                  ),
              ],
            );
            });
          },
        ),
      ),
    );
  }


  Future<void> _manageAttachments(BuildContext context, WidgetRef ref, TaskItem task) async {
    final policy = ref.read(accessPolicyProvider).valueOrNull;
    final currentUid = ref.read(supabaseClientProvider)?.auth.currentUser?.id;
    final canUpload = policy?.allows(CodexPermission.manageTasks) == true &&
        (policy?.allows(CodexPermission.manageTeamTasks) == true ||
            task.assignedToUid == currentUid);
    final canDeleteAttachments =
        policy?.allows(CodexPermission.manageTasks) == true &&
        policy?.allows(CodexPermission.manageTeamTasks) == true;
    final client = ref.read(supabaseClientProvider);
    if (client == null) return;
    Future<List<Map<String, dynamic>>> loadFiles() async {
      final rows = await client.from('task_attachments').select('id,file_name,storage_path,mime_type,file_size_bytes,created_at').eq('task_id', task.id).order('created_at');
      return rows.map((row) => Map<String, dynamic>.from(row)).toList();
    }
    Future<List<Map<String, dynamic>>> loadDependencies() async {
      final rows = await client.from('task_dependencies')
          .select('depends_on_task_id,dependency_type,lag_minutes')
          .eq('task_id', task.id);
      if (rows.isEmpty) return [];
      final ids = rows.map((row) => row['depends_on_task_id'] as String).toSet().toList();
      final predecessors = await client.from('tasks')
          .select('id,title,status')
          .inFilter('id', ids);
      final byId = <String, Map<String, dynamic>>{
        for (final row in predecessors) row['id'] as String: Map<String, dynamic>.from(row),
      };
      return rows.map((row) {
        final predecessor = byId[row['depends_on_task_id']];
        final type = row['dependency_type'] as String? ?? 'finish_to_start';
        return <String, dynamic>{
          'title': predecessor?['title'] as String? ?? 'مهمة غير متاحة',
          'status': predecessor?['status'] as String? ?? 'unknown',
          'type': switch (type) {
            'start_to_start' => 'بداية إلى بداية',
            'finish_to_finish' => 'نهاية إلى نهاية',
            'start_to_finish' => 'بداية إلى نهاية',
            _ => 'نهاية إلى بداية',
          },
          'lag': row['lag_minutes'] as int? ?? 0,
        };
      }).toList();
    }
    var filesFuture = loadFiles();
    var dependenciesFuture = loadDependencies();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(builder: (context, setSheetState) => Directionality(
        textDirection: Directionality.of(context),
        child: SafeArea(child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 22),
          child: SizedBox(
            height: MediaQuery.sizeOf(context).height * .58,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('${codexText(context, 'تفاصيل المهمة')}: ${task.title}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900), maxLines: 2, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 8),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(task.description.trim().isEmpty ? codexText(context, 'لا يوجد وصف مضاف للمهمة.') : task.description),
                    const SizedBox(height: 8),
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      Chip(label: Text(task.statusLabel)),
                      Chip(label: Text('${codexText(context, 'الأولوية')}: ${codexText(context, task.priorityLabel)}')),
                      if (task.startAt != null) Chip(label: Text('${codexText(context, 'البداية')}: ${_date(task.startAt!)}')),
                      Chip(label: Text(task.dueAt == null ? codexText(context, 'بدون موعد تسليم') : '${codexText(context, 'التسليم')}: ${_date(task.dueAt!)}')), 
                      if (task.clientName.isNotEmpty) Chip(label: Text('${codexText(context, 'العميل')}: ${task.clientName}')),
                      if (task.projectName.isNotEmpty) Chip(label: Text('${codexText(context, 'المشروع')}: ${task.projectName}')),
                      if (task.estimatedMinutes != null) Chip(label: Text('${codexText(context, 'تقديري')}: ${task.estimatedMinutes} ${codexText(context, 'دقيقة')}')),
                      if (task.actualMinutes != null) Chip(label: Text('${codexText(context, 'فعلي')}: ${task.actualMinutes} ${codexText(context, 'دقيقة')}')),
                    ]),
                  ]),
                ),
              ),
              FutureBuilder<List<Map<String, dynamic>>>(
                future: dependenciesFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: LinearProgressIndicator(),
                    );
                  }
                  if (snapshot.hasError) {
                    return Text(codexText(context, 'تعذر تحميل روابط الاعتماد لهذه المهمة.'));
                  }
                  final dependencies = snapshot.data ?? const <Map<String, dynamic>>[];
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(codexText(context, 'المهام السابقة المرتبطة'), style: TextStyle(fontWeight: FontWeight.w800)),
                          const SizedBox(height: 6),
                          if (dependencies.isEmpty)
                            Text(codexText(context, 'لا توجد مهام سابقة مرتبطة بهذه المهمة.'))
                          else
                            for (final dependency in dependencies)
                              ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                leading: const Icon(Icons.account_tree_outlined),
                                title: Text(dependency['title'] as String),
                                subtitle: Text('${codexText(context, dependency['type'].toString())} • ${codexText(context, 'فاصل')} ${dependency['lag']} ${codexText(context, 'دقيقة')}'),
                                trailing: Text(
                                  dependency['status'] == 'done' ? 'مكتملة' :
                                  dependency['status'] == 'unknown' ? 'غير متاحة' : 'غير مكتملة',
                                  style: const TextStyle(fontSize: 11),
                                ),
                              ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              if (task.projectId != null && policy?.allows(CodexPermission.manageTasks) == true)
                OutlinedButton.icon(
                  onPressed: () async {
                    await _manageDependencies(context, ref, task);
                    if (context.mounted) setSheetState(() => dependenciesFuture = loadDependencies());
                  },
                  icon: const Icon(Icons.account_tree_outlined),
                  label: Text(codexText(context, 'إدارة المهام السابقة والاعتماد')),
                ),
              const SizedBox(height: 10),
              Text(codexText(context, 'المرفقات'), style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              FilledButton.icon(
                onPressed: canUpload ? () async {
                  try {
                    final file = await FilePicker.pickFile(
                      type: FileType.custom,
                      allowedExtensions: ['pdf', 'doc', 'docx'],
                    );
                    if (file == null || !context.mounted) return;
                    final bytes = await file.readAsBytes();
                    if (!context.mounted) return;
                    if (bytes.length > 25 * 1024 * 1024) {
                      throw Exception('الحد الأقصى لحجم الملف 25 ميجابايت.');
                    }
                    final ext = (file.extension ?? '').toLowerCase();
                    final mime = ext == 'pdf' ? 'application/pdf' : ext == 'doc' ? 'application/msword' : 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
                    final safeName = file.name.split('/').last.split(String.fromCharCode(92)).last.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
                    final path = '${task.id}/${generateUuidV4()}_$safeName';
                    await client.storage.from('codex-task-files').uploadBinary(
                      path,
                      bytes,
                      fileOptions: FileOptions(contentType: mime, upsert: false),
                    );
                    try {
                      await client.from('task_attachments').insert({
                        'task_id': task.id, 'uploaded_by_uid': client.auth.currentUser!.id,
                        'file_name': file.name, 'storage_path': path, 'mime_type': mime,
                        'file_size_bytes': bytes.length,
                      });
                    } catch (_) {
                      await client.storage.from('codex-task-files').remove([path]);
                      rethrow;
                    }
                    if (!context.mounted) return;
                    setSheetState(() => filesFuture = loadFiles());
                  } catch (error) {
                    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر رفع الملف. تحقق من نوعه وحجمه والاتصال ثم حاول مرة أخرى.'))));
                  }
                } : null,
                icon: const Icon(Icons.upload_file_rounded),
                label: Text(codexText(context, 'رفع ملف Word أو PDF')),
              ),
              const SizedBox(height: 12),
              Expanded(child: FutureBuilder<List<Map<String, dynamic>>>(
                future: filesFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) return Center(child: CircularProgressIndicator());
                  if (snapshot.hasError) return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.cloud_off_outlined,
                            color: Theme.of(context).colorScheme.error),
                        const SizedBox(height: 8),
                        Text(
                          codexText(context, 'تعذر تحميل المرفقات. تحقق من الاتصال والصلاحيات ثم حاول مرة أخرى.'),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        TextButton.icon(
                          onPressed: () => setSheetState(() => filesFuture = loadFiles()),
                          icon: const Icon(Icons.refresh_rounded),
                          label: Text(codexText(context, 'إعادة المحاولة')),
                        ),
                      ]),
                    ),
                  );
                  final files = snapshot.data ?? [];
                  if (files.isEmpty) return Center(child: Text(codexText(context, 'لا توجد ملفات مرفقة بهذه المهمة.')));
                  return ListView(children: files.map((file) => ListTile(
                    leading: const Icon(Icons.description_outlined),
                    title: Text(file['file_name'] as String? ?? codexText(context, 'ملف')),
                    subtitle: Text('${((file['file_size_bytes'] as num?) ?? 0) ~/ 1024} KB'),
                    trailing: Wrap(
                      spacing: 2,
                      children: [
                        IconButton(
                          tooltip: codexText(context, 'فتح الملف'),
                          icon: const Icon(Icons.open_in_new_rounded),
                          onPressed: () async {
                            try {
                              final url = await client.storage.from('codex-task-files').createSignedUrl(file['storage_path'] as String, 300);
                              if (!context.mounted) return;
                              final opened = await launchUrl(
                                Uri.parse(url),
                                mode: LaunchMode.externalApplication,
                              );
                              if (!opened && context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text(codexText(context, 'تعذر فتح الملف. حاول مرة أخرى أو تحقق من التطبيق الافتراضي.'))),
                                );
                              }
                            } catch (error) {
                              if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر فتح الملف. تحقق من صلاحية الوصول وحاول مرة أخرى.'))));
                            }
                          },
                        ),
                        if (canDeleteAttachments)
                          IconButton(
                            tooltip: codexText(context, 'حذف المرفق'),
                            icon: const Icon(Icons.delete_outline_rounded),
                            onPressed: () async {
                              final confirmed = await showDialog<bool>(
                                context: context,
                                builder: (dialogContext) => AlertDialog(
                                  title: Text(codexText(context, 'حذف المرفق؟')),
                                  content: Text(codexText(context, 'سيتم حذف الملف نهائيًا من مساحة التخزين.')),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(dialogContext, false),
                                      child: Text(codexText(context, 'إلغاء')),
                                    ),
                                    FilledButton(
                                      onPressed: () => Navigator.pop(dialogContext, true),
                                      child: Text(codexText(context, 'حذف')),
                                    ),
                                  ],
                                ),
                              );
                              if (confirmed != true || !context.mounted) return;
                              try {
                                final storagePath = file['storage_path'] as String;
                                await client.from('task_attachments').delete().eq('id', file['id'] as String);
                                if (context.mounted) setSheetState(() => filesFuture = loadFiles());
                                try {
                                  await client.storage.from('codex-task-files').remove([storagePath]);
                                } catch (storageError) {
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text('${codexText(context, 'تم فصل المرفق عن المهمة، لكن تعذر تنظيف الملف الخاص من التخزين')}: $storageError'),
                                      ),
                                    );
                                  }
                                  return;
                                }
                              } catch (error) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(codexText(context, 'تعذر حذف المرفق. تحقق من الصلاحيات وحاول مرة أخرى.'))),
                                  );
                                }
                              }
                            },
                          ),
                      ],
                    ),
                  )).toList());
                },
              )),
            ]),
          ),
        )),
      )),
    );
  }

  Future<void> _editTask(BuildContext context, WidgetRef ref, TaskItem existing) async {
    final policy = ref.read(accessPolicyProvider).valueOrNull;
    final uid = ref.read(supabaseClientProvider)?.auth.currentUser?.id;
    final canEdit = policy?.allows(CodexPermission.manageTasks) == true &&
        (policy?.allows(CodexPermission.manageTeamTasks) == true ||
         existing.assignedToUid == uid);
    if (!canEdit) return;
    final supabase = ref.read(supabaseClientProvider);
    if (supabase == null) return;
    final clients = ref.read(clientsProvider).valueOrNull ?? const <Client>[];
    final canAssignTeam = policy?.allows(CodexPermission.manageTeamTasks) == true;
    final canViewProjects = policy?.allows(CodexPermission.viewProjects) == true ||
        policy?.allows(CodexPermission.manageProjects) == true;
    List<Map<String, dynamic>> employees = [];
    List<Map<String, dynamic>> projects = [];
    try {
      if (canAssignTeam) {
        final rows = await supabase.from('chat_contacts').select('firebase_uid,full_name,username');
        employees = rows.map((row) => Map<String, dynamic>.from(row)).toList();
      } else if (uid != null) {
        employees = [{'firebase_uid': uid, 'full_name': 'أنا'}];
      }
      if (canViewProjects) {
        final rows = await supabase.from('projects').select('id,name').order('name');
        projects = rows.map((row) => Map<String, dynamic>.from(row)).toList();
      }
      if (existing.projectId != null && projects.every((p) => p['id'] != existing.projectId)) {
        projects.add({'id': existing.projectId, 'name': existing.projectName.isEmpty ? 'المشروع الحالي' : existing.projectName});
      }
      if (existing.assignedToUid != null && employees.every((e) => e['firebase_uid'] != existing.assignedToUid)) {
        employees.add({'firebase_uid': existing.assignedToUid, 'full_name': 'المسؤول الحالي'});
      }
    } catch (error) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر تحميل بيانات التعديل. حاول تحديث قائمة المهام.'))));
      return;
    }
    if (!context.mounted) return;
    final updated = await showDialog<TaskItem>(
      context: context,
      builder: (_) => _TaskFormDialog(
        clients: clients,
        employees: employees,
        projects: projects,
        currentUid: uid,
        canAssignTeam: canAssignTeam,
        existing: existing,
      ),
    );
    if (updated == null || !context.mounted) return;
    try {
      await ref.read(tasksActionsProvider).save(updated);
    } catch (error) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, _safeTaskError(error, 'تعذر تحديث المهمة. تحقق من البيانات والصلاحيات وحاول مرة أخرى.')))));
    }
  }

  Future<void> _createTask(BuildContext context, WidgetRef ref) async {
    final policy = ref.read(accessPolicyProvider).valueOrNull;
    final canCreate = policy?.allows(CodexPermission.manageTasks) == true;
    if (!canCreate) return;
    final canAssignTeam = policy?.allows(CodexPermission.manageTeamTasks) == true;
    final clients = ref.read(clientsProvider).valueOrNull ?? const <Client>[];
    final supabase = ref.read(supabaseClientProvider);
    if (supabase == null) return;
    List<Map<String, dynamic>> employees = [];
    List<Map<String, dynamic>> projects = [];
    final canViewProjects = policy?.allows(CodexPermission.viewProjects) == true ||
        policy?.allows(CodexPermission.manageProjects) == true;
    if (canViewProjects) {
      try {
        final rows = await supabase.from('projects').select('id,name').order('name');
        projects = rows.map((row) => Map<String, dynamic>.from(row)).toList();
      } catch (_) {
        projects = [];
      }
    }
    try {
      final response = await supabase.from('chat_contacts').select('firebase_uid,full_name,username,role,job_title,department');
      employees = (response as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      if (!canAssignTeam) {
        employees = employees.where((employee) =>
            employee['firebase_uid'] == supabase.auth.currentUser?.id).toList();
      }
    } catch (error) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر تحميل قائمة الموظفين. تحقق من صلاحية عرض الفريق وحاول مرة أخرى.'))));
      return;
    }
    if (!context.mounted) return;
    final task = await showDialog<TaskItem>(
      context: context,
      builder: (_) => _TaskFormDialog(
        clients: clients,
        employees: employees,
        projects: projects,
        currentUid: supabase.auth.currentUser?.id,
        canAssignTeam: canAssignTeam,
      ),
    );
    if (task == null || !context.mounted) return;
    try {
      await ref.read(tasksActionsProvider).save(task);
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, _safeTaskError(error, 'تعذر حفظ المهمة. تحقق من البيانات والصلاحيات وحاول مرة أخرى.')))));
      }
    }
  }
  Future<void> _manageDependencies(BuildContext context, WidgetRef ref, TaskItem task) async {
    final db = ref.read(supabaseClientProvider);
    final policy = ref.read(accessPolicyProvider).valueOrNull;
    if (db == null || task.projectId == null || policy?.allows(CodexPermission.manageTasks) != true) return;
    try {
      final candidates = await db.from('tasks')
          .select('id,title')
          .eq('project_id', task.projectId!)
          .neq('id', task.id)
          .order('title');
      final existing = await db.from('task_dependencies')
          .select('depends_on_task_id,dependency_type,lag_minutes')
          .eq('task_id', task.id);
      if (!context.mounted) return;
      final result = await showDialog<List<Map<String, dynamic>>>(
        context: context,
        builder: (_) => _TaskDependenciesDialog(
          tasks: candidates.map((row) => Map<String, dynamic>.from(row)).toList(),
          initialDependencies: existing.map((row) => Map<String, dynamic>.from(row)).toList(),
        ),
      );
      if (result == null || !context.mounted) return;
      final dependencies = result;
      await db.rpc('set_codex_task_dependencies', params: {
        'p_task_id': task.id,
        'p_dependencies': dependencies,
      });
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(codexText(context, 'تم تحديث اعتماد المهام.'))),
        );
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(codexText(context, 'تعذر تحديث اعتماد المهمة. تحقق من الصلاحيات والمهام المرتبطة وحاول مرة أخرى.'))),
        );
      }
    }
  }

}

class _TaskDependenciesDialog extends StatefulWidget {
  const _TaskDependenciesDialog({
    required this.tasks,
    required this.initialDependencies,
  });
  final List<Map<String, dynamic>> tasks;
  final List<Map<String, dynamic>> initialDependencies;
  @override
  State<_TaskDependenciesDialog> createState() => _TaskDependenciesDialogState();
}

class _TaskDependenciesDialogState extends State<_TaskDependenciesDialog> {
  late final Set<String> _selected;
  final Map<String, String> _types = {};
  final Map<String, TextEditingController> _lags = {};

  @override
  void initState() {
    super.initState();
    _selected = <String>{};
    for (final dependency in widget.initialDependencies) {
      final id = dependency['depends_on_task_id'] as String?;
      if (id == null) continue;
      _selected.add(id);
      _types[id] = dependency['dependency_type'] as String? ?? 'finish_to_start';
      _lags[id] = TextEditingController(text: '${dependency['lag_minutes'] ?? 0}');
    }
  }

  TextEditingController _lagController(String id) =>
      _lags.putIfAbsent(id, () => TextEditingController(text: '0'));

  @override
  void dispose() {
    for (final controller in _lags.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: Directionality.of(context),
    child: AlertDialog(
      title: Text(codexText(context, 'اعتماد المهمة على مهام سابقة')),
      content: SizedBox(
        width: (MediaQuery.sizeOf(context).width - 64).clamp(0.0, 480.0).toDouble(),
        height: (MediaQuery.sizeOf(context).height * .55).clamp(180.0, 480.0).toDouble(),
        child: widget.tasks.isEmpty
            ? Center(child: Text(codexText(context, 'لا توجد مهام أخرى داخل هذا المشروع.')))
            : ListView(
                children: widget.tasks.map((task) {
                  final id = task['id'] as String;
                  final selected = _selected.contains(id);
                  final lagController = _lagController(id);
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Column(
                        children: [
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            value: selected,
                            title: Text(task['title']?.toString() ?? codexText(context, 'مهمة')),
                            onChanged: (checked) => setState(() {
                              if (checked == true) {
                                _selected.add(id);
                                _types.putIfAbsent(id, () => 'finish_to_start');
                              } else {
                                _selected.remove(id);
                              }
                            }),
                          ),
                          if (selected) ...[
                            DropdownButtonFormField<String>(
                              value: _types[id] ?? 'finish_to_start',
                              decoration: InputDecoration(labelText: codexText(context, 'نوع الاعتماد')),
                              items: [
                                DropdownMenuItem(value: 'finish_to_start', child: Text(codexText(context, 'نهاية السابقة ← بداية المهمة'))),
                                DropdownMenuItem(value: 'start_to_start', child: Text(codexText(context, 'بداية السابقة ← بداية المهمة'))),
                                DropdownMenuItem(value: 'finish_to_finish', child: Text(codexText(context, 'نهاية السابقة ← نهاية المهمة'))),
                                DropdownMenuItem(value: 'start_to_finish', child: Text(codexText(context, 'بداية السابقة ← نهاية المهمة'))),
                              ],
                              onChanged: (value) => setState(() => _types[id] = value ?? 'finish_to_start'),
                            ),
                            TextField(
                              controller: lagController,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(labelText: codexText(context, 'الفاصل الزمني بالدقائق')),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(codexText(context, 'إلغاء'))),
        FilledButton(
          onPressed: () {
            final dependencies = <Map<String, dynamic>>[];
            for (final id in _selected) {
              final lag = int.tryParse(_lagController(id).text.trim());
              if (lag == null || lag < 0 || lag > 525600) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(codexText(context, 'أدخل فاصلًا زمنيًا صحيحًا من 0 إلى 525600 دقيقة.'))),
                );
                return;
              }
              dependencies.add({
                'depends_on_task_id': id,
                'dependency_type': _types[id] ?? 'finish_to_start',
                'lag_minutes': lag,
              });
            }
            Navigator.pop(context, dependencies);
          },
          child: Text(codexText(context, 'حفظ الاعتمادات')),
        ),
      ],
    ),
  );
}

class _TaskFormDialog extends StatefulWidget {
  const _TaskFormDialog({required this.clients, required this.employees, required this.projects, required this.currentUid, required this.canAssignTeam, this.existing});
  final List<Client> clients;
  final List<Map<String, dynamic>> employees;
  final List<Map<String, dynamic>> projects;
  final String? currentUid;
  final bool canAssignTeam;
  final TaskItem? existing;
  @override
  State<_TaskFormDialog> createState() => _TaskFormDialogState();
}

class _TaskFormDialogState extends State<_TaskFormDialog> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();
  TaskPriority _priority = TaskPriority.medium;
  DateTime _start = DateTime.now();
  DateTime? _due;
  String _clientId = '';
  String _clientName = '';
  String? _projectId;
  String _projectName = '';
  String? _assignedToUid;
  TaskStatus _status = TaskStatus.todo;

  @override
  void initState() {
    super.initState();
    final task = widget.existing;
    if (task != null) {
      _title.text = task.title;
      _description.text = task.description;
      _priority = task.priority;
      _start = task.startAt ?? task.dueAt ?? DateTime.now();
      _due = task.dueAt;
      _clientId = task.clientId;
      _clientName = task.clientName;
      _projectId = task.projectId;
      _projectName = task.projectName;
      _assignedToUid = task.assignedToUid;
      _status = task.status;
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: Directionality.of(context),
    child: AlertDialog(
      title: Text(widget.existing == null ? codexText(context, 'إنشاء مهمة') : codexText(context, 'تعديل المهمة')),
      content: SizedBox(
        width: (MediaQuery.sizeOf(context).width - 64).clamp(0.0, 420.0).toDouble(),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextFormField(
                controller: _title,
                decoration: InputDecoration(labelText: codexText(context, 'عنوان المهمة')),
                validator: (value) => value == null || value.trim().isEmpty ? 'اكتب عنوان المهمة' : null,
              ),
              const SizedBox(height: 10),
              TextField(controller: _description, maxLines: 2, decoration: InputDecoration(labelText: codexText(context, 'الوصف (اختياري)'))),
              const SizedBox(height: 10),
              DropdownButtonFormField<TaskPriority>(
                value: _priority,
                decoration: InputDecoration(labelText: codexText(context, 'الأولوية')),
                items: TaskPriority.values.map((value) => DropdownMenuItem(value: value, child: Text(_priorityLabel(value)))).toList(),
                onChanged: (value) { if (value != null) setState(() => _priority = value); },
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: _assignedToUid ?? widget.currentUid,
                decoration: InputDecoration(labelText: codexText(context, 'الموظف المسؤول عن المهمة *')),
                items: widget.employees.map((employee) => DropdownMenuItem<String>(
                  value: employee['firebase_uid'] as String,
                  child: Text((employee['full_name'] as String?) ?? (employee['username'] as String?) ?? codexText(context, 'موظف')),
                )).toList(),
                onChanged: widget.canAssignTeam
                    ? (value) => setState(() => _assignedToUid = value)
                    : null,
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: _clientId,
                decoration: InputDecoration(labelText: codexText(context, 'ربط بعميل (اختياري)')),
                items: [
                  DropdownMenuItem(value: '', child: Text(codexText(context, 'بدون عميل'))),
                  if (_clientId.isNotEmpty && widget.clients.every((client) => client.id != _clientId))
                    DropdownMenuItem(value: _clientId, child: Text(_clientName.isEmpty ? codexText(context, 'العميل الحالي') : _clientName)),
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
              if (widget.projects.isNotEmpty)
                DropdownButtonFormField<String?>(
                  value: _projectId,
                  decoration: InputDecoration(labelText: codexText(context, 'ربط بمشروع (اختياري)')),
                  items: [
                    DropdownMenuItem<String?>(value: null, child: Text(codexText(context, 'بدون مشروع'))),
                    ...widget.projects.map((project) => DropdownMenuItem<String?>(
                      value: project['id'] as String,
                      child: Text(project['name'] as String? ?? codexText(context, 'مشروع')),
                    )),
                  ],
                  onChanged: (value) {
                    setState(() {
                      _projectId = value;
                      final matches = widget.projects.where((project) => project['id'] == value);
                      _projectName = matches.isEmpty ? '' : matches.first['name'] as String? ?? '';
                    });
                  },
                ),
              const SizedBox(height: 10),
              if (widget.existing != null)
                InputDecorator(
                  decoration: InputDecoration(labelText: codexText(context, 'حالة المهمة')),
                  child: Text(widget.existing!.statusLabel),
                ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: context,
                    firstDate: DateTime.now().subtract(const Duration(days: 365)),
                    lastDate: DateTime.now().add(const Duration(days: 3650)),
                    initialDate: _start,
                  );
                  if (picked != null && context.mounted) setState(() {
                    _start = picked;
                    if (_due != null && _due!.isBefore(_start)) _due = _start.add(const Duration(days: 1));
                  });
                },
                icon: const Icon(Icons.play_arrow_rounded),
                label: Text('${codexText(context, 'تاريخ البداية')}: ${_date(_start)}'),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: context,
                          firstDate: _start,
                          lastDate: DateTime.now().add(const Duration(days: 3650)),
                          initialDate: _due == null || _due!.isBefore(_start) ? _start : _due!,
                        );
                        if (picked != null && context.mounted) setState(() => _due = picked);
                      },
                      icon: const Icon(Icons.calendar_month),
                      label: Text(_due == null ? '${codexText(context, 'موعد التسليم')}: ${codexText(context, 'بدون موعد تسليم')}' : '${codexText(context, 'موعد التسليم')}: ${_date(_due!)}'),
                    ),
                  ),
                  if (_due != null)
                    IconButton(
                      tooltip: codexText(context, 'إزالة موعد التسليم'),
                      onPressed: () => setState(() => _due = null),
                      icon: const Icon(Icons.event_busy_outlined),
                    ),
                ],
              ),
            ]),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(codexText(context, 'إلغاء'))),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(context, TaskItem(
              id: widget.existing?.id ?? generateUuidV4(),
              title: _title.text.trim(),
              description: _description.text.trim(),
              status: _status,
              priority: _priority,
              startAt: _start,
              dueAt: _due,
              clientId: _clientId,
              clientName: _clientName,
              projectId: _projectId,
              projectName: _projectName,
              assignedToUid: _assignedToUid ?? widget.currentUid,
              createdByUid: widget.existing?.createdByUid,
              estimatedMinutes: widget.existing?.estimatedMinutes,
              actualMinutes: widget.existing?.actualMinutes,
            ));
          },
          child: Text(codexText(context, 'حفظ')),
        ),
      ],
    ),
  );
}

String _priorityLabel(TaskPriority priority) => switch (priority) {
  TaskPriority.low => 'منخفضة',
  TaskPriority.medium => 'متوسطة',
  TaskPriority.high => 'عالية',
  TaskPriority.urgent => 'عاجلة',
};

bool _isOpen(TaskItem task) => task.status != TaskStatus.done && task.status != TaskStatus.cancelled;
TaskItem _copyTask(TaskItem task, {TaskStatus? status}) => TaskItem(
  id: task.id,
  title: task.title,
  description: task.description,
  status: status ?? task.status,
  priority: task.priority,
  startAt: task.startAt,
  dueAt: task.dueAt,
  clientId: task.clientId,
  clientName: task.clientName,
  assignedToUid: task.assignedToUid,
  createdByUid: task.createdByUid,
  projectId: task.projectId,
  projectName: task.projectName,
  estimatedMinutes: task.estimatedMinutes,
  actualMinutes: task.actualMinutes,
  updatedAt: task.updatedAt,
);
String _date(DateTime date) => '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.label, required this.value, required this.icon, this.danger = false});
  final String label;
  final String value;
  final IconData icon;
  final bool danger;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = danger ? CodexColors.danger : scheme.primary;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withOpacity(.42),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: scheme.outlineVariant.withOpacity(.68)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: color, size: 19),
        const SizedBox(height: 7),
        Text(value, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900, color: danger ? color : null, fontFeatures: const [FontFeature.tabularFigures()])),
        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
      ]),
    );
  }
}


String _safeTaskError(Object error, String fallback) {
  if (error is StateError) {
    final message = error.message.toString().trim();
    if (message.isNotEmpty) return message;
  }
  return fallback;
}
