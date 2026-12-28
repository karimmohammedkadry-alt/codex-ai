import 'package:flutter/material.dart';
import '../../../core/widgets/codex_loading_skeleton.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/localization/codex_localization.dart';
import '../../../core/security/access_policy.dart';
import '../../../core/theme/codex_theme.dart';
import '../../tasks/domain/task_item.dart';
import '../../tasks/presentation/tasks_providers.dart';
import '../../attendance/presentation/attendance_cairo_business_date_provider.dart';

final projectsListProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final db = ref.watch(supabaseClientProvider);
  if (db == null) throw StateError('تعذر الاتصال بالخدمة');
  const pageSize = 500;
  final rows = <Map<String, dynamic>>[];
  for (var offset = 0;; offset += pageSize) {
    final page = await db
        .from('projects')
        .select('id,name,description,status,priority,start_date,due_date,owner_uid,created_at')
        .order('created_at', ascending: false)
        .order('id', ascending: true)
        .range(offset, offset + pageSize - 1);
    rows.addAll(page.map((row) => Map<String, dynamic>.from(row)));
    if (page.length < pageSize) break;
  }
  return rows;
});

class ProjectsPage extends ConsumerStatefulWidget {
  const ProjectsPage({super.key});
  @override
  ConsumerState<ProjectsPage> createState() => _ProjectsPageState();
}

class _ProjectsPageState extends ConsumerState<ProjectsPage> {
  late Future<List<Map<String, dynamic>>> _future;
  String _filter = 'all';
  int _visibleCount = 50;
  final _search = TextEditingController();

  static const _statuses = {
    'planned': 'مخطط',
    'active': 'قيد التنفيذ',
    'on_hold': 'متوقف مؤقتًا',
    'completed': 'مكتمل',
    'cancelled': 'ملغي',
  };
  static const _priorities = {
    'low': 'منخفض',
    'medium': 'متوسط',
    'high': 'مرتفع',
    'urgent': 'عاجل',
  };

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Map<String, dynamic>>> _load() => ref.read(projectsListProvider.future);

  void _refresh() {
    if (!mounted) return;
    ref.invalidate(projectsListProvider);
    setState(() => _future = _load());
  }

