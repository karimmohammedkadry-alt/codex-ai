import '../../../core/localization/codex_localization.dart';
import 'package:flutter/material.dart';
import 'dart:math' as math;
import '../../../core/widgets/codex_loading_skeleton.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import '../../tasks/presentation/tasks_providers.dart';

class ProjectLifecyclePage extends ConsumerStatefulWidget {
  const ProjectLifecyclePage({required this.projectId, super.key});
  final String projectId;

  @override
  ConsumerState<ProjectLifecyclePage> createState() => _ProjectLifecyclePageState();
}

class _ProjectLifecyclePageState extends ConsumerState<ProjectLifecyclePage> with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  late Future<_LifecycleData> _future;

  static const _phaseLabels = {
    'planning': 'التخطيط',
    'analysis': 'التحليل',
    'design': 'التصميم',
    'development': 'التطوير',
    'qa': 'اختبار الجودة',
    'bug_fixing': 'إصلاح العيوب',
    'deployment': 'النشر',
    'delivery': 'التسليم',
  };
  static const _phaseStatuses = {'planned': 'مخطط', 'in_progress': 'قيد التنفيذ', 'blocked': 'متوقف', 'completed': 'مكتمل'};
  static const _qaStatuses = {'not_run': 'لم يُختبر', 'passed': 'ناجح', 'failed': 'فشل', 'blocked': 'متعطل'};
  static const _bugStatuses = {'open': 'مفتوح', 'in_progress': 'قيد الإصلاح', 'fixed': 'تم الإصلاح', 'verified': 'تم التحقق', 'closed': 'مغلق'};
  static const _deployStatuses = {'planned': 'مخطط', 'running': 'جارٍ', 'succeeded': 'ناجح', 'failed': 'فشل', 'rolled_back': 'تم التراجع'};

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 5, vsync: this);
    _future = _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<_LifecycleData> _load() async {
    final db = ref.read(supabaseClientProvider);
    if (db == null) throw StateError('قاعدة البيانات غير متصلة');
    final policy = await ref.read(accessPolicyProvider.future);
    Future<List<dynamic>> loadPagedRows({
      required String table,
      required String columns,
      required String orderBy,
      bool ascending = true,
    }) async {
      const pageSize = 500;
      final result = <dynamic>[];
      for (var offset = 0;; offset += pageSize) {
        final page = await db.from(table).select(columns)
            .eq('project_id', widget.projectId)
            .order(orderBy, ascending: ascending)
            .order('id', ascending: true)
            .range(offset, offset + pageSize - 1);
        result.addAll(page);
        if (page.length < pageSize) break;
      }
      return result;
    }

    Future<List<dynamic>> rows(
      CodexPermission viewPermission,
      CodexPermission managePermission,
      Future<List<dynamic>> Function() query,
    ) async {
      if (policy?.allows(viewPermission) != true &&
          policy?.allows(managePermission) != true) return <dynamic>[];
      return query();
    }

    final phases = await rows(CodexPermission.viewPhases, CodexPermission.managePhases,
        () => loadPagedRows(table: 'project_phases', columns: '*', orderBy: 'sort_order'));
    final qa = await rows(CodexPermission.viewQa, CodexPermission.manageQa,
        () => loadPagedRows(table: 'project_qa_cases', columns: '*', orderBy: 'created_at', ascending: false));
    final bugs = await rows(CodexPermission.viewBugs, CodexPermission.manageBugs,
        () => loadPagedRows(table: 'project_bugs', columns: '*', orderBy: 'created_at', ascending: false));
    final deployments = await rows(CodexPermission.viewDeployments, CodexPermission.manageDeployments,
        () => loadPagedRows(table: 'project_deployments', columns: '*', orderBy: 'created_at', ascending: false));
    final tasks = await rows(CodexPermission.viewTasks, CodexPermission.manageTasks,
        () => loadPagedRows(table: 'tasks', columns: 'id,title,status,priority,assigned_to_uid,start_at,due_at,baseline_start_at,baseline_due_at,baseline_captured_at,baseline_captured_by_uid,created_at', orderBy: 'start_at'));
    final taskRows = tasks
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: true);
    // Keep the lifecycle/Gantt view aligned with the encrypted offline task
    // status queue used by the main Tasks and Project workspaces.
    try {
      final queued = await ref.read(offlineTaskStatusQueueProvider.future);
      final pendingStatuses = <String, String>{};
      for (final operation in queued) {
        if (operation.state == 'pending') {
          pendingStatuses[operation.taskId] = operation.newStatus;
        }
      }
      for (final task in taskRows) {
        final pendingStatus = pendingStatuses[task['id']?.toString()];
        if (pendingStatus != null) task['status'] = pendingStatus;
      }
    } catch (_) {
      // Local queue issues must not block the server-backed lifecycle view.
    }

    final taskIds = taskRows.map((row) => row['id']).whereType<String>().toList();
    final dependencies = <dynamic>[];
    const dependencyBatchSize = 200;
    if (policy?.allows(CodexPermission.viewTasks) == true ||
        policy?.allows(CodexPermission.manageTasks) == true) {
      for (var offset = 0; offset < taskIds.length; offset += dependencyBatchSize) {
        final ids = taskIds.skip(offset).take(dependencyBatchSize).toList();
        dependencies.addAll(await db.from('task_dependencies')
            .select('task_id,depends_on_task_id,dependency_type,lag_minutes')
            .inFilter('task_id', ids));
      }
    }
    return _LifecycleData(
      phases.map((e) => Map<String, dynamic>.from(e)).toList(),
      qa.map((e) => Map<String, dynamic>.from(e)).toList(),
      bugs.map((e) => Map<String, dynamic>.from(e)).toList(),
      deployments.map((e) => Map<String, dynamic>.from(e)).toList(),
      taskRows,
      dependencies.map((e) => Map<String, dynamic>.from(e)).toList(),
    );
  }

  void _refresh() {
    if (!mounted) return;
    setState(() => _future = _load());
  }

  Future<void> _editTaskSchedule(Map<String, dynamic> task) async {
    final db = ref.read(supabaseClientProvider);
    final uid = db?.auth.currentUser?.id;
    final policy = await ref.read(accessPolicyProvider.future);
    if (!mounted) return;
    final canEdit = policy?.allows(CodexPermission.manageTasks) == true &&
        (policy?.allows(CodexPermission.manageTeamTasks) == true ||
            task['assigned_to_uid'] == uid);
    if (db == null || uid == null || !canEdit) {
      if (mounted) _notice('لا تملك صلاحية تعديل موعد هذه المهمة.');
      return;
    }

    DateTime? start = DateTime.tryParse(task['start_at']?.toString() ?? '')?.toLocal();
    DateTime? due = DateTime.tryParse(task['due_at']?.toString() ?? '')?.toLocal();
    String? validationError;
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          Future<void> pickDate({required bool isStart}) async {
            final current = isStart ? start : due;
            final picked = await showDatePicker(
              context: dialogContext,
              initialDate: current ?? DateTime.now(),
              firstDate: DateTime(2000),
              lastDate: DateTime(2100),
              helpText: isStart ? 'تاريخ بداية المهمة' : 'تاريخ تسليم المهمة',
            );
            if (picked == null) return;
            setDialogState(() {
              if (isStart) {
                start = DateTime(picked.year, picked.month, picked.day);
              } else {
                due = DateTime(picked.year, picked.month, picked.day);
              }
              validationError = null;
            });
          }

          String dateLabel(DateTime? value) => value == null
              ? 'غير محدد'
              : '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

          return AlertDialog(
            title: Text(codexText(context, 'تعديل الجدول الزمني للمهمة')),
            content: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(codexText(context, 'تاريخ البداية')),
                    subtitle: Text(dateLabel(start)),
                    trailing: Wrap(
                      spacing: 0,
                      children: [
                        IconButton(
                          tooltip: codexText(context, 'اختيار التاريخ'),
                          onPressed: () => pickDate(isStart: true),
                          icon: const Icon(Icons.calendar_month_outlined),
                        ),
                        IconButton(
                          tooltip: codexText(context, 'مسح التاريخ'),
                          onPressed: () => setDialogState(() { start = null; validationError = null; }),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(codexText(context, 'تاريخ التسليم')),
                    subtitle: Text(dateLabel(due)),
                    trailing: Wrap(
                      spacing: 0,
                      children: [
                        IconButton(
                          tooltip: codexText(context, 'اختيار التاريخ'),
                          onPressed: () => pickDate(isStart: false),
                          icon: const Icon(Icons.event_available_outlined),
                        ),
                        IconButton(
                          tooltip: codexText(context, 'مسح التاريخ'),
                          onPressed: () => setDialogState(() { due = null; validationError = null; }),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                  ),
                  if (validationError != null)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(validationError!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                    ),
                  Text(
                    codexText(context, 'يتم حفظ المواعيد كتاريخ محلي للمهمة، من غير تغيير حالة التنفيذ أو وقت البدء الفعلي.'),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(codexText(context, 'إلغاء')),
              ),
              FilledButton(
                onPressed: () {
                  if (start != null && due != null && due!.isBefore(start!)) {
                    setDialogState(() => validationError = codexText(context, 'تاريخ التسليم لازم يكون في نفس يوم البداية أو بعده.'));
                    return;
                  }
                  DateTime? atNoon(DateTime? value) => value == null
                      ? null
                      : DateTime(value.year, value.month, value.day, 12).toUtc();
                  Navigator.pop(dialogContext, {
                    'start_at': atNoon(start)?.toIso8601String(),
                    'due_at': atNoon(due)?.toIso8601String(),
                  });
                },
                child: Text(codexText(context, 'حفظ المواعيد')),
              ),
            ],
          );
        },
      ),
    );
    if (values == null || !mounted) return;
    try {
      final updated = await db.from('tasks').update({
        ...values,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', task['id']).select('id').maybeSingle();
      if (updated == null) {
        throw StateError('Task schedule was not updated.');
      }
      _refresh();
      if (mounted) _notice('تم تحديث مواعيد المهمة.');
    } catch (error) {
      if (mounted) _notice('تعذر تحديث المواعيد. قد تكون الصلاحية غير متاحة أو تغيرت المهمة.');
    }
  }

  Future<void> _captureScheduleBaseline(bool hasBaseline) async {
    final db = ref.read(supabaseClientProvider);
    final policy = await ref.read(accessPolicyProvider.future);
    if (!mounted) return;
    if (db == null ||
        policy?.allows(CodexPermission.manageProjects) != true ||
        policy?.allows(CodexPermission.manageTeamTasks) != true) {
      if (mounted) _notice('لا تملك صلاحية حفظ خط أساس المشروع.');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(codexText(context, hasBaseline ? 'تحديث خط أساس الجدول' : 'حفظ خط أساس المشروع')),
        content: Text(codexText(context, hasBaseline
            ? 'ده هيستبدل خط الأساس الحالي بمواعيد المهام الحالية. التغيير مش قابل للاسترجاع من داخل CODEX.'
            : 'هيتم حفظ مواعيد البداية والتسليم الحالية كمرجع لمقارنة التأخير أو التقدم بعد كده.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(codexText(context, 'إلغاء'))),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(codexText(context, hasBaseline ? 'استبدال خط الأساس' : 'حفظ خط الأساس')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final result = await db.rpc('capture_project_schedule_baseline', params: {
        'p_project_id': widget.projectId,
        'p_replace_existing': hasBaseline,
      });
      final count = result is num ? result.toInt() : int.tryParse(result.toString()) ?? 0;
      _refresh();
      if (mounted) _notice(count == 0
          ? 'مفيش مهام مرتبطة بالمشروع لحفظ خط أساس ليها.'
          : '${codexText(context, 'تم حفظ خط الأساس لـ ')}$count${codexText(context, ' مهمة.')}');
    } catch (_) {
      if (mounted) _notice('تعذر حفظ خط الأساس. راجع صلاحيات إدارة المشروع والمهام.');
    }
  }

  Future<void> _addRecord(int tab, _LifecycleData data) async {
    final db = ref.read(supabaseClientProvider);
    final uid = db?.auth.currentUser?.id;
    final policy = ref.read(accessPolicyProvider).valueOrNull;
    final allowed = switch (tab) {
      0 => policy?.allows(CodexPermission.managePhases) == true,
      1 => false,
      2 => policy?.allows(CodexPermission.manageQa) == true,
      3 => policy?.allows(CodexPermission.createBugs) == true || policy?.allows(CodexPermission.manageBugs) == true,
      4 => policy?.allows(CodexPermission.manageDeployments) == true,
      _ => false,
    };
    if (db == null || uid == null || !allowed) return;
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _LifecycleForm(tab: tab, phases: data.phases),
    );
    if (values == null || !mounted) return;
    final table = ['project_phases', '', 'project_qa_cases', 'project_bugs', 'project_deployments'][tab];
    final payload = <String, dynamic>{...values, 'project_id': widget.projectId};
    if (tab == 3) {
      payload['reported_by_uid'] = uid;
    } else {
      payload['created_by_uid'] = uid;
    }
    try {
      await db.from(table).insert(payload);
      _refresh();
      if (mounted) _notice('تمت الإضافة بنجاح');
    } catch (error) {
      if (mounted) _notice('تعذر حفظ بيانات مرحلة المشروع. تحقق من البيانات والصلاحيات وحاول مرة أخرى.');
    }
  }

  Future<void> _changeStatus(int tab, Map<String, dynamic> row, String status) async {
    final policy = ref.read(accessPolicyProvider).valueOrNull;
    final allowed = switch (tab) {
      0 => policy?.allows(CodexPermission.managePhases) == true,
      1 => false,
      2 => policy?.allows(CodexPermission.manageQa) == true,
      3 => policy?.allows(CodexPermission.manageBugs) == true,
      4 => policy?.allows(CodexPermission.manageDeployments) == true,
      _ => false,
    };
    if (!allowed || row['status'] == status) return;

    String? actualResult;
    if (tab == 2 && status != 'not_run') {
      actualResult = await showDialog<String>(
        context: context,
        builder: (dialogContext) {
          final controller = TextEditingController(
            text: row['actual_result']?.toString() ?? '',
          );
          return AlertDialog(
            title: Text(codexText(context, 'نتيجة الاختبار الفعلية')),
            content: TextField(
              controller: controller,
              autofocus: true,
              minLines: 2,
              maxLines: 5,
              decoration: InputDecoration(
                labelText: codexText(context, 'اكتب ما حدث أثناء الاختبار'),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(codexText(context, 'إلغاء')),
              ),
              FilledButton(
                onPressed: () {
                  final value = controller.text.trim();
                  if (value.isEmpty) return;
                  Navigator.pop(dialogContext, value);
                },
                child: Text(codexText(context, 'حفظ النتيجة')),
              ),
            ],
          );
        },
      );
      if (actualResult == null || !mounted) return;
    }

    final db = ref.read(supabaseClientProvider);
    final uid = db?.auth.currentUser?.id;
    if (db == null || uid == null) return;
    final table = ['project_phases', '', 'project_qa_cases', 'project_bugs', 'project_deployments'][tab];
    final now = DateTime.now().toUtc().toIso8601String();
    final patch = <String, dynamic>{'status': status, 'updated_at': now};
    if (tab == 0) {
      patch['completed_at'] = status == 'completed' ? now : null;
    }
    if (tab == 2) {
      patch['actual_result'] = status == 'not_run' ? null : actualResult;
      patch['tested_at'] = status == 'not_run' ? null : now;
      patch['tested_by_uid'] = status == 'not_run' ? null : uid;
    }
    if (tab == 3) {
      if (status == 'fixed') {
        patch['resolved_at'] = now;
        patch['fixed_by_uid'] = uid;
      } else if (status == 'open' || status == 'in_progress') {
        patch['resolved_at'] = null;
        patch['fixed_by_uid'] = null;
      }
    }
    if (tab == 4 && status == 'succeeded') {
      patch['deployed_at'] = now;
      patch['deployed_by_uid'] = uid;
    }
    try {
      final updated = await db.from(table).update(patch)
          .eq('id', row['id'])
          .select('id')
          .maybeSingle();
      if (updated == null) {
        throw StateError('Project lifecycle record was not updated.');
      }
      _refresh();
    } catch (error) {
      if (mounted) _notice('تعذر تحديث الحالة. تحقق من البيانات والصلاحيات وحاول مرة أخرى.');
    }
  }

  void _notice(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(codexText(context, message))),
    );
  }

  @override
  Widget build(BuildContext context) {
    final policy = ref.watch(accessPolicyProvider).valueOrNull;
    final canManagePhases = policy?.allows(CodexPermission.managePhases) ?? false;
    final canManageQa = policy?.allows(CodexPermission.manageQa) ?? false;
    final canCreateBug = policy?.allows(CodexPermission.createBugs) ?? false;
    final canManageBugs = policy?.allows(CodexPermission.manageBugs) ?? false;
    final canManageDeployments = policy?.allows(CodexPermission.manageDeployments) ?? false;
    final canManageTasks = policy?.allows(CodexPermission.manageTasks) ?? false;
    final canManageTeamTasks = policy?.allows(CodexPermission.manageTeamTasks) ?? false;
    final canManageProjects = policy?.allows(CodexPermission.manageProjects) ?? false;
    final currentUid = ref.watch(supabaseClientProvider)?.auth.currentUser?.id;

    return Directionality(
      textDirection: Directionality.of(context),
      child: Scaffold(
        appBar: AppBar(
          title: Text(codexText(context, 'دورة حياة المشروع')),
          actions: [IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh), tooltip: codexText(context, 'تحديث'))],
          bottom: TabBar(
            controller: _tabs,
            isScrollable: true,
            tabs: [
              Tab(text: codexText(context, 'المراحل'), icon: const Icon(Icons.account_tree_outlined)),
              Tab(text: codexText(context, 'الجدول الزمني'), icon: const Icon(Icons.timeline_rounded)),
              Tab(text: codexText(context, 'اختبارات QA'), icon: const Icon(Icons.fact_check_outlined)),
              Tab(text: codexText(context, 'العيوب'), icon: const Icon(Icons.bug_report_outlined)),
              Tab(text: codexText(context, 'النشر'), icon: const Icon(Icons.rocket_launch_outlined)),
            ],
          ),
        ),
        body: FutureBuilder<_LifecycleData>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) return const CodexLoadingSkeleton();
            if (snapshot.hasError) return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(codexText(context, 'تعذر تحميل دورة حياة المشروع')),
              TextButton(onPressed: _refresh, child: Text(codexText(context, 'إعادة المحاولة'))),
            ]));
            final data = snapshot.data!;
            return Column(
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 14, 16, 6),
                  child: const _ProjectLifecycleHero(),
                ),
                Expanded(
                  child: TabBarView(controller: _tabs, children: [
                    _RecordList(rows: data.phases, empty: 'لم تتم إضافة مراحل بعد', title: (r) => codexText(context, _phaseLabels[r['phase_key']] ?? r['name']?.toString() ?? 'مرحلة'), subtitle: (r) => r['description']?.toString() ?? '—', statusLabels: _phaseStatuses, canChange: canManagePhases, onStatus: (r,s) => _changeStatus(0,r,s)),
                    _ProjectTaskTimeline(
                      tasks: data.tasks,
                      dependencies: data.dependencies,
                      canManageTasks: canManageTasks,
                      canManageTeamTasks: canManageTeamTasks,
                      currentUid: currentUid,
                      onEditSchedule: _editTaskSchedule,
                      canCaptureBaseline: canManageProjects && canManageTeamTasks,
                      hasBaseline: data.tasks.any((task) => task['baseline_captured_at'] != null),
                      onCaptureBaseline: () => _captureScheduleBaseline(
                        data.tasks.any((task) => task['baseline_captured_at'] != null),
                      ),
                    ),
                    _RecordList(rows: data.qa, empty: 'لا توجد حالات اختبار بعد', title: (r) => r['title']?.toString() ?? 'اختبار', subtitle: (r) => '${codexText(context, 'المتوقع')}: ${r['expected_result'] ?? codexText(context, 'غير محدد')} • ${codexText(context, 'الفعلي')}: ${r['actual_result'] ?? codexText(context, 'لم يتم تسجيله')}', statusLabels: _qaStatuses, canChange: canManageQa, onStatus: (r,s) => _changeStatus(2,r,s)),
                    _RecordList(rows: data.bugs, empty: 'لا توجد عيوب مسجلة', title: (r) => r['title']?.toString() ?? 'عيب', subtitle: (r) => '${codexText(context, 'الأولوية')}: ${codexText(context, r['severity']?.toString() ?? 'medium')} • ${r['description'] ?? ''}', statusLabels: _bugStatuses, canChange: canManageBugs, availableStatuses: (r) => switch (r['status']) { 'open' => ['in_progress'], 'in_progress' => ['open', 'fixed'], 'fixed' => ['in_progress', 'verified'], 'verified' => ['fixed', 'closed'], 'closed' => ['open'], _ => <String>[] }, onStatus: (r,s) => _changeStatus(3,r,s)),
                    _RecordList(rows: data.deployments, empty: 'لا توجد عمليات نشر مسجلة', title: (r) => '${r['environment'] == 'production' ? 'Production' : 'Staging'} • ${r['version_label'] ?? codexText(context, 'بدون إصدار')}', subtitle: (r) => r['deployment_url']?.toString() ?? r['notes']?.toString() ?? '—', statusLabels: _deployStatuses, canChange: canManageDeployments, availableStatuses: (r) => switch (r['status']) { 'planned' => ['running'], 'running' => ['succeeded', 'failed'], 'failed' => ['running'], 'succeeded' => ['rolled_back'], _ => <String>[] }, onStatus: (r,s) => _changeStatus(4,r,s)),
                  ]),
                ),
              ],
            );
          },
        ),
        floatingActionButton: FutureBuilder<_LifecycleData>(
          future: _future,
          builder: (context, snapshot) {
            if (!snapshot.hasData) return const SizedBox.shrink();
            return AnimatedBuilder(
              animation: _tabs,
              builder: (context, _) {
                final index = _tabs.index;
                final canAdd = [canManagePhases, false, canManageQa, canCreateBug, canManageDeployments][index];
                final canAddPhase = index != 0 ||
                    _phaseLabels.keys.any((key) => !snapshot.data!.phases.any((phase) => phase['phase_key'] == key));
                if (!canAdd || !canAddPhase) return const SizedBox.shrink();
                return FloatingActionButton.extended(
                  onPressed: () => _addRecord(index, snapshot.data!),
                  icon: const Icon(Icons.add),
                  label: Text(codexText(context, ['مرحلة جديدة','','اختبار جديد','تسجيل عيب','تسجيل نشر'][index])),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _LifecycleData {
  const _LifecycleData(this.phases, this.qa, this.bugs, this.deployments, this.tasks, this.dependencies);
  final List<Map<String, dynamic>> phases;
  final List<Map<String, dynamic>> qa;
  final List<Map<String, dynamic>> bugs;
  final List<Map<String, dynamic>> deployments;
  final List<Map<String, dynamic>> tasks;
  final List<Map<String, dynamic>> dependencies;
}

class _ProjectTaskTimeline extends StatelessWidget {
  const _ProjectTaskTimeline({
    required this.tasks,
    required this.dependencies,
    required this.canManageTasks,
    required this.canManageTeamTasks,
    required this.currentUid,
    required this.onEditSchedule,
    required this.canCaptureBaseline,
    required this.hasBaseline,
    required this.onCaptureBaseline,
  });
  final List<Map<String, dynamic>> tasks;
  final List<Map<String, dynamic>> dependencies;
  final bool canManageTasks;
  final bool canManageTeamTasks;
  final String? currentUid;
  final ValueChanged<Map<String, dynamic>> onEditSchedule;
  final bool canCaptureBaseline;
  final bool hasBaseline;
  final VoidCallback onCaptureBaseline;

  bool _canEdit(Map<String, dynamic> task) => canManageTasks &&
      (canManageTeamTasks || task['assigned_to_uid'] == currentUid);

  static const double _rowHeight = 78;

  @override
  Widget build(BuildContext context) {
    if (tasks.isEmpty) {
      return Center(child: Text(codexText(context, 'لا توجد مهام مرتبطة بهذا المشروع حتى الآن.')));
    }

    final titles = <String, String>{
      for (final task in tasks)
        task['id'] as String: task['title']?.toString() ?? 'مهمة',
    };
    // Do not invent dates from created_at or DateTime.now: missing schedule
    // data must remain visible as missing, not look like a real project plan.
    final schedules = tasks.map((task) {
      final start = DateTime.tryParse(task['start_at']?.toString() ?? '');
      final due = DateTime.tryParse(task['due_at']?.toString() ?? '');
      final first = start ?? due;
      final last = due ?? start;
      if (first != null && last != null && last.isBefore(first)) {
        return (first, first);
      }
      return (first, last);
    }).toList();
    final baselineSchedules = tasks.map((task) {
      final start = DateTime.tryParse(task['baseline_start_at']?.toString() ?? '');
      final due = DateTime.tryParse(task['baseline_due_at']?.toString() ?? '');
      final first = start ?? due;
      final last = due ?? start;
      if (first != null && last != null && last.isBefore(first)) return (first, first);
      return (first, last);
    }).toList();
    final dated = [...schedules, ...baselineSchedules]
        .where((range) => range.$1 != null && range.$2 != null).toList();

    if (dated.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'لا توجد تواريخ بداية أو تسليم محددة للمهام. أضف التواريخ من صفحة المهام لعرض الجدول الزمني.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 14),
          if (canCaptureBaseline)
            Align(
              alignment: AlignmentDirectional.center,
              child: OutlinedButton.icon(
                onPressed: onCaptureBaseline,
                icon: const Icon(Icons.flag_outlined),
                label: Text(codexText(context, hasBaseline ? 'تحديث خط الأساس' : 'حفظ خط الأساس')),
              ),
            ),
          for (final task in tasks)
            ListTile(
              title: Text(task['title']?.toString() ?? codexText(context, 'مهمة')),
              subtitle: Text('${codexText(context, 'الحالة')}: ${codexText(context, task['status']?.toString() ?? 'todo')} • ${codexText(context, 'بدون تواريخ')}'),
              trailing: _canEdit(task)
                  ? IconButton(
                      tooltip: codexText(context, 'تحديد مواعيد المهمة'),
                      onPressed: () => onEditSchedule(task),
                      icon: const Icon(Icons.edit_calendar_outlined),
                    )
                  : null,
            ),
        ],
      );
    }

    final minDate = dated.map((range) => range.$1!).reduce(
      (a, b) => a.isBefore(b) ? a : b,
    );
    final maxDateRaw = dated.map((range) => range.$2!).reduce(
      (a, b) => a.isAfter(b) ? a : b,
    );
    final maxDate = maxDateRaw.isAfter(minDate)
        ? maxDateRaw
        : minDate.add(const Duration(days: 1));
    final spanSeconds = maxDate.difference(minDate).inSeconds.toDouble();
    final chartWidth = math.max(
      760.0,
      MediaQuery.sizeOf(context).width - 40,
    ).toDouble();

    final rowIndexes = <String, int>{
      for (var i = 0; i < tasks.length; i++) tasks[i]['id'] as String: i,
    };
    final barLefts = <double>[];
    final barWidths = <double>[];
    for (final range in schedules) {
      final start = range.$1;
      final end = range.$2;
      if (start == null || end == null) {
        barLefts.add(0);
        barWidths.add(0);
        continue;
      }
      final startRatio = start.difference(minDate).inSeconds / spanSeconds;
      final endRatio = end.difference(minDate).inSeconds / spanSeconds;
      final width = ((endRatio - startRatio) * chartWidth)
          .clamp(0.0, chartWidth)
          .toDouble();
      final visibleWidth = width < 1 ? 6.0 : width.clamp(6.0, chartWidth).toDouble();
      final left = (startRatio * chartWidth)
          .clamp(0.0, math.max(0.0, chartWidth - visibleWidth))
          .toDouble();
      barLefts.add(left);
      barWidths.add(visibleWidth);
    }
    final baselineLefts = <double>[];
    final baselineWidths = <double>[];
    for (final range in baselineSchedules) {
      final start = range.$1;
      final end = range.$2;
      if (start == null || end == null) {
        baselineLefts.add(0);
        baselineWidths.add(0);
        continue;
      }
      final startRatio = start.difference(minDate).inSeconds / spanSeconds;
      final endRatio = end.difference(minDate).inSeconds / spanSeconds;
      final width = ((endRatio - startRatio) * chartWidth).clamp(0.0, chartWidth).toDouble();
      final visibleWidth = width < 1 ? 6.0 : width.clamp(6.0, chartWidth).toDouble();
      final left = (startRatio * chartWidth)
          .clamp(0.0, math.max(0.0, chartWidth - visibleWidth))
          .toDouble();
      baselineLefts.add(left);
      baselineWidths.add(visibleWidth);
    }

    final edges = <(int, int)>[];
    for (final dependency in dependencies) {
      final from = rowIndexes[dependency['depends_on_task_id']?.toString()];
      final to = rowIndexes[dependency['task_id']?.toString()];
      if (from != null && to != null &&
          schedules[from].$1 != null && schedules[to].$1 != null) {
        edges.add((from, to));
      }
    }

    final chartHeight = tasks.length * _rowHeight;
    final criticalTaskIds = _criticalPathTaskIds(tasks, dependencies);
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
          child: Row(
            children: [
              Expanded(child: Text(
                'الجدول الزمني واعتماد المهام',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900),
              )),
              if (canCaptureBaseline)
                OutlinedButton.icon(
                  onPressed: onCaptureBaseline,
                  icon: const Icon(Icons.flag_outlined, size: 17),
                  label: Text(codexText(context, hasBaseline ? 'تحديث الخط الأساسي' : 'حفظ خط الأساس')),
                ),
            ],
          ),
        ),
        Text(
          '${_timelineDate(minDate)}  —  ${_timelineDate(maxDate)}',
          style: Theme.of(context).textTheme.bodySmall,
          textAlign: TextAlign.center,
        ),
        if (criticalTaskIds.isNotEmpty)
          Padding(
            padding: const EdgeInsetsDirectional.only(bottom: 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Chip(
                  avatar: const Icon(Icons.route_rounded, size: 16),
                  label: Text(codexText(context, 'المسار الحرج التقديري')),
                ),
                Text(
                  '${criticalTaskIds.length} ${codexText(context, 'مهمة على المسار الحرج')}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        const SizedBox(height: 8),
        SizedBox(
          width: chartWidth,
          child: Row(
            children: List.generate(5, (index) {
              final date = minDate.add(Duration(
                seconds: (maxDate.difference(minDate).inSeconds * index / 4).round(),
              ));
              return Expanded(
                child: Text(
                  _timelineDate(date),
                  textAlign: index == 0
                      ? TextAlign.start
                      : index == 4
                          ? TextAlign.end
                          : TextAlign.center,
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              );
            }),
          ),
        ),
        const SizedBox(height: 4),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: chartWidth,
            height: chartHeight,
            child: Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _TimelineDependencyPainter(
                      barLefts: barLefts,
                      barWidths: barWidths,
                      edges: edges,
                      rowHeight: _rowHeight,
                      gridColor: Theme.of(context).colorScheme.outlineVariant,
                      lineColor: Theme.of(context).colorScheme.tertiary,
                    ),
                  ),
                ),
                for (var i = 0; i < tasks.length; i++)
                  Positioned(
                    left: 0,
                    top: i * _rowHeight,
                    width: chartWidth,
                    height: _rowHeight,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Directionality(
                        textDirection: Directionality.of(context),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    titles[tasks[i]['id']] ?? 'مهمة',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontWeight: FontWeight.w800),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  tasks[i]['status']?.toString() ?? 'todo',
                                  style: Theme.of(context).textTheme.labelSmall,
                                ),
                                if (_canEdit(tasks[i]))
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints.tightFor(width: 28, height: 28),
                                    tooltip: codexText(context, 'تعديل مواعيد المهمة'),
                                    onPressed: () => onEditSchedule(tasks[i]),
                                    icon: const Icon(Icons.edit_calendar_outlined, size: 18),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              schedules[i].$1 == null
                                  ? 'لم يتم تحديد موعد'
                                  : '${_timelineDate(schedules[i].$1!)} — ${_timelineDate(schedules[i].$2!)}',
                              style: Theme.of(context).textTheme.bodySmall,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (finalDependenciesForTask(
                              dependencies,
                              tasks[i]['id'] as String,
                              titles,
                            ).isNotEmpty)
                              Text(
                                'يعتمد على: ${finalDependenciesForTask(dependencies, tasks[i]['id'] as String, titles).join('، ')}',
                                style: Theme.of(context).textTheme.labelSmall,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              )
                            else
                              const SizedBox(height: 12),
                            const SizedBox(height: 3),
                            Directionality(
                              textDirection: TextDirection.ltr,
                              child: SizedBox(
                                height: 14,
                                child: Stack(
                                  children: [
                                    Positioned.fill(
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          color: Theme.of(context).colorScheme.surfaceContainerHighest,
                                          borderRadius: BorderRadius.circular(20),
                                        ),
                                      ),
                                    ),
                                    if (baselineWidths[i] > 0)
                                      Positioned(
                                        left: baselineLefts[i],
                                        width: baselineWidths[i],
                                        top: 1,
                                        height: 3,
                                        child: DecoratedBox(
                                          decoration: BoxDecoration(
                                            color: Theme.of(context).colorScheme.outline,
                                            borderRadius: BorderRadius.circular(20),
                                          ),
                                        ),
                                      ),
                                    if (barWidths[i] > 0)
                                      Positioned(
                                        left: barLefts[i],
                                        width: barWidths[i],
                                        top: 6,
                                        bottom: 1,
                                        child: DecoratedBox(
                                          decoration: BoxDecoration(
                                            color: criticalTaskIds.contains(tasks[i]['id'])
                                                ? Theme.of(context).colorScheme.error
                                                : Theme.of(context).colorScheme.primary,
                                            borderRadius: BorderRadius.circular(20),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          codexText(context, 'الخط الرمادي يوضح خط الأساس المحفوظ، والشريط الأزرق الجدول الحالي، والأحمر المسار الحرج التقديري. يمكن تعديل المواعيد من أيقونة التقويم.'),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}


Set<String> _criticalPathTaskIds(
  List<Map<String, dynamic>> tasks,
  List<Map<String, dynamic>> dependencies,
) {
  final durations = <String, double>{};
  for (final task in tasks) {
    final id = task['id']?.toString();
    final start = DateTime.tryParse(task['start_at']?.toString() ?? '');
    final due = DateTime.tryParse(task['due_at']?.toString() ?? '');
    if (id == null || start == null || due == null || due.isBefore(start)) continue;
    durations[id] = math.max(1.0, due.difference(start).inMinutes / 1440.0).toDouble();
  }
  if (durations.isEmpty) return <String>{};

  final successors = <String, List<(String, double)>>{
    for (final id in durations.keys) id: <(String, double)>[],
  };
  final indegree = <String, int>{for (final id in durations.keys) id: 0};
  for (final dependency in dependencies) {
    final taskId = dependency['task_id']?.toString();
    final predecessorId = dependency['depends_on_task_id']?.toString();
    if (taskId == null || predecessorId == null ||
        !durations.containsKey(taskId) ||
        !durations.containsKey(predecessorId)) continue;
    final predecessorDuration = durations[predecessorId]!;
    final taskDuration = durations[taskId]!;
    final lagDays = ((dependency['lag_minutes'] as num?)?.toDouble() ?? 0) / 1440.0;
    final weight = switch (dependency['dependency_type']?.toString()) {
      'start_to_start' => lagDays,
      'finish_to_finish' => predecessorDuration + lagDays - taskDuration,
      'start_to_finish' => lagDays - taskDuration,
      _ => predecessorDuration + lagDays,
    };
    successors[predecessorId]!.add((taskId, weight));
    indegree[taskId] = (indegree[taskId] ?? 0) + 1;
  }

  final ready = <String>[
    for (final entry in indegree.entries)
      if (entry.value == 0) entry.key,
  ];
  final order = <String>[];
  while (ready.isNotEmpty) {
    final current = ready.removeLast();
    order.add(current);
    for (final edge in successors[current]!) {
      final next = edge.$1;
      indegree[next] = indegree[next]! - 1;
      if (indegree[next] == 0) ready.add(next);
    }
  }
  // A cycle should be rejected by the database guard; fail closed if the
  // loaded graph nevertheless cannot be topologically ordered.
  if (order.length != durations.length) return <String>{};

  final earliest = <String, double>{for (final id in durations.keys) id: 0};
  for (final current in order) {
    for (final edge in successors[current]!) {
      final candidate = earliest[current]! + edge.$2;
      if (candidate > earliest[edge.$1]!) earliest[edge.$1] = candidate;
    }
  }
  var projectFinish = 0.0;
  for (final id in durations.keys) {
    projectFinish = math.max(projectFinish, earliest[id]! + durations[id]!).toDouble();
  }

  final latest = <String, double>{
    for (final id in durations.keys) id: projectFinish - durations[id]!,
  };
  for (final current in order.reversed) {
    for (final edge in successors[current]!) {
      final candidate = latest[edge.$1]! - edge.$2;
      if (candidate < latest[current]!) latest[current] = candidate;
    }
  }
  return <String>{
    for (final id in durations.keys)
      if ((latest[id]! - earliest[id]!).abs() < 0.01) id,
  };
}

class _TimelineDependencyPainter extends CustomPainter {
  const _TimelineDependencyPainter({
    required this.barLefts,
    required this.barWidths,
    required this.edges,
    required this.rowHeight,
    required this.gridColor,
    required this.lineColor,
  });

  final List<double> barLefts;
  final List<double> barWidths;
  final List<(int, int)> edges;
  final double rowHeight;
  final Color gridColor;
  final Color lineColor;

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = gridColor.withOpacity(.45)
      ..strokeWidth = 1;
    for (var column = 0; column <= 4; column++) {
      final x = size.width * column / 4;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }

    final linePaint = Paint()
      ..color = lineColor
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke;
    final arrowPaint = Paint()
      ..color = lineColor
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke;

    for (final edge in edges) {
      final from = edge.$1;
      final to = edge.$2;
      if (from < 0 || to < 0 ||
          from >= barLefts.length || to >= barLefts.length ||
          barWidths[from] <= 0 || barWidths[to] <= 0) {
        continue;
      }
      final fromX = barLefts[from] + barWidths[from];
      final toX = barLefts[to];
      final fromY = from * rowHeight + 64;
      final toY = to * rowHeight + 64;
      final bendX = (fromX + toX) / 2;
      final path = Path()
        ..moveTo(fromX, fromY)
        ..lineTo(bendX, fromY)
        ..lineTo(bendX, toY)
        ..lineTo(toX, toY);
      canvas.drawPath(path, linePaint);
      // Point the arrowhead toward the dependent task's start edge,
      // regardless of whether its bar is visually left or right of its source.
      final arrowDirection = toX >= fromX ? 1.0 : -1.0;
      final arrow = Path()
        ..moveTo(toX - (6 * arrowDirection), toY - 4)
        ..lineTo(toX, toY)
        ..lineTo(toX - (6 * arrowDirection), toY + 4);
      canvas.drawPath(arrow, arrowPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _TimelineDependencyPainter oldDelegate) => true;
}

List<String> finalDependenciesForTask(List<Map<String,dynamic>> dependencies,String taskId,Map<String,String> titles) {
  return dependencies.where((d)=>d['task_id']==taskId)
      .map((d)=>'${titles[d['depends_on_task_id']]??'مهمة أخرى'} (${_dependencyTypeLabel(d['dependency_type']?.toString())}${(d['lag_minutes'] as num?)?.toInt()==0?'':' + ${d['lag_minutes']} دقيقة'})')
      .toList();
}

String _dependencyTypeLabel(String? type)=>switch(type){
  'start_to_start'=>'بداية-بداية',
  'finish_to_finish'=>'نهاية-نهاية',
  'start_to_finish'=>'بداية-نهاية',
  _=>'نهاية-بداية',
};

String _timelineDate(DateTime date)=>'${date.day}/${date.month}/${date.year}';

class _RecordList extends StatelessWidget {
  const _RecordList({required this.rows, required this.empty, required this.title, required this.subtitle, required this.statusLabels, required this.canChange, this.availableStatuses, required this.onStatus});
  final List<Map<String, dynamic>> rows;
  final String empty;
  final String Function(Map<String, dynamic>) title;
  final String Function(Map<String, dynamic>) subtitle;
  final Map<String, String> statusLabels;
  final bool canChange;
  final List<String> Function(Map<String, dynamic>)? availableStatuses;
  final void Function(Map<String, dynamic>, String) onStatus;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) return Center(child: Text(codexText(context, empty)));
    return ListView.separated(
      padding: const EdgeInsets.all(14),
      itemCount: rows.length,
      separatorBuilder: (_, __) => const SizedBox(height: 7),
      itemBuilder: (context, index) {
        final row = rows[index];
        final status = row['status']?.toString() ?? '';
        final allowedStatuses = availableStatuses?.call(row) ??
            statusLabels.keys.where((key) => key != status).toList();
        return Card(child: ListTile(
          title: Text(codexText(context, title(row)), style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Text(codexText(context, subtitle(row)), maxLines: 3, overflow: TextOverflow.ellipsis),
          trailing: canChange && allowedStatuses.isNotEmpty ? PopupMenuButton<String>(
            tooltip: codexText(context, 'تغيير الحالة'),
            onSelected: (value) => onStatus(row, value),
            itemBuilder: (_) => allowedStatuses.where(statusLabels.containsKey).map((key) => PopupMenuItem(value: key, child: Text(codexText(context, statusLabels[key]!)))).toList(),
            child: Chip(label: Text(codexText(context, statusLabels[status] ?? status))),
          ) : Chip(label: Text(codexText(context, statusLabels[status] ?? status))),
        ));
      },
    );
  }
}

class _LifecycleForm extends StatefulWidget {
  const _LifecycleForm({required this.tab, required this.phases});
  final int tab;
  final List<Map<String, dynamic>> phases;
  @override
  State<_LifecycleForm> createState() => _LifecycleFormState();
}

class _LifecycleFormState extends State<_LifecycleForm> {
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _expected = TextEditingController();
  final _url = TextEditingController();
  String? _phase;
  String _severity = 'medium';
  String _environment = 'staging';
  String? _phaseId;

  @override
  void dispose() {
    _title.dispose(); _description.dispose(); _expected.dispose(); _url.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const phases = {'planning':'التخطيط','analysis':'التحليل','design':'التصميم','development':'التطوير','qa':'اختبار الجودة','bug_fixing':'إصلاح العيوب','deployment':'النشر','delivery':'التسليم'};
    final phaseOptions = widget.phases.map((p) => MapEntry(p['id'].toString(), p['name']?.toString() ?? 'مرحلة')).toList();
    return Directionality(
      textDirection: Directionality.of(context),
      child: AlertDialog(
        title: Text(codexText(context, ['إضافة مرحلة','الجدول الزمني','إضافة حالة اختبار','تسجيل عيب','تسجيل عملية نشر'][widget.tab])),
        content: SizedBox(width: 420, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (widget.tab != 0 && widget.tab != 1 && phaseOptions.isNotEmpty)
            DropdownButtonFormField<String>(value: _phaseId, decoration: InputDecoration(labelText: codexText(context, 'المرحلة المرتبطة (اختياري)')), items: phaseOptions.map((e) => DropdownMenuItem(value: e.key, child: Text(codexText(context, e.value)))).toList(), onChanged: (v) => setState(() => _phaseId = v)),
          if (widget.tab == 0) ...[
            if (phases.keys.any((key) => !widget.phases.any((phase) => phase['phase_key'] == key))) ...[
              DropdownButtonFormField<String>(
                value: _phase,
                decoration: InputDecoration(labelText: codexText(context, 'المرحلة')),
                items: phases.entries.where((e) => !widget.phases.any((phase) => phase['phase_key'] == e.key)).map((e) => DropdownMenuItem(value: e.key, child: Text(codexText(context, e.value)))).toList(),
                onChanged: (v) => setState(() => _phase = v),
              ),
              TextField(controller: _title, decoration: InputDecoration(labelText: codexText(context, 'اسم مخصص (اختياري)'))),
              TextField(controller: _description, decoration: InputDecoration(labelText: codexText(context, 'الوصف')), minLines: 2, maxLines: 3),
            ] else
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(codexText(context, 'كل المراحل الأساسية موجودة بالفعل في هذا المشروع.')),
              ),
          ] else ...[
            TextField(controller: _title, decoration: InputDecoration(labelText: codexText(context, widget.tab == 2 ? 'اسم الاختبار' : widget.tab == 3 ? 'عنوان العيب' : 'رقم الإصدار')),),
            TextField(controller: _description, decoration: InputDecoration(labelText: codexText(context, 'الوصف / خطوات التنفيذ / ملاحظات')), minLines: 2, maxLines: 3),
            if (widget.tab == 2) TextField(controller: _expected, decoration: InputDecoration(labelText: codexText(context, 'النتيجة المتوقعة')), minLines: 2, maxLines: 3),
            if (widget.tab == 3) DropdownButtonFormField<String>(value: _severity, decoration: InputDecoration(labelText: codexText(context, 'الخطورة')), items: [DropdownMenuItem(value:'low',child:Text(codexText(context, 'منخفضة'))),DropdownMenuItem(value:'medium',child:Text(codexText(context, 'متوسطة'))),DropdownMenuItem(value:'high',child:Text(codexText(context, 'مرتفعة'))),DropdownMenuItem(value:'critical',child:Text(codexText(context, 'حرجة')))], onChanged:(v)=>setState(()=>_severity=v??'medium')),
            if (widget.tab == 4) ...[
              DropdownButtonFormField<String>(value: _environment, decoration: InputDecoration(labelText: codexText(context, 'البيئة')), items: [DropdownMenuItem(value:'staging',child:Text('Staging')),DropdownMenuItem(value:'production',child:Text('Production'))], onChanged:(v)=>setState(()=>_environment=v??'staging')),
              TextField(controller: _url, decoration: InputDecoration(labelText: codexText(context, 'رابط النشر (اختياري)'))),
            ],
          ],
        ]))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(codexText(context, 'إلغاء'))),
          FilledButton(onPressed: () {
            if (widget.tab != 0 && _title.text.trim().isEmpty) return;
            if (widget.tab == 0 && (_phase == null || widget.phases.any((phase) => phase['phase_key'] == _phase))) return;
            Map<String,dynamic> result;
            switch(widget.tab) {
              case 0:
                final lastOrder = widget.phases.fold<int>(0, (maxOrder, phase) {
                  final order = (phase['sort_order'] as num?)?.toInt() ?? 0;
                  return order > maxOrder ? order : maxOrder;
                });
                result = {'phase_key':_phase,'name':_title.text.trim().isEmpty ? phases[_phase] : _title.text.trim(),'description':_description.text.trim().isEmpty ? null : _description.text.trim(),'status':'planned','sort_order':lastOrder + 10};
                break;
              case 2:
                result = {'title':_title.text.trim(),'phase_id':_phaseId,'test_steps':_description.text.trim(),'expected_result':_expected.text.trim(),'status':'not_run'};
                break;
              case 3:
                result = {'title':_title.text.trim(),'phase_id':_phaseId,'description':_description.text.trim(),'severity':_severity,'status':'open'};
                break;
              default:
                result = {'environment':_environment,'phase_id':_phaseId,'version_label':_title.text.trim(),'deployment_url':_url.text.trim().isEmpty ? null : _url.text.trim(),'notes':_description.text.trim(),'status':'planned'};
            }
            Navigator.pop(context,result);
          }, child: Text(codexText(context, 'حفظ'))),
        ],
      ),
    );
  }
}


class _ProjectLifecycleHero extends StatelessWidget {
  const _ProjectLifecycleHero();
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(color: theme.colorScheme.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: theme.dividerColor.withOpacity(.7))),
      child: Row(children: [
        Container(width: 44, height: 44, decoration: BoxDecoration(color: theme.colorScheme.primary.withOpacity(.09), borderRadius: BorderRadius.circular(13)), child: Icon(Icons.account_tree_rounded, color: theme.colorScheme.primary)),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(codexText(context, 'مركز العمليات / تسليم المشاريع'), style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.primary, fontWeight: FontWeight.w900, letterSpacing: .5)),
          const SizedBox(height: 4),
          Text(codexText(context, 'دورة حياة المشروع'), style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
          const SizedBox(height: 3),
          Text(codexText(context, 'المراحل والجدول الزمني واختبارات الجودة والعيوب وعمليات النشر.'), style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant, height: 1.45)),
        ])),
      ]),
    );
  }
}
