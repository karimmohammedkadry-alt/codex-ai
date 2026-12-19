import 'package:flutter/material.dart';
import '../../../core/widgets/codex_loading_skeleton.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import '../../../core/widgets/codex_page_header.dart';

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
    final policy = ref.read(accessPolicyProvider).valueOrNull;
    Future<List<dynamic>> rows(CodexPermission viewPermission, CodexPermission managePermission, Future<List<dynamic>> Function() query) async {
      if (policy?.allows(viewPermission) != true && policy?.allows(managePermission) != true) return <dynamic>[];
      return query();
    }
    final phases = await rows(CodexPermission.viewPhases, CodexPermission.managePhases,
        () => db.from('project_phases').select().eq('project_id', widget.projectId).order('sort_order'));
    final qa = await rows(CodexPermission.viewQa, CodexPermission.manageQa,
        () => db.from('project_qa_cases').select().eq('project_id', widget.projectId).order('created_at', ascending: false));
    final bugs = await rows(CodexPermission.viewBugs, CodexPermission.manageBugs,
        () => db.from('project_bugs').select().eq('project_id', widget.projectId).order('created_at', ascending: false));
    final deployments = await rows(CodexPermission.viewDeployments, CodexPermission.manageDeployments,
        () => db.from('project_deployments').select().eq('project_id', widget.projectId).order('created_at', ascending: false));
    final tasks = await rows(CodexPermission.viewTasks, CodexPermission.manageTasks,
        () => db.from('tasks').select('id,title,status,priority,start_at,due_at,created_at').eq('project_id', widget.projectId).order('start_at'));
    final taskIds = tasks.map((row) => row['id']).whereType<String>().toList();
    final dependencies = taskIds.isEmpty || (policy?.allows(CodexPermission.viewTasks) != true && policy?.allows(CodexPermission.manageTasks) != true)
        ? <dynamic>[]
        : await db.from('task_dependencies').select('task_id,depends_on_task_id,dependency_type,lag_minutes').inFilter('task_id', taskIds);
    return _LifecycleData(
      phases.map((e) => Map<String, dynamic>.from(e)).toList(),
      qa.map((e) => Map<String, dynamic>.from(e)).toList(),
      bugs.map((e) => Map<String, dynamic>.from(e)).toList(),
      deployments.map((e) => Map<String, dynamic>.from(e)).toList(),
      tasks.map((e) => Map<String, dynamic>.from(e)).toList(),
      dependencies.map((e) => Map<String, dynamic>.from(e)).toList(),
    );
  }

  void _refresh() => setState(() => _future = _load());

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
      if (mounted) _notice('تعذر الحفظ: $error');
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
    if (!allowed) return;
    final table = ['project_phases', '', 'project_qa_cases', 'project_bugs', 'project_deployments'][tab];
    final column = ['status', 'status', 'status', 'status', 'status'][tab];
    final patch = <String, dynamic>{column: status, 'updated_at': DateTime.now().toUtc().toIso8601String()};
    if (tab == 0) {
      patch['completed_at'] = status == 'completed' ? DateTime.now().toUtc().toIso8601String() : null;
    }
    if (tab == 2 && status != 'not_run') {
      patch['tested_at'] = DateTime.now().toUtc().toIso8601String();
      patch['tested_by_uid'] = ref.read(supabaseClientProvider)?.auth.currentUser?.id;
    }
    if (tab == 3 && ['fixed', 'verified', 'closed'].contains(status)) {
      patch['resolved_at'] = DateTime.now().toUtc().toIso8601String();
      patch['fixed_by_uid'] = ref.read(supabaseClientProvider)?.auth.currentUser?.id;
    }
    if (tab == 4 && status == 'succeeded') {
      patch['deployed_at'] = DateTime.now().toUtc().toIso8601String();
      patch['deployed_by_uid'] = ref.read(supabaseClientProvider)?.auth.currentUser?.id;
    }
    try {
      await ref.read(supabaseClientProvider)!.from(table).update(patch).eq('id', row['id']);
      _refresh();
    } catch (error) {
      if (mounted) _notice('تعذر تحديث الحالة: $error');
    }
  }

  void _notice(String message) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));

  @override
  Widget build(BuildContext context) {
    final policy = ref.watch(accessPolicyProvider).valueOrNull;
    final canManagePhases = policy?.allows(CodexPermission.managePhases) ?? false;
    final canManageQa = policy?.allows(CodexPermission.manageQa) ?? false;
    final canCreateBug = policy?.allows(CodexPermission.createBugs) ?? false;
    final canManageBugs = policy?.allows(CodexPermission.manageBugs) ?? false;
    final canManageDeployments = policy?.allows(CodexPermission.manageDeployments) ?? false;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('دورة حياة المشروع'),
          actions: [IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh), tooltip: 'تحديث')],
          bottom: TabBar(
            controller: _tabs,
            isScrollable: true,
            tabs: const [
              Tab(text: 'المراحل', icon: Icon(Icons.account_tree_outlined)),
              Tab(text: 'الجدول الزمني', icon: Icon(Icons.timeline_rounded)),
              Tab(text: 'اختبارات QA', icon: Icon(Icons.fact_check_outlined)),
              Tab(text: 'العيوب', icon: Icon(Icons.bug_report_outlined)),
              Tab(text: 'النشر', icon: Icon(Icons.rocket_launch_outlined)),
            ],
          ),
        ),
        body: FutureBuilder<_LifecycleData>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) return const CodexLoadingSkeleton();
            if (snapshot.hasError) return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text('تعذر تحميل دورة حياة المشروع'),
              TextButton(onPressed: _refresh, child: const Text('إعادة المحاولة')),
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
                    _RecordList(rows: data.phases, empty: 'لم تتم إضافة مراحل بعد', title: (r) => _phaseLabels[r['phase_key']] ?? r['name']?.toString() ?? 'مرحلة', subtitle: (r) => r['description']?.toString() ?? '—', statusLabels: _phaseStatuses, canChange: canManagePhases, onStatus: (r,s) => _changeStatus(0,r,s)),
                    _ProjectTaskTimeline(tasks: data.tasks, dependencies: data.dependencies),
                    _RecordList(rows: data.qa, empty: 'لا توجد حالات اختبار بعد', title: (r) => r['title']?.toString() ?? 'اختبار', subtitle: (r) => 'المتوقع: ${r['expected_result'] ?? 'غير محدد'}', statusLabels: _qaStatuses, canChange: canManageQa, onStatus: (r,s) => _changeStatus(2,r,s)),
                    _RecordList(rows: data.bugs, empty: 'لا توجد عيوب مسجلة', title: (r) => r['title']?.toString() ?? 'عيب', subtitle: (r) => 'الأولوية: ${r['severity'] ?? 'medium'} • ${r['description'] ?? ''}', statusLabels: _bugStatuses, canChange: canManageBugs, onStatus: (r,s) => _changeStatus(3,r,s)),
                    _RecordList(rows: data.deployments, empty: 'لا توجد عمليات نشر مسجلة', title: (r) => '${r['environment'] == 'production' ? 'Production' : 'Staging'} • ${r['version_label'] ?? 'بدون إصدار'}', subtitle: (r) => r['deployment_url']?.toString() ?? r['notes']?.toString() ?? '—', statusLabels: _deployStatuses, canChange: canManageDeployments, onStatus: (r,s) => _changeStatus(4,r,s)),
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
                final canAdd = [false, false, canManageQa, canCreateBug, canManageDeployments][index];
                if (!canAdd) return const SizedBox.shrink();
                return FloatingActionButton.extended(
                  onPressed: () => _addRecord(index, snapshot.data!),
                  icon: const Icon(Icons.add),
                  label: Text(['مرحلة جديدة','','اختبار جديد','تسجيل عيب','تسجيل نشر'][index]),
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
  const _ProjectTaskTimeline({required this.tasks, required this.dependencies});
  final List<Map<String, dynamic>> tasks;
  final List<Map<String, dynamic>> dependencies;

  @override
  Widget build(BuildContext context) {
    if (tasks.isEmpty) {
      return const Center(child: Text('لا توجد مهام مرتبطة بهذا المشروع حتى الآن.'));
    }
    final titles = <String, String>{
      for (final task in tasks) task['id'] as String: task['title']?.toString() ?? 'مهمة',
    };
    final parsed = tasks.map((task) {
      final start = DateTime.tryParse(task['start_at']?.toString() ?? '') ??
          DateTime.tryParse(task['created_at']?.toString() ?? '') ?? DateTime.now();
      final end = DateTime.tryParse(task['due_at']?.toString() ?? '') ?? start;
      return (start, end);
    }).toList();
    final minDate = parsed.map((x) => x.$1).reduce((a,b) => a.isBefore(b) ? a : b);
    final maxDateRaw = parsed.map((x) => x.$2).reduce((a,b) => a.isAfter(b) ? a : b);
    final maxDate = maxDateRaw.isAfter(minDate) ? maxDateRaw : minDate.add(const Duration(days:1));
    final span = maxDate.difference(minDate).inSeconds.toDouble().clamp(1.0,double.infinity).toDouble();

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(4,4,4,10),
          child: Text('الجدول الزمني واعتماد المهام',style:TextStyle(fontWeight:FontWeight.w900,fontSize:16)),
        ),
        for (var i=0;i<tasks.length;i++)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
                Row(children:[
                  Expanded(child:Text(titles[tasks[i]['id']]??'مهمة',style:const TextStyle(fontWeight:FontWeight.w800))),
                  Chip(label:Text(tasks[i]['status']?.toString()??'todo')),
                ]),
                Text('البداية: ${_timelineDate(parsed[i].$1)} • النهاية: ${_timelineDate(parsed[i].$2)}',style:Theme.of(context).textTheme.bodySmall),
                const SizedBox(height:8),
                LayoutBuilder(builder:(context,box){
                  final left=(parsed[i].$1.difference(minDate).inSeconds/span).clamp(0.0,1.0).toDouble();
                  final width=(parsed[i].$2.difference(parsed[i].$1).inSeconds/span).clamp(0.025,1.0).toDouble();
                  final safeWidth=(width*box.maxWidth).clamp(8.0,box.maxWidth).toDouble();
                  return SizedBox(height:18,child:Stack(children:[
                    Positioned.fill(child:DecoratedBox(decoration:BoxDecoration(color:Theme.of(context).colorScheme.surfaceContainerHighest,borderRadius:BorderRadius.circular(20)))),
                    Positioned(left:(left*box.maxWidth).clamp(0.0,(box.maxWidth-safeWidth).clamp(0.0,box.maxWidth).toDouble()).toDouble(),width:safeWidth,top:2,bottom:2,child:DecoratedBox(decoration:BoxDecoration(color:Theme.of(context).colorScheme.primary,borderRadius:BorderRadius.circular(20)))),
                  ]));
                }),
                finalDependenciesForTask(dependencies,tasks[i]['id'] as String,titles).isEmpty
                    ? const SizedBox.shrink()
                    : Padding(
                        padding:const EdgeInsets.only(top:8),
                        child:Text('يعتمد على: ${finalDependenciesForTask(dependencies,tasks[i]['id'] as String,titles).join('، ')}',style:Theme.of(context).textTheme.bodySmall),
                      ),
              ]),
            ),
          ),
      ],
    );
  }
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
  const _RecordList({required this.rows, required this.empty, required this.title, required this.subtitle, required this.statusLabels, required this.canChange, required this.onStatus});
  final List<Map<String, dynamic>> rows;
  final String empty;
  final String Function(Map<String, dynamic>) title;
  final String Function(Map<String, dynamic>) subtitle;
  final Map<String, String> statusLabels;
  final bool canChange;
  final void Function(Map<String, dynamic>, String) onStatus;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) return Center(child: Text(empty));
    return ListView.separated(
      padding: const EdgeInsets.all(14),
      itemCount: rows.length,
      separatorBuilder: (_, __) => const SizedBox(height: 7),
      itemBuilder: (context, index) {
        final row = rows[index];
        final status = row['status']?.toString() ?? '';
        return Card(child: ListTile(
          title: Text(title(row), style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Text(subtitle(row), maxLines: 2, overflow: TextOverflow.ellipsis),
          trailing: canChange ? PopupMenuButton<String>(
            tooltip: 'تغيير الحالة',
            onSelected: (value) => onStatus(row, value),
            itemBuilder: (_) => statusLabels.entries.map((e) => PopupMenuItem(value: e.key, child: Text(e.value))).toList(),
            child: Chip(label: Text(statusLabels[status] ?? status)),
          ) : Chip(label: Text(statusLabels[status] ?? status)),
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
  String _phase = 'planning';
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
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        title: Text(['إضافة مرحلة','الجدول الزمني','إضافة حالة اختبار','تسجيل عيب','تسجيل عملية نشر'][widget.tab]),
        content: SizedBox(width: 420, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (widget.tab != 0 && widget.tab != 1 && phaseOptions.isNotEmpty)
            DropdownButtonFormField<String>(value: _phaseId, decoration: const InputDecoration(labelText: 'المرحلة المرتبطة (اختياري)'), items: phaseOptions.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(), onChanged: (v) => setState(() => _phaseId = v)),
          if (widget.tab == 0) ...[
            DropdownButtonFormField<String>(value: _phase, decoration: const InputDecoration(labelText: 'المرحلة'), items: phases.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(), onChanged: (v) => setState(() => _phase = v ?? 'planning')),
            TextField(controller: _title, decoration: const InputDecoration(labelText: 'اسم مخصص (اختياري)')),
            TextField(controller: _description, decoration: const InputDecoration(labelText: 'الوصف'), minLines: 2, maxLines: 3),
          ] else ...[
            TextField(controller: _title, decoration: InputDecoration(labelText: widget.tab == 2 ? 'اسم الاختبار' : widget.tab == 3 ? 'عنوان العيب' : 'رقم الإصدار'),),
            TextField(controller: _description, decoration: const InputDecoration(labelText: 'الوصف / خطوات التنفيذ / ملاحظات'), minLines: 2, maxLines: 3),
            if (widget.tab == 2) TextField(controller: _expected, decoration: const InputDecoration(labelText: 'النتيجة المتوقعة'), minLines: 2, maxLines: 3),
            if (widget.tab == 3) DropdownButtonFormField<String>(value: _severity, decoration: const InputDecoration(labelText: 'الخطورة'), items: const [DropdownMenuItem(value:'low',child:Text('منخفضة')),DropdownMenuItem(value:'medium',child:Text('متوسطة')),DropdownMenuItem(value:'high',child:Text('مرتفعة')),DropdownMenuItem(value:'critical',child:Text('حرجة'))], onChanged:(v)=>setState(()=>_severity=v??'medium')),
            if (widget.tab == 4) ...[
              DropdownButtonFormField<String>(value: _environment, decoration: const InputDecoration(labelText: 'البيئة'), items: const [DropdownMenuItem(value:'staging',child:Text('Staging')),DropdownMenuItem(value:'production',child:Text('Production'))], onChanged:(v)=>setState(()=>_environment=v??'staging')),
              TextField(controller: _url, decoration: const InputDecoration(labelText: 'رابط النشر (اختياري)')),
            ],
          ],
        ]))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          FilledButton(onPressed: () {
            if (widget.tab != 0 && _title.text.trim().isEmpty) return;
            Map<String,dynamic> result;
            switch(widget.tab) {
              case 0:
                result = {'phase_key':_phase,'name':_title.text.trim().isEmpty ? phases[_phase] : _title.text.trim(),'description':_description.text.trim().isEmpty ? null : _description.text.trim(),'status':'planned','sort_order':widget.phases.length};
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
          }, child: const Text('حفظ')),
        ],
      ),
    );
  }
}


class _ProjectLifecycleHero extends StatelessWidget {
  const _ProjectLifecycleHero();
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(22),
      gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF2563EB), Color(0xFF173B86), Color(0xFF080A0F)]),
      boxShadow: [BoxShadow(color: const Color(0xFF2563EB).withOpacity(.13), blurRadius: 20, offset: const Offset(0, 8))],
    ),
    child: const Row(children: [
      SizedBox(width: 46, height: 46, child: DecoratedBox(
        decoration: BoxDecoration(color: Color(0x332FFFFFF), borderRadius: BorderRadius.all(Radius.circular(14))),
        child: Icon(Icons.account_tree_rounded, color: Colors.white, size: 24),
      )),
      SizedBox(width: 12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('PROJECT DELIVERY CONTROL', style: TextStyle(color: Color(0xFFDCE8FF), fontSize: 9, letterSpacing: 1.25, fontWeight: FontWeight.w900)),
        SizedBox(height: 4),
        Text('دورة حياة المشروع', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
        SizedBox(height: 3),
        Text('تابع المراحل واختبارات الجودة والعيوب وعمليات النشر.', style: TextStyle(color: Color(0xFFDCE8FF), fontSize: 10, height: 1.35)),
      ])),
    ]),
  );
}