  Future<void> _createProject() async {
    if (ref.read(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageProjects) != true) return;
    final db = ref.read(supabaseClientProvider);
    final uid = db?.auth.currentUser?.id;
    if (db == null || uid == null) return;
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => const _ProjectFormDialog(),
    );
    if (values == null || !mounted) return;
    try {
      await db.from('projects').insert({
        ...values,
        'owner_uid': uid,
        'created_by_uid': uid,
      });
      _refresh();
      if (mounted) _message(codexText(context, 'تم إنشاء المشروع'));
    } catch (error) {
      if (mounted) _message(codexText(context, 'تعذر إنشاء المشروع. تحقق من البيانات والصلاحيات وحاول مرة أخرى.'));
    }
  }

  Future<void> _openProject(Map<String, dynamic> project, bool canManage) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ProjectWorkspace(
        project: project,
        canManage: canManage,
        statuses: _statuses,
        priorities: _priorities,
      ),
    );
    if (mounted) _refresh();
  }

  void _message(String value) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  @override
  Widget build(BuildContext context) {
    final policy = ref.watch(accessPolicyProvider).valueOrNull;
    final cairoBusinessDate = ref.watch(attendanceCairoBusinessDateProvider).valueOrNull;
    final canManage = policy?.allows(CodexPermission.manageProjects) ?? false;
    return Directionality(
      textDirection: Directionality.of(context),
      child: Scaffold(
        appBar: AppBar(
          title: Text(codexText(context, 'إدارة المشروعات')),
          actions: [
            IconButton(onPressed: _refresh, tooltip: codexText(context, 'تحديث'), icon: const Icon(Icons.refresh)),
          ],
        ),
        floatingActionButton: canManage
            ? FloatingActionButton.extended(
                onPressed: _createProject,
                icon: const Icon(Icons.add),
                label: Text(codexText(context, 'مشروع جديد')),
              )
            : null,
        body: FutureBuilder<List<Map<String, dynamic>>>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const CodexLoadingSkeleton();
            }
            if (snapshot.hasError) {
              final theme = Theme.of(context);
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.cloud_off_outlined,
                          size: 42, color: theme.colorScheme.error),
                      const SizedBox(height: 12),
                      Text(
                        codexText(context, 'تعذر تحميل المشروعات'),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        codexText(context, 'تحقق من الاتصال والصلاحيات ثم حاول مرة أخرى.'),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        onPressed: _refresh,
                        icon: const Icon(Icons.refresh_rounded),
                        label: Text(codexText(context, 'إعادة المحاولة')),
                      ),
                    ]),
                  ),
                ),
              );
            }
            final projects = snapshot.data ?? [];
            final query = _search.text.trim().toLowerCase();
            final visible = projects.where((project) {
              final matchesStatus = _filter == 'all' || project['status'] == _filter;
              final matchesSearch = query.isEmpty ||
                  (project['name']?.toString() ?? '').toLowerCase().contains(query) ||
                  (project['description']?.toString() ?? '').toLowerCase().contains(query);
              return matchesStatus && matchesSearch;
            }).toList();
            final active = projects.where((p) => p['status'] == 'active').length;
            // Project due_date is a calendar date, not a timestamp. Compare
            // date-only values against the server's Cairo business date so a
            // project due today is not marked overdue after local midnight.
            final overdue = cairoBusinessDate == null ? 0 : projects.where((p) {
              final due = DateTime.tryParse(p['due_date']?.toString() ?? '');
              final dueDate = due == null ? null : DateTime(due.year, due.month, due.day);
              final today = DateTime(cairoBusinessDate.year, cairoBusinessDate.month, cairoBusinessDate.day);
              return dueDate != null && dueDate.isBefore(today) &&
                  !['completed', 'cancelled'].contains(p['status']);
            }).length;
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
              children: [
                _ProjectsHero(total: projects.length, active: active, overdue: overdue),
                const SizedBox(height: 14),
                TextField(
                  controller: _search,
                  onChanged: (_) => setState(() => _visibleCount = 50),
                  textDirection: Directionality.of(context),
                  decoration: InputDecoration(
                    hintText: codexText(context, 'ابحث باسم المشروع أو وصفه...'),
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _search.text.isEmpty ? null : IconButton(
                      onPressed: () => setState(_search.clear),
                      icon: const Icon(Icons.close_rounded),
                      tooltip: codexText(context, 'مسح البحث'),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(children: [
                    _filterChip('all', codexText(context, 'الكل')),
                    for (final entry in _statuses.entries) _filterChip(entry.key, entry.value),
                  ]),
                ),
                const SizedBox(height: 10),
                if (visible.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 42),
                    child: Center(child: Text(codexText(context, 'لا توجد مشروعات في هذا التصنيف'))),
                  ),
                LayoutBuilder(builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 760 ? 2 : 1;
                  final gap = 12.0;
                  final cardWidth =
                      (constraints.maxWidth - gap * (columns - 1)) / columns;
                  return Wrap(
                    spacing: gap,
                    runSpacing: 0,
                    children: [
                      for (final project in visible.take(_visibleCount))
                        SizedBox(
                          width: cardWidth,
                          child: _ProjectCard(
                            project: project,
                            statuses: _statuses,
                            priorities: _priorities,
                            onTap: () => _openProject(project, canManage),
                          ),
                        ),
                    ],
                  );
                }),
                if (visible.length > _visibleCount)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Center(
                      child: OutlinedButton.icon(
                        onPressed: () => setState(() => _visibleCount += 50),
                        icon: const Icon(Icons.expand_more_rounded),
                        label: Text(codexText(context, 'عرض 50 مشروعًا إضافيًا (${visible.length - _visibleCount} متبقية)')),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _filterChip(String value, String label) => Padding(
    padding: const EdgeInsetsDirectional.only(end: 7),
    child: ChoiceChip(
      label: Text(label),
      selected: _filter == value,
      onSelected: (_) => setState(() { _filter = value; _visibleCount = 50; }),
    ),
  );
}

class _ProjectCard extends StatelessWidget {
  const _ProjectCard({required this.project, required this.statuses, required this.priorities, required this.onTap});
  final Map<String, dynamic> project;
  final Map<String, String> statuses;
  final Map<String, String> priorities;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final status = project['status']?.toString() ?? 'planned';
    final color = switch (status) {
      'active' => CodexColors.primary,
      'completed' => CodexColors.success,
      'on_hold' => CodexColors.warning,
      'cancelled' => CodexColors.danger,
      _ => CodexColors.secondary,
    };
    final due = project['due_date']?.toString();
    final priorityKey = project['priority']?.toString() ?? 'medium';
    final priority = priorities[priorityKey] ?? 'متوسط';
    final priorityColor = priorityKey == 'urgent' || priorityKey == 'high'
        ? CodexColors.danger
        : priorityKey == 'low' ? scheme.onSurfaceVariant : CodexColors.primary;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: scheme.surface,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: scheme.outlineVariant.withOpacity(.72)),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [color.withOpacity(.17), color.withOpacity(.07)],
                      ),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: color.withOpacity(.16)),
                    ),
                    child: Icon(Icons.folder_copy_rounded, color: color, size: 23),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          project['name']?.toString() ?? codexText(context, 'مشروع بدون اسم'),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900),
                        ),
                        if ((project['description']?.toString() ?? '').isNotEmpty) ...[
                          const SizedBox(height: 5),
                          Text(
                            project['description'].toString(),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                              height: 1.45,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      color: color.withOpacity(.10),
                      borderRadius: BorderRadius.circular(30),
                      border: Border.all(color: color.withOpacity(.16)),
                    ),
                    child: Text(
                      codexText(context, statuses[status] ?? status),
                      style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w900),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 15),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _ProjectInfoTag(
                    icon: Icons.flag_outlined,
                    label: codexText(context, 'الأولوية: $priority'),
                    color: priorityColor,
                  ),
                  if (due != null && due.isNotEmpty)
                    _ProjectInfoTag(
                      icon: Icons.event_outlined,
                      label: codexText(context, 'التسليم: $due'),
                      color: scheme.onSurfaceVariant,
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Divider(height: 1, color: scheme.outlineVariant.withOpacity(.7)),
              const SizedBox(height: 11),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      codexText(context, 'فتح مساحة المشروع'),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  Icon(
                    Directionality.of(context) == TextDirection.rtl
                        ? Icons.arrow_back_rounded
                        : Icons.arrow_forward_rounded,
                    size: 18,
                    color: scheme.primary,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProjectInfoTag extends StatelessWidget {
  const _ProjectInfoTag({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(10, 7, 11, 7),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withOpacity(.48),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: scheme.outlineVariant.withOpacity(.65)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProjectWorkspace extends ConsumerStatefulWidget {
  const _ProjectWorkspace({
    required this.project,
    required this.canManage,
    required this.statuses,
    required this.priorities,
  });
  final Map<String, dynamic> project;
  final bool canManage;
  final Map<String, String> statuses;
  final Map<String, String> priorities;

  @override
  ConsumerState<_ProjectWorkspace> createState() => _ProjectWorkspaceState();
}

class _ProjectWorkspaceState extends ConsumerState<_ProjectWorkspace> {
  late Future<_WorkspaceData> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_WorkspaceData> _load() async {
    final db = ref.read(supabaseClientProvider);
    if (db == null) throw StateError('تعذر الاتصال بالخدمة');
    final policy = await ref.read(accessPolicyProvider.future);
    final uid = db.auth.currentUser?.id;
    final canViewTasks = policy?.allows(CodexPermission.viewTasks) == true ||
        policy?.allows(CodexPermission.manageTasks) == true;
    final canViewPhases = policy?.allows(CodexPermission.viewPhases) == true ||
        policy?.allows(CodexPermission.managePhases) == true;
    final canViewTeam = policy?.allows(CodexPermission.viewTeam) == true;
    final canViewProjectContributions = canViewTeam &&
        (policy?.allows(CodexPermission.viewProjects) == true ||
            policy?.allows(CodexPermission.manageProjects) == true);
    final canViewDirectory = canViewTeam ||
        policy?.allows(CodexPermission.viewChat) == true ||
        policy?.allows(CodexPermission.assignClients) == true;

    Future<List<Map<String, dynamic>>> loadPagedRows(
      Future<List<dynamic>> Function(int from, int to) fetch,
    ) async {
      const pageSize = 500;
      final rows = <Map<String, dynamic>>[];
      for (var offset = 0;; offset += pageSize) {
        final page = await fetch(offset, offset + pageSize - 1);
        rows.addAll(page.map((row) => Map<String, dynamic>.from(row)));
        if (page.length < pageSize) break;
      }
      return rows;
    }

    // Independent project datasets load together; large datasets are paginated.
    final results = await Future.wait<List<Map<String, dynamic>>>([
      canViewTasks
          ? loadPagedRows((from, to) async => await db.from('tasks')
              .select('id,title,description,status,priority,assigned_to_uid,start_at,due_at,created_by_uid,updated_at')
              .eq('project_id', widget.project['id'])
              .order('due_at').order('id')
              .range(from, to))
          : Future.value(<Map<String, dynamic>>[]),
      canViewTeam || uid != null
          ? loadPagedRows((from, to) async => await (canViewTeam
              ? db.from('project_members').select('employee_uid')
                  .eq('project_id', widget.project['id'])
              : db.from('project_members').select('employee_uid')
                  .eq('project_id', widget.project['id']).eq('employee_uid', uid!))
              .order('employee_uid').range(from, to))
          : Future.value(<Map<String, dynamic>>[]),
      canViewDirectory
          ? loadPagedRows((from, to) async => await db.from('chat_contacts')
              .select('firebase_uid,full_name,username,role,job_title,department')
              .order('firebase_uid').range(from, to))
          : Future.value(<Map<String, dynamic>>[]),
      canViewPhases
          ? loadPagedRows((from, to) async => await db.from('project_phases')
              .select('id,name,status,start_date,due_date,sort_order,owner_uid')
              .eq('project_id', widget.project['id'])
              .order('sort_order').order('id')
              .range(from, to))
          : Future.value(<Map<String, dynamic>>[]),
      canViewProjectContributions
          ? loadPagedRows((from, to) async => await db.from('project_member_contributions')
              .select('employee_uid,contribution_percent')
              .eq('project_id', widget.project['id'])
              .order('employee_uid').range(from, to))
          : Future.value(<Map<String, dynamic>>[]),
    ]);

    // Project workspaces must reflect the same encrypted offline status
    // outbox as the main Tasks page. Only pending operations are optimistic;
    // conflicts continue to show the authoritative server status.
    try {
      final queued = await ref.read(offlineTaskStatusQueueProvider.future);
      final pendingStatuses = <String, String>{};
      for (final operation in queued) {
        if (operation.state == 'pending') {
          pendingStatuses[operation.taskId] = operation.newStatus;
        }
      }
      for (final task in results[0]) {
        final pendingStatus = pendingStatuses[task['id']?.toString()];
        if (pendingStatus != null) task['status'] = pendingStatus;
      }
    } catch (_) {
      // A damaged/unavailable local queue must not block online project access.
    }

    final taskIds = results[0].map((task) => task['id']).whereType<String>().toList();
    final dependencies = <Map<String, dynamic>>[];
    const dependencyBatchSize = 200;
    for (var offset = 0; offset < taskIds.length; offset += dependencyBatchSize) {
      final ids = taskIds.skip(offset).take(dependencyBatchSize).toList();
      dependencies.addAll((await db.from('task_dependencies')
          .select('id,task_id,depends_on_task_id,dependency_type,lag_minutes')
          .inFilter('task_id', ids))
          .map((row) => Map<String, dynamic>.from(row)));
    }
    return _WorkspaceData(results[0], results[1], results[2], results[3], results[4], dependencies);
  }

  void _refresh() {
    if (!mounted) return;
    setState(() => _future = _load());
  }

  String _employeeName(_WorkspaceData data, String? uid) {
    for (final employee in data.employees) {
      if (employee['firebase_uid'] == uid) {
        return employee['full_name']?.toString() ?? employee['username']?.toString() ?? codexText(context, 'عضو فريق');
      }
    }
    return codexText(context, 'غير محدد');
  }

  Future<void> _changeProject() async {
    if (ref.read(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageProjects) != true) return;
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _ProjectFormDialog(existing: widget.project),
    );
    if (values == null || !mounted) return;
    try {
      final updated = await ref.read(supabaseClientProvider)!.from('projects')
          .update({...values, 'updated_at': DateTime.now().toUtc().toIso8601String()})
          .eq('id', widget.project['id'])
          .select('id')
          .maybeSingle();
      if (!mounted) return;
      if (updated == null) {
        throw StateError('لم يتم تحديث المشروع؛ ربما لم يعد متاحًا أو لا تملك الصلاحية.');
      }
      widget.project.addAll(values);
      _refresh();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تم تحديث بيانات المشروع'))));
    } catch (error) {
      final message = values['status'] == 'completed'
          ? 'لا يمكن إغلاق المشروع قبل إنهاء المهام والمراحل ونتائج QA والعيوب وعمليات النشر المسجلة.'
          : 'تعذر تحديث المشروع. تحقق من البيانات والصلاحيات وحاول مرة أخرى.';
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(codexText(context, message))),
      );
    }
  }

  Future<void> _addTask(_WorkspaceData data) async {
    final policy = ref.read(accessPolicyProvider).valueOrNull;
    final uid = ref.read(supabaseClientProvider)?.auth.currentUser?.id;
    final isProjectMember = widget.project['owner_uid']?.toString() == uid ||
        data.members.any((member) => member['employee_uid']?.toString() == uid);
    final canCreateTask = policy?.allows(CodexPermission.manageTasks) == true &&
        (policy?.allows(CodexPermission.manageTeamTasks) == true || isProjectMember);
    if (!canCreateTask) return;
    final canAssignTeam = policy?.allows(CodexPermission.manageTeamTasks) == true &&
        policy?.allows(CodexPermission.viewTeam) == true;
    final db = ref.read(supabaseClientProvider);
    if (db == null || uid == null) return;
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _ProjectTaskDialog(
        employees: canAssignTeam
            ? data.employees
            : data.employees.where((employee) => employee['firebase_uid'] == uid).toList(),
        currentUid: uid,
      ),
    );
    if (values == null || !mounted) return;
    try {
      await db.rpc('create_codex_project_task_atomically', params: {
        'p_project_id': widget.project['id'],
        'p_task': values,
      });
      if (!mounted) return;
      _refresh();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تمت إضافة المهمة للمشروع'))));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر إضافة المهمة للمشروع. تحقق من البيانات والصلاحيات وحاول مرة أخرى.'))));
    }
  }

  Future<void> _addMember(_WorkspaceData data) async {
    final policy = ref.read(accessPolicyProvider).valueOrNull;
    if (policy?.allows(CodexPermission.manageProjects) != true ||
        policy?.allows(CodexPermission.viewTeam) != true) return;
    final db = ref.read(supabaseClientProvider);
    final uid = db?.auth.currentUser?.id;
    if (db == null || uid == null) return;
    final current = data.members.map((m) => m['employee_uid']).toSet();
    final available = data.employees.where((e) => !current.contains(e['firebase_uid'])).toList();
    if (available.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'كل أعضاء الفريق مضافون بالفعل'))));
      return;
    }
    final selected = await showDialog<String>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: Directionality.of(context),
        child: AlertDialog(
          title: Text(codexText(context, 'إضافة عضو للمشروع')),
          content: SizedBox(
            width: MediaQuery.sizeOf(ctx).width < 600
                ? MediaQuery.sizeOf(ctx).width * .70
                : 380,
            child: DropdownButtonFormField<String>(
              isExpanded: true,
              items: available.map((e) => DropdownMenuItem(
                value: e['firebase_uid'] as String,
                child: Text(e['full_name']?.toString() ?? e['username']?.toString() ?? codexText(context, 'عضو')), 
              )).toList(),
              onChanged: (value) => Navigator.pop(ctx, value),
              decoration: InputDecoration(labelText: codexText(context, 'عضو الفريق')),
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(codexText(context, 'إلغاء')))],
        ),
      ),
    );
    if (selected == null || !mounted) return;
    try {
      await db.from('project_members').insert({
        'project_id': widget.project['id'],
        'employee_uid': selected,
        'added_by_uid': uid,
      });
      _refresh();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذرت إضافة العضو. تحقق من عضوية الفريق والصلاحيات وحاول مرة أخرى.'))));
    }
  }

  Future<void> _manageContributions(_WorkspaceData data) async {
    final policy = ref.read(accessPolicyProvider).valueOrNull;
    if (policy?.allows(CodexPermission.manageProjects) != true) return;
    final db = ref.read(supabaseClientProvider);
    final uid = db?.auth.currentUser?.id;
    if (db == null || uid == null || data.members.isEmpty) return;
    final controllers = <String, TextEditingController>{};
    for (final member in data.members) {
      final employeeUid = member['employee_uid'].toString();
      final rows = data.contributions.where((row) => row['employee_uid'] == employeeUid);
      final existing = rows.isEmpty ? null : rows.first;
      final value = existing?['contribution_percent'];
      controllers[employeeUid] = TextEditingController(text: value == null ? '' : value.toString());
    }
    final save = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: Directionality.of(context),
        child: AlertDialog(
          title: Text(codexText(context, 'نِسب مساهمة الموظفين')),
          content: SizedBox(width: MediaQuery.sizeOf(context).width < 540 ? MediaQuery.sizeOf(context).width * .78 : 440, child: ListView(shrinkWrap: true, children: [
            Text(codexText(context, 'النسبة اختيارية لكل موظف. اترك الحقل فارغًا إذا لم تحدد نسبة. مجموع النسب المحددة لا يمكن أن يتجاوز 100%.')),
            const SizedBox(height: 12),
            for (final member in data.members)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: TextFormField(
                  controller: controllers[member['employee_uid'].toString()],
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: _employeeName(data, member['employee_uid']?.toString()),
                    suffixText: '%',
                    hintText: codexText(context, 'اختياري'),
                  ),
                ),
              ),
          ])),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(codexText(context, 'إلغاء'))),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(codexText(context, 'حفظ النسب'))),
          ],
        ),
      ),
    );
    if (save == true && mounted) {
      try {
        final shares = <Map<String, dynamic>>[];
        for (final entry in controllers.entries) {
          final raw = entry.value.text.trim();
          final value = raw.isEmpty ? null : double.tryParse(raw.replaceAll(',', '.'));
          if (raw.isNotEmpty && (value == null || value < 0 || value > 100)) {
            throw FormatException(codexText(context, 'النسبة يجب أن تكون رقمًا من 0 إلى 100.'));
          }
          shares.add({'employee_uid': entry.key, 'contribution_percent': value});
        }
        await db.rpc('set_project_member_contributions', params: {
          'p_project_id': widget.project['id'],
          'p_contributions': shares,
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تم حفظ نسب المساهمة.'))));
          _refresh();
        }
      } catch (error) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر حفظ نسب المساهمة. راجع النسب والصلاحيات وحاول مرة أخرى.'))));
      }
    }
    for (final controller in controllers.values) { controller.dispose(); }
  }

  Future<void> _addTaskDependency(Map<String, dynamic> task, _WorkspaceData data) async {
    final policy = ref.read(accessPolicyProvider).valueOrNull;
    final uid = ref.read(supabaseClientProvider)?.auth.currentUser?.id;
    final canManageTeamTasks =
        policy?.allows(CodexPermission.manageTeamTasks) == true;
    final canManageThisTask = canManageTeamTasks ||
        task['assigned_to_uid']?.toString() == uid ||
        task['created_by_uid']?.toString() == uid;
    if (policy?.allows(CodexPermission.manageTasks) != true ||
        uid == null ||
        !canManageThisTask) return;
    final taskId = task['id']?.toString();
    final existing = data.dependencies
        .where((item) => item['task_id']?.toString() == taskId)
        .map((item) => item['depends_on_task_id']?.toString())
        .toSet();
    final options = data.tasks.where((item) =>
        item['id']?.toString() != taskId &&
        !existing.contains(item['id']?.toString()) &&
        item['status'] != 'done' &&
        (canManageTeamTasks ||
            item['assigned_to_uid']?.toString() == uid ||
            item['created_by_uid']?.toString() == uid)).toList();
    if (options.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'لا توجد مهام أخرى متاحة للاعتماد عليها.'))));
      return;
    }
    final lagController = TextEditingController(text: '0');
    final selected = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) {
        String? value;
        String dependencyType = 'finish_to_start';
        return StatefulBuilder(builder: (context, setDialogState) => AlertDialog(
          title: Text(codexText(context, 'إضافة اعتماد لمهمة')),
          content: SizedBox(
            width: MediaQuery.sizeOf(context).width < 540
                ? MediaQuery.sizeOf(context).width * .84
                : 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  value: value,
                  decoration: InputDecoration(labelText: codexText(context, 'يجب إكمال المهمة أولًا')),
                  items: options.map((item) => DropdownMenuItem(
                    value: item['id'].toString(),
                    child: Text(item['title']?.toString() ?? codexText(context, 'مهمة'), overflow: TextOverflow.ellipsis),
                  )).toList(),
                  onChanged: (next) => setDialogState(() => value = next),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  value: dependencyType,
                  decoration: InputDecoration(labelText: codexText(context, 'نوع الاعتماد')),
                  items: [
                    DropdownMenuItem(value: 'finish_to_start', child: Text(codexText(context, 'انتهاء إلى بدء (FS)'))),
                    DropdownMenuItem(value: 'start_to_start', child: Text(codexText(context, 'بدء إلى بدء (SS)'))),
                    DropdownMenuItem(value: 'finish_to_finish', child: Text(codexText(context, 'انتهاء إلى انتهاء (FF)'))),
                    DropdownMenuItem(value: 'start_to_finish', child: Text(codexText(context, 'بدء إلى انتهاء (SF)'))),
                  ],
                  onChanged: (next) => setDialogState(() {
                    dependencyType = next ?? 'finish_to_start';
                  }),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: lagController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: codexText(context, 'الإزاحة بالدقائق'),
                    helperText: codexText(context, 'من 0 إلى 525600 دقيقة'),
                  ),
                  onChanged: (_) => setDialogState(() {}),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(codexText(context, 'إلغاء'))),
            FilledButton(
              onPressed: value == null ||
                      int.tryParse(lagController.text.trim()) == null ||
                      (int.tryParse(lagController.text.trim()) ?? -1) < 0 ||
                      (int.tryParse(lagController.text.trim()) ?? 525601) > 525600
                  ? null
                  : () => Navigator.pop(dialogContext, {
                        'depends_on_task_id': value,
                        'dependency_type': dependencyType,
                        'lag_minutes': int.parse(lagController.text.trim()),
                      }),
              child: Text(codexText(context, 'حفظ الاعتماد')),
            ),
          ],
        ));
      },
    );
    lagController.dispose();
    if (selected == null || !mounted) return;
    try {
      await ref.read(supabaseClientProvider)!.from('task_dependencies').insert({
        'task_id': taskId,
        'depends_on_task_id': selected['depends_on_task_id'],
        'dependency_type': selected['dependency_type'],
        'lag_minutes': selected['lag_minutes'],
      }).select('id').single();
      _refresh();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تم ربط اعتماد المهمة.'))));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر إضافة اعتماد المهمة. تحقق من المهام والصلاحيات وحاول مرة أخرى.'))));
    }
  }

  Future<void> _removeTaskDependency(
    Map<String, dynamic> dependency,
    _WorkspaceData data,
  ) async {
    final policy = ref.read(accessPolicyProvider).valueOrNull;
    final uid = ref.read(supabaseClientProvider)?.auth.currentUser?.id;
    final canManageTeamTasks =
        policy?.allows(CodexPermission.manageTeamTasks) == true;
    Map<String, dynamic>? task;
    for (final item in data.tasks) {
      if (item['id']?.toString() ==
          dependency['task_id']?.toString()) {
        task = item;
        break;
      }
    }
    final canManageThisTask = canManageTeamTasks ||
        task?['assigned_to_uid']?.toString() == uid ||
        task?['created_by_uid']?.toString() == uid;
    if (policy?.allows(CodexPermission.manageTasks) != true ||
        uid == null ||
        task == null ||
        !canManageThisTask) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(codexText(context, 'إزالة اعتماد المهمة؟')),
        content: Text(codexText(context, 'سيتم إزالة رابط الاعتماد فقط، ولن يتم حذف أي مهمة أو بيانات مشروع.')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(codexText(context, 'إلغاء')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(codexText(context, 'إزالة الاعتماد')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final removed = await ref.read(supabaseClientProvider)!
          .from('task_dependencies')
          .delete()
          .eq('id', dependency['id'])
          .select('id')
          .maybeSingle();
      if (removed == null) {
        throw StateError('Task dependency was not removed.');
      }
      _refresh();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(codexText(context, 'تمت إزالة رابط الاعتماد.'))),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(codexText(context, 'تعذر إزالة الاعتماد. تحقق من الصلاحيات وحالة المهمة.'))),
        );
      }
    }
  }

  Future<void> _changeTaskStatus(Map<String, dynamic> task, String status) async {
    if (!const {'todo', 'in_progress', 'blocked', 'done', 'cancelled'}.contains(status)) {
      return;
    }
    final policy = ref.read(accessPolicyProvider).valueOrNull;
    final uid = ref.read(supabaseClientProvider)?.auth.currentUser?.id;
    final canUpdate = policy?.allows(CodexPermission.manageTasks) == true &&
        (policy?.allows(CodexPermission.manageTeamTasks) == true ||
            task['assigned_to_uid']?.toString() == uid);
    if (!canUpdate) return;
    try {
      final currentStatus = switch (task['status']?.toString()) {
        'in_progress' => TaskStatus.inProgress,
        'blocked' => TaskStatus.blocked,
        'done' => TaskStatus.done,
        'cancelled' => TaskStatus.cancelled,
        _ => TaskStatus.todo,
      };
      final nextStatus = switch (status) {
        'in_progress' => TaskStatus.inProgress,
        'blocked' => TaskStatus.blocked,
        'done' => TaskStatus.done,
        'cancelled' => TaskStatus.cancelled,
        _ => TaskStatus.todo,
      };
      final priority = switch (task['priority']?.toString()) {
        'low' => TaskPriority.low,
        'high' => TaskPriority.high,
        'urgent' => TaskPriority.urgent,
        _ => TaskPriority.medium,
      };
      final taskItem = TaskItem(
        id: task['id'].toString(),
        title: task['title']?.toString() ?? '',
        description: task['description']?.toString() ?? '',
        status: currentStatus,
        priority: priority,
        dueAt: DateTime.tryParse(task['due_at']?.toString() ?? ''),
        assignedToUid: task['assigned_to_uid']?.toString(),
        createdByUid: task['created_by_uid']?.toString(),
        projectId: widget.project['id']?.toString(),
        startAt: DateTime.tryParse(task['start_at']?.toString() ?? ''),
        updatedAt: DateTime.tryParse(task['updated_at']?.toString() ?? '')?.toUtc(),
      );
      await ref.read(tasksActionsProvider).changeStatus(
        taskItem,
        nextStatus,
      );
      if (!mounted) return;
      final queued = await ref.read(offlineTaskStatusQueueProvider.future);
      final taskId = task['id'].toString();
      final pendingForTask = queued.any((operation) =>
          operation.taskId == taskId &&
          operation.state == 'pending' &&
          operation.newStatus == status);
      final conflictForTask = queued.any((operation) =>
          operation.taskId == taskId && operation.state == 'conflict');
      _refresh();
      if (mounted) {
        final message = pendingForTask
            ? 'تم حفظ تغيير الحالة في قائمة المزامنة المشفرة، وسيتم إرساله عند عودة الاتصال.'
            : conflictForTask
                ? 'تم رصد تعارض في تحديث المهمة. راجع قائمة مزامنة المهام لحلّه.'
                : 'تم تحديث حالة المهمة بنجاح.';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(codexText(context, message))),
        );
      }
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر تحديث حالة المهمة. تحقق من المتطلبات والصلاحيات وحاول مرة أخرى.'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final policy = ref.watch(accessPolicyProvider).valueOrNull;
    final currentUid = ref.watch(supabaseClientProvider)?.auth.currentUser?.id;
    final canCreateProjectTask = policy?.allows(CodexPermission.manageTasks) == true;
    final canManageTeamTasks =
        policy?.allows(CodexPermission.manageTeamTasks) == true;
    final projectStatus = widget.project['status']?.toString() ?? 'planned';
    final tasks = _future;
    return Directionality(
      textDirection: Directionality.of(context),
      child: SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .88,
          child: FutureBuilder<_WorkspaceData>(
            future: tasks,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                final theme = Theme.of(context);
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 400),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.cloud_off_outlined,
                            size: 38, color: theme.colorScheme.error),
                        const SizedBox(height: 10),
                        Text(
                          codexText(context, 'تعذر تحميل تفاصيل المشروع'),
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          codexText(context, 'تحقق من الاتصال والصلاحيات ثم حاول مرة أخرى.'),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: _refresh,
                          icon: const Icon(Icons.refresh_rounded),
                          label: Text(codexText(context, 'إعادة المحاولة')),
                        ),
                      ]),
                    ),
                  ),
                );
              }
              final data = snapshot.data!;
              final items = data.tasks;
              final done = items.where((t) => t['status'] == 'done').length;
              final progress = items.isEmpty ? 0.0 : done / items.length;
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 4, 18, 14),
                  child: Row(children: [
                    Expanded(child: Text(widget.project['name']?.toString() ?? codexText(context, 'المشروع'), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900))),
                    IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh)),
                    if (widget.canManage) IconButton(onPressed: _changeProject, icon: const Icon(Icons.edit_outlined)),
                  ]),
                ),
                Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(18, 0, 18, 24), children: [
                  Text(widget.project['description']?.toString() ?? codexText(context, 'لا يوجد وصف للمشروع')),
                  const SizedBox(height: 10),
                  Align(alignment: AlignmentDirectional.centerStart, child: FilledButton.tonalIcon(
                    onPressed: () => context.push('/projects/${widget.project['id']}/lifecycle'),
                    icon: const Icon(Icons.alt_route_rounded),
                    label: Text(codexText(context, 'مراحل التنفيذ و QA والعيوب والنشر')),
                  )),
                  const SizedBox(height: 12),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    _Tag(widget.statuses[projectStatus] ?? projectStatus),
                    _Tag(codexText(context, 'الأولوية: ${widget.priorities[widget.project['priority']] ?? 'متوسط'}')),
                    if (widget.project['due_date'] != null) _Tag(codexText(context, 'التسليم: ${widget.project['due_date']}')),
                  ]),
                  const SizedBox(height: 18),
                  Row(children: [
                    Expanded(child: Text(codexText(context, 'تقدم المهام'), style: const TextStyle(fontWeight: FontWeight.w900))),
                    Text('${(progress * 100).round()}% • $done ${codexText(context, 'من')} ${items.length}'), 
                  ]),
                  const SizedBox(height: 8),
                  ClipRRect(borderRadius: BorderRadius.circular(10), child: LinearProgressIndicator(value: progress, minHeight: 9)),
                  if (data.phases.isNotEmpty ||
                      data.dependencies.isNotEmpty ||
                      widget.project['start_date'] != null ||
                      widget.project['due_date'] != null ||
                      items.any((task) => task['due_at'] != null)) ...[
                    const SizedBox(height: 20),
                    _ProjectTimeline(
                      project: widget.project,
                      phases: data.phases,
                      tasks: items,
                      dependencies: data.dependencies,
                      canManageDependencies:
                          policy?.allows(CodexPermission.manageTasks) == true,
                      canManageTeamTasks:
                          policy?.allows(CodexPermission.manageTeamTasks) == true,
                      currentUid:
                          ref.read(supabaseClientProvider)?.auth.currentUser?.id,
                      onRemoveDependency: (dependency) =>
                          _removeTaskDependency(dependency, data),
                    ),
                  ],
                  const SizedBox(height: 20),
                  Row(children: [
                    Expanded(child: Text(codexText(context, 'فريق المشروع'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16))),
                    if (widget.canManage && policy?.allows(CodexPermission.viewTeam) == true) ...[
                      TextButton.icon(onPressed: () => _addMember(data), icon: const Icon(Icons.person_add_alt_1), label: Text(codexText(context, 'إضافة عضو'))),
                      TextButton.icon(onPressed: () => _manageContributions(data), icon: const Icon(Icons.percent_rounded), label: Text(codexText(context, 'نِسب المساهمة'))),
                    ],
                  ]),
                  if (data.members.isEmpty)
                    Text(codexText(context, 'لم يتم تعيين أعضاء إضافيين للمشروع.')),
                  Wrap(spacing: 7, runSpacing: 7, children: [
                    for (final member in data.members)
                      Chip(
                        avatar: const Icon(Icons.person_outline, size: 17),
                        label: Text(() {
                          final employeeUid = member['employee_uid']?.toString();
                          final matches = data.contributions.where((item) => item['employee_uid'] == employeeUid);
                          final percent = matches.isEmpty ? null : matches.first['contribution_percent'];
                          final name = _employeeName(data, employeeUid);
                          return percent == null ? name : name + ' • ' + percent.toString() + '%';
                        }()),
                      ),
                  ]),
                  const SizedBox(height: 18),
                  Row(children: [
                    Expanded(child: Text(codexText(context, 'مهام المشروع'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16))),
                    if (canCreateProjectTask &&
                        (canManageTeamTasks ||
                            widget.project['owner_uid']?.toString() == currentUid ||
                            data.members.any((member) => member['employee_uid']?.toString() == currentUid)))
                      FilledButton.tonalIcon(onPressed: () => _addTask(data), icon: const Icon(Icons.add, size: 17), label: Text(codexText(context, 'مهمة'))),
                  ]),
                  const SizedBox(height: 8),
                  if (items.isEmpty)
                    Padding(padding: const EdgeInsets.symmetric(vertical: 24), child: Center(child: Text(codexText(context, 'لا توجد مهام مرتبطة بالمشروع')))),
                  for (final task in items)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          ListTile(
                            title: Text(task['title']?.toString() ?? codexText(context, 'مهمة')),
                            subtitle: Text('${_employeeName(data, task['assigned_to_uid']?.toString())} • ${task['due_at']?.toString().substring(0, 10) ?? codexText(context, 'بدون موعد')}'),
                            trailing: (policy?.allows(CodexPermission.manageTasks) == true &&
                                    (canManageTeamTasks || task['assigned_to_uid']?.toString() == currentUid))
                                ? PopupMenuButton<String>(
                              tooltip: codexText(context, 'حالة المهمة'),
                              onSelected: (value) => _changeTaskStatus(task, value),
                              itemBuilder: (_) => [
                                PopupMenuItem(value: 'todo', child: Text(codexText(context, 'لم تبدأ'))),
                                PopupMenuItem(value: 'in_progress', child: Text(codexText(context, 'قيد التنفيذ'))),
                                PopupMenuItem(value: 'blocked', child: Text(codexText(context, 'متوقفة'))),
                                PopupMenuItem(value: 'done', child: Text(codexText(context, 'مكتملة'))),
                              ],
                              child: Chip(label: Text(switch (task['status']) {
                                'in_progress' => codexText(context, 'قيد التنفيذ'),
                                'blocked' => codexText(context, 'متوقفة'),
                                'done' => codexText(context, 'مكتملة'),
                                'cancelled' => codexText(context, 'ملغاة'),
                                _ => codexText(context, 'لم تبدأ'),
                              })),
                            )
                                : Chip(label: Text(switch (task['status']) {
                                    'in_progress' => codexText(context, 'قيد التنفيذ'),
                                    'blocked' => codexText(context, 'متوقفة'),
                                    'done' => codexText(context, 'مكتملة'),
                                    'cancelled' => codexText(context, 'ملغاة'),
                                    _ => codexText(context, 'لم تبدأ'),
                                  })),
                          ),
                          for (final dependency in data.dependencies.where((item) => item['task_id']?.toString() == task['id']?.toString()))
                            Padding(
                              padding: const EdgeInsetsDirectional.only(start: 14, bottom: 5),
                              child: Row(children: [
                                const Icon(Icons.link, size: 15),
                                const SizedBox(width: 5),
                                Expanded(child: Text(codexText(context, 'تعتمد على: ${items.firstWhere((item) => item['id']?.toString() == dependency['depends_on_task_id']?.toString(), orElse: () => {'title': 'مهمة أخرى'})['title']}'), style: const TextStyle(fontSize: 11))),
                              ]),
                            ),
                          if (policy?.allows(CodexPermission.manageTasks) == true &&
                              (canManageTeamTasks || task['assigned_to_uid']?.toString() == currentUid))
                            Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: TextButton.icon(
                                onPressed: () => _addTaskDependency(task, data),
                                icon: const Icon(Icons.add_link, size: 16),
                                label: Text(codexText(context, 'إضافة مهمة تعتمد عليها')),
                              ),
                            ),
                        ]),
                      ),
                    ),
                ])),
              ]);
            },
          ),
        ),
      ),
    );
  }
}

class _WorkspaceData {
  const _WorkspaceData(this.tasks, this.members, this.employees, this.phases, this.contributions, this.dependencies);
  final List<Map<String, dynamic>> tasks;
  final List<Map<String, dynamic>> members;
  final List<Map<String, dynamic>> employees;
  final List<Map<String, dynamic>> phases;
  final List<Map<String, dynamic>> contributions;
  final List<Map<String, dynamic>> dependencies;
}


class _ProjectTimeline extends StatelessWidget {
  const _ProjectTimeline({
    required this.project,
    required this.phases,
    required this.tasks,
    required this.dependencies,
    required this.canManageDependencies,
    required this.canManageTeamTasks,
    required this.currentUid,
    required this.onRemoveDependency,
  });

  final Map<String, dynamic> project;
  final List<Map<String, dynamic>> phases;
  final List<Map<String, dynamic>> tasks;
  final List<Map<String, dynamic>> dependencies;
  final bool canManageDependencies;
  final bool canManageTeamTasks;
  final String? currentUid;
  final ValueChanged<Map<String, dynamic>> onRemoveDependency;

  bool _canRemoveDependency(Map<String, dynamic> dependency) {
    if (!canManageDependencies) return false;
    if (canManageTeamTasks) return true;
    for (final task in tasks) {
      if (task['id']?.toString() == dependency['task_id']?.toString()) {
        return task['assigned_to_uid']?.toString() == currentUid ||
            task['created_by_uid']?.toString() == currentUid;
      }
    }
    return false;
  }

  DateTime? _date(dynamic value) =>
      value == null ? null : DateTime.tryParse(value.toString());

  String _dependencyTypeLabel(BuildContext context, dynamic value) =>
      codexText(context, switch (value?.toString()) {
        'start_to_start' => 'بدء إلى بدء (SS)',
        'finish_to_finish' => 'انتهاء إلى انتهاء (FF)',
        'start_to_finish' => 'بدء إلى انتهاء (SF)',
        _ => 'انتهاء إلى بدء (FS)',
      });

  String _taskTitle(BuildContext context, dynamic taskId, String fallback) {
    for (final task in tasks) {
      if (task['id']?.toString() == taskId?.toString()) {
        return codexText(context, task['title']?.toString() ?? fallback);
      }
    }
    return codexText(context, fallback);
  }

  @override
  Widget build(BuildContext context) {
    final dates = <DateTime>[];
    void addDate(dynamic value) {
      final parsed = _date(value);
      if (parsed != null) dates.add(parsed);
    }

    addDate(project['start_date']);
    addDate(project['due_date']);
    for (final phase in phases) {
      addDate(phase['start_date']);
      addDate(phase['due_date']);
    }
    for (final task in tasks) {
      addDate(task['start_at']);
      addDate(task['due_at']);
    }

    if (dates.isEmpty && dependencies.isEmpty) {
      return Card(
        child: Padding(
          padding: EdgeInsets.all(14),
          child: Text(codexText(context, 'لم يتم تحديد تواريخ أو روابط اعتماد للجدول الزمني بعد.')),
        ),
      );
    }

    var rangeStart = dates.isEmpty ? DateTime.now() : dates.first;
    var rangeEnd = rangeStart;
    for (final date in dates.skip(1)) {
      if (date.isBefore(rangeStart)) rangeStart = date;
      if (date.isAfter(rangeEnd)) rangeEnd = date;
    }
    if (!rangeEnd.isAfter(rangeStart)) {
      rangeEnd = rangeStart.add(const Duration(days: 1));
    }
    final totalDays = rangeEnd.difference(rangeStart).inDays.toDouble().clamp(1.0, double.infinity).toDouble();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(codexText(context, 'الجدول الزمني للمشروع'), style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
            const SizedBox(height: 4),
            Text(
              codexText(context, 'المراحل والمهام تظهر كنطاقات زمنية، وروابط الاعتماد توضح المهام التي يجب إكمالها أولًا.'),
              style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            if (dates.isNotEmpty) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(rangeStart.toString().substring(0, 10), style: const TextStyle(fontSize: 10)),
                  Text(rangeEnd.toString().substring(0, 10), style: const TextStyle(fontSize: 10)),
                ],
              ),
              const SizedBox(height: 10),
            ],
            if (project['start_date'] != null && project['due_date'] != null)
              _TimelineRangeRow(
                title: codexText(context, 'المشروع'),
                start: project['start_date'],
                end: project['due_date'],
                rangeStart: rangeStart,
                totalDays: totalDays,
                color: Theme.of(context).colorScheme.primary,
              ),
            for (final phase in phases)
              _TimelineRangeRow(
                title: phase['name']?.toString() ?? codexText(context, 'مرحلة'),
                start: phase['start_date'],
                end: phase['due_date'],
                rangeStart: rangeStart,
                totalDays: totalDays,
                color: phase['status'] == 'completed'
                    ? Colors.green
                    : phase['status'] == 'blocked'
                        ? Colors.orange
                        : Theme.of(context).colorScheme.secondary,
              ),
            if (phases.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(codexText(context, 'لا توجد مراحل متاحة للعرض لهذا الحساب.')),
              ),
            if (tasks.any((task) => task['due_at'] != null || task['start_at'] != null)) ...[
              const Divider(height: 22),
              Text(codexText(context, 'جدول المهام'), style: TextStyle(fontWeight: FontWeight.w800)),
              for (final task in tasks.where((task) => task['due_at'] != null || task['start_at'] != null))
                _TimelineRangeRow(
                  title: task['title']?.toString() ?? codexText(context, 'مهمة'),
                  start: task['start_at'] ?? task['due_at'],
                  end: task['due_at'] ?? task['start_at'],
                  rangeStart: rangeStart,
                  totalDays: totalDays,
                  color: task['status'] == 'done' ? Colors.green : Theme.of(context).colorScheme.tertiary,
                ),
            ],
            if (dependencies.isNotEmpty) ...[
              const Divider(height: 22),
              Text(codexText(context, 'اعتماد المهام'), style: TextStyle(fontWeight: FontWeight.w800)),
              for (final dependency in dependencies)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(children: [
                    const Icon(Icons.account_tree_outlined, size: 15),
                    const SizedBox(width: 6),
                    Expanded(child: Text(
                      "${_taskTitle(context, dependency['task_id'], 'مهمة')} تعتمد على ${_taskTitle(context, dependency['depends_on_task_id'], 'مهمة أخرى')} • ${_dependencyTypeLabel(context, dependency['dependency_type'])} • ${(dependency['lag_minutes'] as num?)?.toInt() ?? 0} ${codexText(context, 'دقيقة')}",
                      style: const TextStyle(fontSize: 11),
                    )),
                    if (_canRemoveDependency(dependency))
                      IconButton(
                        tooltip: codexText(context, 'إزالة الاعتماد'),
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.link_off_rounded, size: 17),
                        onPressed: () => onRemoveDependency(dependency),
                      ),
                  ]),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TimelineRangeRow extends StatelessWidget {
  const _TimelineRangeRow({
    required this.title,
    required this.start,
    required this.end,
    required this.rangeStart,
    required this.totalDays,
    required this.color,
  });

  final String title;
  final dynamic start;
  final dynamic end;
  final DateTime rangeStart;
  final double totalDays;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final startDate = start == null ? null : DateTime.tryParse(start.toString());
    final endDate = end == null ? null : DateTime.tryParse(end.toString());
    if (startDate == null || endDate == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12))),
          Text(codexText(context, 'أضف تاريخ البداية والنهاية لعرض الجدول الزمني'), style: TextStyle(fontSize: 10, color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ]),
      );
    }
    final left = (startDate.difference(rangeStart).inDays / totalDays).clamp(0.0, 0.985).toDouble();
    final right = (endDate.difference(rangeStart).inDays / totalDays).clamp(0.0, 1.0).toDouble();
    final width = (right - left).clamp(0.015, 1.0 - left).toDouble();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
          const SizedBox(height: 5),
          SizedBox(
            height: 12,
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: LayoutBuilder(builder: (context, constraints) => Stack(
                children: [
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  Positioned(
                    left: constraints.maxWidth * left,
                    width: (constraints.maxWidth * width).clamp(5.0, constraints.maxWidth).toDouble(),
                    top: 0,
                    bottom: 0,
                    child: DecoratedBox(
                      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ],
              )),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProjectFormDialog extends StatefulWidget {
  const _ProjectFormDialog({this.existing});
  final Map<String, dynamic>? existing;
  @override
  State<_ProjectFormDialog> createState() => _ProjectFormDialogState();
}

class _ProjectFormDialogState extends State<_ProjectFormDialog> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _description;
  late String _status;
  late String _priority;
  DateTime? _start;
  DateTime? _due;

  @override
  void initState() {
    super.initState();
    final p = widget.existing;
    _name = TextEditingController(text: p?['name']?.toString() ?? '');
    _description = TextEditingController(text: p?['description']?.toString() ?? '');
    _status = p?['status']?.toString() ?? 'planned';
    _priority = p?['priority']?.toString() ?? 'medium';
    _start = DateTime.tryParse(p?['start_date']?.toString() ?? '');
    _due = DateTime.tryParse(p?['due_date']?.toString() ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<DateTime?> _pick(DateTime? value) => showDatePicker(
    context: context,
    firstDate: DateTime(2020),
    lastDate: DateTime(2100),
    initialDate: value ?? DateTime.now(),
  );

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: Directionality.of(context),
    child: AlertDialog(
      title: Text(codexText(context, widget.existing == null ? 'مشروع جديد' : 'تعديل المشروع')),
      content: SizedBox(
        width: MediaQuery.sizeOf(context).width < 540 ? MediaQuery.sizeOf(context).width * .78 : 440,
        child: SingleChildScrollView(child: Form(
          key: _form,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(
              controller: _name,
              decoration: InputDecoration(labelText: codexText(context, 'اسم المشروع')),
              validator: (v) => v == null || v.trim().isEmpty ? codexText(context, 'اسم المشروع مطلوب') : null,
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _description,
              minLines: 2,
              maxLines: 4,
              decoration: InputDecoration(labelText: codexText(context, 'وصف ونطاق المشروع')),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              value: _status,
              decoration: InputDecoration(labelText: codexText(context, 'حالة المشروع')),
              items: [
                DropdownMenuItem(value: 'planned', child: Text(codexText(context, 'مخطط'))),
                DropdownMenuItem(value: 'active', child: Text(codexText(context, 'قيد التنفيذ'))),
                DropdownMenuItem(value: 'on_hold', child: Text(codexText(context, 'متوقف مؤقتًا'))),
                DropdownMenuItem(value: 'completed', child: Text(codexText(context, 'مكتمل'))),
                DropdownMenuItem(value: 'cancelled', child: Text(codexText(context, 'ملغي'))),
              ],
              onChanged: (v) => setState(() => _status = v ?? 'planned'),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              value: _priority,
              decoration: InputDecoration(labelText: codexText(context, 'الأولوية')),
              items: [
                DropdownMenuItem(value: 'low', child: Text(codexText(context, 'منخفض'))),
                DropdownMenuItem(value: 'medium', child: Text(codexText(context, 'متوسط'))),
                DropdownMenuItem(value: 'high', child: Text(codexText(context, 'مرتفع'))),
                DropdownMenuItem(value: 'urgent', child: Text(codexText(context, 'عاجل'))),
              ],
              onChanged: (v) => setState(() => _priority = v ?? 'medium'),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () async { final value = await _pick(_start); if (value != null) setState(() => _start = value); },
              icon: const Icon(Icons.calendar_today),
              label: Text(codexText(context, _start == null ? 'تاريخ البداية' : 'البداية: ${_date(_start!)}')),
            ),
            OutlinedButton.icon(
              onPressed: () async {
                final value = await _pick(_due);
                if (value != null) setState(() => _due = value);
              },
              icon: const Icon(Icons.event),
              label: Text(codexText(context, _due == null ? 'موعد التسليم' : 'التسليم: ${_date(_due!)}')),
            ),
          ]),
        )),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(codexText(context, 'إلغاء'))),
        FilledButton(
          onPressed: () {
            if (!_form.currentState!.validate()) return;
            if (_start != null && _due != null && _due!.isBefore(_start!)) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'موعد التسليم يجب أن يكون بعد البداية'))));
              return;
            }
            Navigator.pop(context, {
              'name': _name.text.trim(),
              'description': _description.text.trim().isEmpty ? null : _description.text.trim(),
              'status': _status,
              'priority': _priority,
              'start_date': _start == null ? null : _dateIso(_start!),
              'due_date': _due == null ? null : _dateIso(_due!),
            });
          },
          child: Text(codexText(context, widget.existing == null ? 'إنشاء' : 'حفظ التعديلات')),
        ),
      ],
    ),
  );
}

class _ProjectTaskDialog extends StatefulWidget {
  const _ProjectTaskDialog({required this.employees, required this.currentUid});
  final List<Map<String, dynamic>> employees;
  final String currentUid;
  @override
  State<_ProjectTaskDialog> createState() => _ProjectTaskDialogState();
}

class _ProjectTaskDialogState extends State<_ProjectTaskDialog> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();
  String _priority = 'medium';
  String? _assigned;
  DateTime? _start;
  DateTime? _due;

  List<Map<String, dynamic>> get _employeeOptions {
    final byUid = <String, Map<String, dynamic>>{};
    for (final employee in widget.employees) {
      final uid = employee['firebase_uid']?.toString();
      if (uid != null && uid.isNotEmpty) {
        byUid.putIfAbsent(uid, () => employee);
      }
    }
    byUid.putIfAbsent(widget.currentUid, () => {
      'firebase_uid': widget.currentUid,
      'full_name': 'أنا',
    });
    return byUid.values.toList();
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
      title: Text(codexText(context, 'إضافة مهمة للمشروع')),
      content: SizedBox(
        width: MediaQuery.sizeOf(context).width < 540 ? MediaQuery.sizeOf(context).width * .78 : 420,
        child: SingleChildScrollView(child: Form(
          key: _form,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(controller: _title, decoration: InputDecoration(labelText: codexText(context, 'عنوان المهمة')), validator: (v) => v == null || v.trim().isEmpty ? codexText(context, 'عنوان المهمة مطلوب') : null),
            const SizedBox(height: 10),
            TextField(controller: _description, minLines: 2, maxLines: 3, decoration: InputDecoration(labelText: codexText(context, 'الوصف'))),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              value: _assigned ?? widget.currentUid,
              isExpanded: true,
              decoration: InputDecoration(labelText: codexText(context, 'المسؤول')),
              items: _employeeOptions.map((e) => DropdownMenuItem(
                value: e['firebase_uid']!.toString(),
                child: Text(e['full_name']?.toString() ?? e['username']?.toString() ?? codexText(context, 'عضو')), 
              )).toList(),
              onChanged: (v) => setState(() => _assigned = v),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              value: _priority,
              decoration: InputDecoration(labelText: codexText(context, 'الأولوية')),
              items: [
                DropdownMenuItem(value: 'low', child: Text(codexText(context, 'منخفض'))),
                DropdownMenuItem(value: 'medium', child: Text(codexText(context, 'متوسط'))),
                DropdownMenuItem(value: 'high', child: Text(codexText(context, 'مرتفع'))),
                DropdownMenuItem(value: 'urgent', child: Text(codexText(context, 'عاجل'))),
              ],
              onChanged: (v) => setState(() => _priority = v ?? 'medium'),
            ),
            OutlinedButton.icon(
              onPressed: () async {
                final value = await showDatePicker(context: context, firstDate: DateTime.now().subtract(const Duration(days: 1)), lastDate: DateTime(2100), initialDate: _start ?? DateTime.now());
                if (value != null) setState(() => _start = value);
              },
              icon: const Icon(Icons.play_circle_outline),
              label: Text(codexText(context, _start == null ? 'تاريخ بداية المهمة (اختياري)' : 'البداية: ${_date(_start!)}')),
            ),
            OutlinedButton.icon(
              onPressed: () async {
                final value = await showDatePicker(context: context, firstDate: DateTime.now().subtract(const Duration(days: 1)), lastDate: DateTime(2100), initialDate: _due ?? DateTime.now().add(const Duration(days: 1)));
                if (value != null) setState(() => _due = value);
              },
              icon: const Icon(Icons.event),
              label: Text(codexText(context, _due == null ? 'موعد التسليم (اختياري)' : 'التسليم: ${_date(_due!)}')),
            ),
          ]),
        )),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(codexText(context, 'إلغاء'))),
        FilledButton(
          onPressed: () {
            if (!_form.currentState!.validate()) return;
            Navigator.pop(context, {
              'title': _title.text.trim(),
              'description': _description.text.trim().isEmpty ? null : _description.text.trim(),
              'status': 'todo',
              'priority': _priority,
              'assigned_to_uid': _assigned ?? widget.currentUid,
              'start_at': _start?.toUtc().toIso8601String(),
              'due_at': _due?.toUtc().toIso8601String(),
            });
          },
          child: Text(codexText(context, 'إضافة المهمة')),
        ),
      ],
    ),
  );
}

class _ProjectsHero extends StatelessWidget {
  const _ProjectsHero({required this.total, required this.active, required this.overdue});
  final int total, active, overdue;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: theme.colorScheme.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: CodexColors.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 46, height: 46, decoration: BoxDecoration(color: CodexColors.blueTint, borderRadius: BorderRadius.circular(14)), child: const Icon(Icons.account_tree_outlined, color: CodexColors.primary)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(codexText(context, 'مركز العمليات / المشاريع'), style: theme.textTheme.labelSmall?.copyWith(color: CodexColors.primary, fontWeight: FontWeight.w900, letterSpacing: .5)),
            const SizedBox(height: 4),
            Text(codexText(context, 'مساحة إدارة المشاريع'), style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
          ])),
        ]),
        const SizedBox(height: 9),
        Text(codexText(context, 'تابع تقدم التنفيذ، مواعيد التسليم، المسؤوليات، والمهام المرتبطة بكل مشروع من لوحة تشغيل واحدة.'), style: theme.textTheme.bodyMedium?.copyWith(color: CodexColors.secondary, height: 1.5)),
        const SizedBox(height: 14),
        LayoutBuilder(builder: (context, constraints) {
          final columns = constraints.maxWidth < 420 ? 2 : 3;
          const gap = 8.0;
          final itemWidth = (constraints.maxWidth - gap * (columns - 1)) / columns;
          final metrics = <Widget>[
            _ProjectMetric(codexText(context, 'كل المشاريع'), total, Icons.folder_copy_outlined),
            _ProjectMetric(codexText(context, 'قيد التنفيذ'), active, Icons.play_circle_outline_rounded),
            _ProjectMetric(codexText(context, 'متأخرة'), overdue, Icons.warning_amber_rounded, danger: overdue > 0),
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
class _ProjectMetric extends StatelessWidget {
  const _ProjectMetric(this.label, this.value, this.icon, {this.danger = false});
  final String label;
  final int value;
  final IconData icon;
  final bool danger;
  @override
  Widget build(BuildContext context) {
    final color = danger ? CodexColors.danger : CodexColors.primary;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: CodexColors.surfaceMuted, borderRadius: BorderRadius.circular(13), border: Border.all(color: CodexColors.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: color, size: 18),
        const SizedBox(height: 7),
        Text('$value', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900, color: danger ? color : null)),
        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
      ]),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.label);
  final String label;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(label, style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 10, fontWeight: FontWeight.w700)),
  );
}

String _date(DateTime value) => '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year}';
String _dateIso(DateTime value) => '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
