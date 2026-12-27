import 'package:flutter/material.dart';
import '../../../core/widgets/codex_loading_skeleton.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import '../../../core/localization/codex_localization.dart';


class AutomationPage extends ConsumerStatefulWidget {
  const AutomationPage({super.key});
  @override
  ConsumerState<AutomationPage> createState()=>_AutomationPageState();
}
class _AutomationPageState extends ConsumerState<AutomationPage> with SingleTickerProviderStateMixin{
  late final TabController _tabs;
  late Future<_AutomationData> _future;
  final Set<String> _runningAiRequests = <String>{};
  static const triggers={
    'clients.created':'إضافة عميل جديد',
    'projects.created':'إنشاء مشروع',
    'tasks.created':'إنشاء مهمة',
    'tasks.completed':'إكمال مهمة',
    'payments.received':'استلام دفعة',
    'contracts.activated':'تفعيل عقد',
  };

  // Keep condition choices aligned with the immutable event payload built by
  // codex_private.enqueue_automation_event. Unknown keys silently never match.
  static const Map<String, Map<String, String>> conditionFields = {
    'clients.created': {
      'id': 'string', 'entity_type': 'string', 'entity_id': 'string',
      'actor_uid': 'string', 'client_id': 'string', 'source': 'string',
    },
    'projects.created': {
      'id': 'string', 'entity_type': 'string', 'entity_id': 'string',
      'actor_uid': 'string', 'project_id': 'string',
    },
    'tasks.created': {
      'id': 'string', 'entity_type': 'string', 'entity_id': 'string',
      'actor_uid': 'string', 'task_id': 'string', 'project_id': 'string',
      'client_id': 'string', 'status': 'string', 'priority': 'string',
      'assigned_to_uid': 'string', 'due_at': 'string',
    },
    'tasks.completed': {
      'id': 'string', 'entity_type': 'string', 'entity_id': 'string',
      'actor_uid': 'string', 'task_id': 'string', 'project_id': 'string',
      'client_id': 'string', 'status': 'string', 'priority': 'string',
      'assigned_to_uid': 'string', 'due_at': 'string',
    },
    'payments.received': {
      'id': 'string', 'entity_type': 'string', 'entity_id': 'string',
      'actor_uid': 'string', 'client_id': 'string', 'project_id': 'string',
      'amount': 'number', 'currency': 'string', 'status': 'string',
    },
    'contracts.activated': {
      'id': 'string', 'entity_type': 'string', 'entity_id': 'string',
      'actor_uid': 'string', 'client_id': 'string', 'project_id': 'string',
      'contract_number': 'string',
    },
  };
  @override
  void initState(){super.initState();_tabs=TabController(length:3,vsync:this);_future=_load();}
  @override
  void dispose(){_tabs.dispose();super.dispose();}
  Future<_AutomationData> _load() async{
    final db=ref.read(supabaseClientProvider);
    if(db==null)throw StateError(codexText(context, 'Supabase غير متصل'));
    Future<List<Map<String, dynamic>>> loadAll(String table, String orderBy) async {
      const pageSize = 500;
      final output = <Map<String, dynamic>>[];
      var offset = 0;
      while (true) {
        final page = await db.from(table).select()
            .order(orderBy, ascending: false)
            .order('id', ascending: true)
            .range(offset, offset + pageSize - 1);
        output.addAll(page.map((row) => Map<String, dynamic>.from(row)));
        if (page.length < pageSize) break;
        offset += page.length;
      }
      return output;
    }

    final policy = await ref.read(accessPolicyProvider.future);
    final r=await Future.wait([
      loadAll('automation_rules', 'created_at'),
      loadAll('automation_runs', 'started_at'),
    ]);
    final aiRequests = policy.allows(CodexPermission.viewAi)
        ? await db.from('codex_ai_automation_requests')
            .select('id,trigger_event,status,created_at,result_summary,error_message,agent_run_id,attempt_count,lease_expires_at,requested_by_uid')
            .order('created_at', ascending: false)
            .limit(200)
        : <dynamic>[];
    return _AutomationData(
      r[0],
      r[1],
      aiRequests.map((row) => Map<String, dynamic>.from(row)).toList(),
    );
  }
  String _statusLabel(dynamic status)=>switch(status){
    'queued'=>codexText(context, 'في الانتظار'),
    'running'=>codexText(context, 'قيد التنفيذ'),
    'succeeded'=>codexText(context, 'نجح التنفيذ'),
    'failed'=>codexText(context, 'فشل التنفيذ'),
    'skipped'=>codexText(context, 'تم التخطي'),
    'awaiting_approval'=>codexText(context, 'بانتظار الموافقة'),
    'processing'=>codexText(context, 'قيد التحليل'),
    'completed'=>codexText(context, 'اكتمل التحليل'),
    'expired'=>codexText(context, 'انتهت المهلة'),
    _=>codexText(context, 'حالة غير معروفة'),
  };
  bool _canProcessAiRequest(Map<String, dynamic> request) {
    final policy = ref.read(accessPolicyProvider).valueOrNull;
    if (policy?.allows(CodexPermission.manageAi) == true) return true;
    final userId = ref.read(supabaseClientProvider)?.auth.currentUser?.id;
    return userId != null && request['requested_by_uid'] == userId;
  }

  bool _canRetryAiRequest(Map<String, dynamic> request) {
    final attempts = request['attempt_count'] as int? ?? 0;
    if (attempts >= 3) return false;
    final status = request['status']?.toString();
    if (status == 'pending' || status == 'failed') return true;
    if (status != 'processing') return false;
    final lease = DateTime.tryParse(request['lease_expires_at']?.toString() ?? '');
    return lease != null && !lease.isAfter(DateTime.now().toUtc());
  }

  bool _canViewAiRequests() =>
      ref.read(accessPolicyProvider).valueOrNull?.allows(CodexPermission.viewAi) ?? false;

  bool _canManageAutomation() =>
      ref.read(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageAutomation) ?? false;

  void _refresh() {
    if (!mounted) return;
    setState(() => _future = _load());
  }

  String _friendlyAiRequestError(Object error) {
    final raw = error.toString();
    if (raw.contains('No confirmed free AI provider is configured')) {
      return 'مفيش مزود AI مجاني جاهز حاليًا. اطلب من المالك فحص حالة المزودين في صفحة AI Agents واستكمال الإعدادات الناقصة، من غير تفعيل Billing.';
    }
    if (raw.contains('Agent request limit reached')) {
      return 'وصلت للحد المؤقت لطلبات AI. استنى دقيقة وجرب تاني.';
    }
    return 'تعذر تحليل الحدث. تحقق من صلاحيات AI والاتصال ثم حاول مرة أخرى.';
  }

  Future<void> _analyzeAiRequest(Map<String, dynamic> request) async {
    if (!_canViewAiRequests()) return;
    final id = request['id']?.toString();
    final db = ref.read(supabaseClientProvider);
    if (db == null || id == null || id.isEmpty || _runningAiRequests.contains(id)) return;
    setState(() => _runningAiRequests.add(id));
    try {
      final result = await db.functions.invoke(
        'codex-ai-agent-runtime',
        body: {'action': 'plan_automation_request', 'request_id': id},
      );
      if (result.status < 200 || result.status >= 300) {
        throw StateError('AI review request failed with HTTP ${result.status}.');
      }
      final payload = result.data is Map
          ? Map<String, dynamic>.from(result.data as Map)
          : <String, dynamic>{};
      _refresh();
      if (mounted) {
        final summary = payload['summary']?.toString().trim();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(summary != null && summary.isNotEmpty
              ? summary
              : codexText(context, 'تم إرسال طلب التحليل للمساعد.')),
        ));
      }
    } catch (error) {
      _refresh();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(codexText(context, _friendlyAiRequestError(error))),
        ));
      }
    } finally {
      if (mounted) setState(() => _runningAiRequests.remove(id));
    }
  }
  Future<void> _create() async{
    if (!_canManageAutomation()) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'لا تملك صلاحية إنشاء قواعد الأتمتة.'))));
      return;
    }
    final db=ref.read(supabaseClientProvider);
    final uid=db?.auth.currentUser?.id;
    if(db==null||uid==null)return;
    final values=await showDialog<Map<String,dynamic>>(context:context,builder:(_)=>const _AutomationRuleDialog());
    if(values==null||!mounted)return;
    try{
      await db.from('automation_rules').insert({...values,'created_by_uid':uid});
      _refresh();
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(codexText(context, 'تم حفظ قاعدة الأتمتة.'))));
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(codexText(context, 'تعذر حفظ قاعدة الأتمتة. راجع البيانات والصلاحيات وحاول مرة أخرى.'))));}
  }
  Future<void> _edit(Map<String, dynamic> rule) async {
    if (!_canManageAutomation()) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(codexText(context, 'لا تملك صلاحية تعديل قواعد الأتمتة.'))),
      );
      return;
    }
    final db = ref.read(supabaseClientProvider);
    if (db == null) return;
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _AutomationRuleDialog(initial: rule),
    );
    if (values == null || !mounted) return;
    try {
      final updated = await db
          .from('automation_rules')
          .update({
            ...values,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', rule['id'])
          .select('id')
          .maybeSingle();
      if (updated == null) throw StateError('Automation rule was not updated.');
      _refresh();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(codexText(context, 'تم تحديث قاعدة الأتمتة.'))),
      );
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(codexText(context, 'تعذر تحديث القاعدة. راجع البيانات والصلاحيات وحاول مرة أخرى.'))),
      );
    }
  }

  Future<void> _toggle(Map<String,dynamic> rule,bool active) async{
    if (!_canManageAutomation()) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'لا تملك صلاحية تعديل قواعد الأتمتة.'))));
      return;
    }
    final db=ref.read(supabaseClientProvider);if(db==null)return;
    try {
      final updated = await db.from('automation_rules')
          .update({
            'is_active': active,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', rule['id'])
          .select('id')
          .maybeSingle();
      if (updated == null) {
        throw StateError('Automation rule was not updated.');
      }
      _refresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(codexText(context, 'تعذر تحديث قاعدة الأتمتة. تحقق من البيانات والصلاحيات وحاول مرة أخرى.')),
        ));
      }
    }
  }
  @override
  Widget build(BuildContext context){
    final policy=ref.watch(accessPolicyProvider).valueOrNull;
    final canManage=policy?.allows(CodexPermission.manageAutomation)??false;
    return Directionality(textDirection:Directionality.of(context),child:Scaffold(
      appBar:AppBar(title:Text(codexText(context, 'الأتمتة وقواعد التشغيل')),actions:[IconButton(onPressed:_refresh,icon:const Icon(Icons.refresh),tooltip:codexText(context, 'تحديث'))],bottom:TabBar(controller:_tabs,tabs:[Tab(text:codexText(context, 'القواعد'),icon:const Icon(Icons.rule_folder_outlined)),Tab(text:codexText(context, 'سجل التنفيذ'),icon:const Icon(Icons.history)),Tab(text:codexText(context, 'مراجعة AI'),icon:const Icon(Icons.auto_awesome_outlined))])),
      floatingActionButton:canManage?FloatingActionButton.extended(onPressed:_create,icon:const Icon(Icons.add),label:Text(codexText(context, 'قاعدة جديدة'))):null,
      body:FutureBuilder<_AutomationData>(future:_future,builder:(context,snap){
        if(snap.connectionState==ConnectionState.waiting)return const CodexLoadingSkeleton();
        if(snap.hasError)return Center(child:Padding(
          padding:const EdgeInsets.all(24),
          child:Column(mainAxisSize:MainAxisSize.min,children:[
            const Icon(Icons.cloud_off_rounded,size:40),
            const SizedBox(height:10),
            Text(codexText(context, 'تعذر تحميل بيانات الأتمتة. تحقق من الاتصال وحاول مرة أخرى.'),textAlign:TextAlign.center),
            const SizedBox(height:12),
            FilledButton.icon(onPressed:_refresh,icon:const Icon(Icons.refresh),label:Text(codexText(context, 'إعادة المحاولة'))),
          ]),
        ));
        final data=snap.data!;
        return TabBarView(controller:_tabs,children:[
          ListView(padding:const EdgeInsets.all(16),children:[
            _ControlCenterHero(icon: Icons.auto_mode_rounded, eyebrow: 'CODEX WORKFLOW ENGINE', title: codexText(context, 'قواعد الأتمتة'), subtitle: codexText(context, 'إدارة الأحداث والإجراءات الآلية المسموح بها داخل CODEX.')),
            const SizedBox(height:10),
            Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text(codexText(context, 'محرك أتمتة داخلي'),style:TextStyle(fontWeight:FontWeight.w900,fontSize:16)),
              const SizedBox(height:6),
              Text(codexText(context, 'القواعد النشطة تعمل عند إضافة عميل أو مشروع أو مهمة، وإكمال مهمة، واستلام دفعة، أو تفعيل عقد. الإجراءات المسموحة حاليًا: إنشاء مهمة وإرسال إشعار للمالك أو مستخدم محدد.')),
              const SizedBox(height:8),
              Text(codexText(context, 'قواعد: ${data.rules.length} • عمليات: ${data.runs.length}'),style:Theme.of(context).textTheme.bodySmall),
            ]))),
            if(data.rules.isEmpty)Padding(padding:const EdgeInsets.all(24),child:Center(child:Text(codexText(context, 'لا توجد قواعد أتمتة بعد.')))),
            for(final rule in data.rules)
              Card(child:SwitchListTile(
                value:rule['is_active']==true,
                onChanged:canManage?(v)=>_toggle(rule,v):null,
                title:Text(rule['name'] as String? ?? codexText(context, 'قاعدة بدون اسم'),style:const TextStyle(fontWeight:FontWeight.w800)),
                subtitle:Text('${codexText(context, triggers[rule['trigger_event']]??rule['trigger_event'] as String? ?? 'حدث')} • ${(rule['actions'] as List? ?? []).length} ${codexText(context, 'إجراء')}'),
                secondary:canManage
                    ? IconButton(
                        tooltip: codexText(context, 'تعديل القاعدة'),
                        onPressed: () => _edit(rule),
                        icon: const Icon(Icons.edit_outlined),
                      )
                    : const Icon(Icons.bolt_outlined),
              )),
          ]),
          ListView(padding:const EdgeInsets.all(16),children:[
            _ControlCenterHero(icon: Icons.route_rounded, eyebrow: 'AUTOMATION ACTIVITY', title: codexText(context, 'سجل تنفيذ الأتمتة'), subtitle: codexText(context, 'تابع العمليات المنتظرة والجارية والناجحة، وراجع الإخفاقات.')),
            const SizedBox(height:10),
            if(data.runs.isEmpty)Padding(padding:const EdgeInsets.all(24),child:Center(child:Text(codexText(context, 'لا توجد عمليات تنفيذ مسجلة بعد.')))),
            for(final run in data.runs)
              Card(child:ListTile(
                leading:CircleAvatar(child:Icon(switch(run['status']){'succeeded'=>Icons.check_circle_outline,'failed'=>Icons.error_outline,'running'=>Icons.sync,'queued'=>Icons.schedule_outlined,'skipped'=>Icons.remove_circle_outline,'awaiting_approval'=>Icons.pending_outlined,_=>Icons.history})),
                title:Text(codexText(context, _AutomationPageState.triggers[run['trigger_event']] ?? (run['trigger_event'] as String? ?? 'حدث'))),
                subtitle:Text('${_statusLabel(run['status'])} • ${run['started_at']}\n${run['error_message']??''}'),
                isThreeLine:true,
              )),
          ]),
          ListView(padding: const EdgeInsets.all(16), children: [
            _ControlCenterHero(
              icon: Icons.auto_awesome_rounded,
              eyebrow: 'READ-ONLY AI ANALYSIS',
              title: codexText(context, 'طلبات تحليل AI'),
              subtitle: codexText(context, 'الأحداث بتتسجل تلقائيًا. الـWorker بيحلل الطلبات المسموح بها تلقائيًا بشكل قراءة فقط؛ المسار ده لا ينفذ أي تغيير على بيانات الشركة.'),
            ),
            const SizedBox(height: 10),
            if (policy?.allows(CodexPermission.viewAi) != true)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Center(child: Text(codexText(context, 'لا تملك صلاحية عرض طلبات AI.'))),
              )
            else if (data.aiRequests.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Center(child: Text(codexText(context, 'مفيش أحداث مستنية مراجعة AI حاليًا.'))),
              )
            else
              for (final request in data.aiRequests)
                Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      child: Icon(switch (request['status']) {
                        'completed' => Icons.check_circle_outline,
                        'failed' => Icons.error_outline,
                        'processing' => Icons.sync,
                        'awaiting_approval' => Icons.pending_outlined,
                        'expired' => Icons.timer_off_outlined,
                        _ => Icons.auto_awesome_outlined,
                      }),
                    ),
                    title: Text(codexText(
                      context,
                      _AutomationPageState.triggers[request['trigger_event']] ??
                          (request['trigger_event'] as String? ?? 'حدث'),
                    )),
                    subtitle: Text(
                      '${_statusLabel(request['status'])} • ${request['created_at']}'
                      '${request['result_summary'] == null ? '' : '\n${request['result_summary']}'}'
                      '${request['error_message'] == null ? '' : '\n${_friendlyAiRequestError(request['error_message'].toString())}'}',
                    ),
                    isThreeLine: request['result_summary'] != null || request['error_message'] != null,
                    trailing: _canProcessAiRequest(request) && _canRetryAiRequest(request)
                        ? FilledButton.tonalIcon(
                            onPressed: _runningAiRequests.contains(request['id']?.toString())
                                ? null
                                : () => _analyzeAiRequest(request),
                            icon: _runningAiRequests.contains(request['id']?.toString())
                                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                                : const Icon(Icons.play_arrow_rounded),
                            label: Text(codexText(context, 'حلّل')),
                          )
                        : null,
                  ),
                ),
          ]),
        ]);
      }),
    ));
  }
}
class _AutomationData{
  const _AutomationData(this.rules,this.runs,this.aiRequests);
  final List<Map<String,dynamic>> rules,runs,aiRequests;
}
class _AutomationRuleDialog extends StatefulWidget{
  const _AutomationRuleDialog({this.initial});
  final Map<String, dynamic>? initial;
  @override
  State<_AutomationRuleDialog> createState()=>_AutomationRuleDialogState();
}

class _AutomationRuleDialogState extends State<_AutomationRuleDialog>{
  final _name=TextEditingController();
  final _description=TextEditingController();
  final List<_AutomationActionDraft> _actions=[_AutomationActionDraft()];
  final List<_AutomationConditionDraft> _conditions=[];
  String _trigger='clients.created';

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    if (initial == null) return;
    _name.text = initial['name']?.toString() ?? '';
    _description.text = initial['description']?.toString() ?? '';
    final trigger = initial['trigger_event']?.toString();
    if (_AutomationPageState.triggers.containsKey(trigger)) _trigger = trigger!;
    for (final draft in _actions) {
      draft.dispose();
    }
    _actions.clear();
    final rawActions = initial['actions'];
    if (rawActions is List) {
      for (final raw in rawActions) {
        if (raw is! Map) continue;
        final draft = _AutomationActionDraft();
        final type = raw['type']?.toString() ?? 'notify_owner';
        draft.type = const {'notify_owner', 'notify_user', 'create_task'}.contains(type)
            ? type
            : 'notify_owner';
        draft.title.text = raw['title']?.toString() ?? '';
        draft.body.text = (raw['body'] ?? raw['description'])?.toString() ?? '';
        draft.userUid.text = raw['user_uid']?.toString() ?? '';
        final priority = raw['priority']?.toString() ?? 'medium';
        draft.priority = const {'low', 'medium', 'high', 'urgent'}.contains(priority)
            ? priority
            : 'medium';
        _actions.add(draft);
      }
    }
    if (_actions.isEmpty) _actions.add(_AutomationActionDraft());
    final rawConditions = initial['conditions'];
    if (rawConditions is Map) {
      for (final entry in rawConditions.entries) {
        final draft = _AutomationConditionDraft();
        draft.field.text = entry.key.toString();
        final value = entry.value;
        draft.value.text = value?.toString() ?? '';
        _conditions.add(draft);
      }
    }
  }

  @override
  void dispose(){
    _name.dispose();
    _description.dispose();
    for(final action in _actions){action.dispose();}
    for(final condition in _conditions){condition.dispose();}
    super.dispose();
  }

  void _addAction(){
    if(_actions.length>=5)return;
    setState(()=>_actions.add(_AutomationActionDraft()));
  }

  void _removeAction(int index){
    if(_actions.length<=1)return;
    setState(()=>_actions.removeAt(index).dispose());
  }

  void _addCondition(){
    if(_conditions.length>=10)return;
    setState(()=>_conditions.add(_AutomationConditionDraft()));
  }

  void _removeCondition(int index){
    setState(()=>_conditions.removeAt(index).dispose());
  }

  void _save(){
    if(_name.text.trim().length<2){
      _message(codexText(context, 'اكتب اسمًا واضحًا للقاعدة (حرفان على الأقل).'));
      return;
    }
    if(_actions.isEmpty||_actions.length>5){
      _message(codexText(context, 'أضف إجراءً واحدًا على الأقل، وبحد أقصى 5 إجراءات.'));
      return;
    }
    for(final action in _actions){
      if(action.type=='create_task'&&action.title.text.trim().length<2){
        _message(codexText(context, 'عنوان المهمة يجب أن يحتوي على حرفين على الأقل.'));
        return;
      }
    }
    final conditions=<String,dynamic>{};
    for(final condition in _conditions){
      final key=condition.field.text.trim();
      final raw=condition.value.text.trim();
      if(key.isEmpty||raw.isEmpty){
        _message(codexText(context, 'أكمل اسم الحقل والقيمة في كل شرط، أو احذف الشرط غير المكتمل.'));
        return;
      }
      if(conditions.containsKey(key)){
        _message(codexText(context, 'لا يمكن تكرار حقل الشرط نفسه.'));
        return;
      }
      final valueType = _AutomationPageState.conditionFields[_trigger]?[key];
      if (valueType == null) {
        _message(codexText(context, 'اختار حقلًا متاحًا لنوع الحدث الحالي. الحقول غير المعروفة لن تشغّل القاعدة.'));
        return;
      }
      if (valueType == 'number') {
        final number = num.tryParse(raw);
        if (number == null || !number.isFinite) {
          _message(codexText(context, 'قيمة الشرط الرقمي غير صحيحة: $raw'));
          return;
        }
        conditions[key] = number;
      } else {
        conditions[key] = raw;
      }
    }
    final actions=_actions.map((draft){
      final action=<String,dynamic>{'type':draft.type};
      if(draft.type=='create_task'){
        action['title']=draft.title.text.trim();
        if(draft.body.text.trim().isNotEmpty)action['description']=draft.body.text.trim();
        action['priority']=draft.priority;
      }else{
        if(draft.title.text.trim().isNotEmpty)action['title']=draft.title.text.trim();
        if(draft.body.text.trim().isNotEmpty)action['body']=draft.body.text.trim();
        if(draft.type=='notify_user'&&draft.userUid.text.trim().isNotEmpty) {
          action['user_uid']=draft.userUid.text.trim();
        }
      }
      return action;
    }).toList(growable:false);

    Navigator.pop(context,{
      'name':_name.text.trim(),
      'description':_description.text.trim().isEmpty?null:_description.text.trim(),
      'trigger_event':_trigger,
      'conditions':conditions,
      'actions':actions,
      'is_active':widget.initial?['is_active']==true,
    });
  }

  void _message(String message){
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(message)));
  }

  @override
  Widget build(BuildContext context)=>Directionality(
    textDirection:Directionality.of(context),
    child:AlertDialog(
      title:Text(codexText(context, widget.initial == null ? 'إنشاء قاعدة أتمتة' : 'تعديل قاعدة الأتمتة')),
      content:SizedBox(
        width:MediaQuery.sizeOf(context).width<540
          ?MediaQuery.sizeOf(context).width*.88
          :520,
        child:SingleChildScrollView(
          child:Column(
            mainAxisSize:MainAxisSize.min,
            crossAxisAlignment:CrossAxisAlignment.stretch,
            children:[
              TextField(controller:_name,decoration:InputDecoration(labelText:codexText(context, 'اسم القاعدة *'))),
              const SizedBox(height:8),
              TextField(controller:_description,maxLines:2,decoration:InputDecoration(labelText:codexText(context, 'الوصف'))),
              const SizedBox(height:12),
              DropdownButtonFormField<String>(
                initialValue:_trigger,
                isExpanded:true,
                decoration:InputDecoration(labelText:codexText(context, 'عند حدوث')),
                items:_AutomationPageState.triggers.entries.map((entry)=>DropdownMenuItem(
                  value:entry.key,
                  child:Text(entry.value,overflow:TextOverflow.ellipsis),
                )).toList(),
                onChanged:(value)=>setState((){
                  _trigger=value??_trigger;
                  final allowed= _AutomationPageState.conditionFields[_trigger] ?? const <String,String>{};
                  for(final condition in _conditions){
                    if(!allowed.containsKey(condition.field.text)) condition.field.clear();
                  }
                }),
              ),
              const SizedBox(height:18),
              Row(children:[
                Expanded(child:Text(codexText(context, 'شروط التشغيل'),style:const TextStyle(fontWeight:FontWeight.w800))),
                TextButton.icon(onPressed:_conditions.length<10?_addCondition:null,icon:const Icon(Icons.add),label:Text(codexText(context, 'إضافة شرط'))),
              ]),
              Text(codexText(context, 'كل الشروط يجب أن تتحقق. المقارنة تطابق القيمة تمامًا.'),style:TextStyle(fontSize:12,color:Colors.grey)),
              for(var i=0;i<_conditions.length;i++)
                Card(
                  margin:const EdgeInsets.only(top:8),
                  child:Padding(
                    padding:const EdgeInsets.all(10),
                    child:Column(children:[
                      Row(children:[
                        Expanded(child:DropdownButtonFormField<String>(
                          initialValue:(_AutomationPageState.conditionFields[_trigger] ?? const <String,String>{})
                              .containsKey(_conditions[i].field.text)
                              ? _conditions[i].field.text
                              : null,
                          isExpanded:true,
                          decoration:InputDecoration(
                            labelText:codexText(context, 'حقل الحدث'),
                            hintText:codexText(context, 'اختار حقلًا معروفًا'),
                          ),
                          items:(_AutomationPageState.conditionFields[_trigger] ?? const <String,String>{})
                              .entries.map((entry)=>DropdownMenuItem(
                                value:entry.key,
                                child:Text(entry.key,overflow:TextOverflow.ellipsis),
                              )).toList(),
                          onChanged:(value)=>setState(()=>_conditions[i].field.text=value??''),
                        )),
                        IconButton(onPressed:()=>_removeCondition(i),icon:const Icon(Icons.delete_outline),tooltip:codexText(context, 'حذف الشرط')),
                      ]),
                      const SizedBox(height:6),
                      Row(children:[
                        Expanded(child:Text(
                          codexText(context,
                            (_AutomationPageState.conditionFields[_trigger]?[_conditions[i].field.text] ?? 'string') == 'number'
                              ? 'نوع القيمة: رقم'
                              : 'نوع القيمة: نص'),
                          style:TextStyle(fontSize:12,color:Theme.of(context).colorScheme.onSurfaceVariant),
                        )),
                        const SizedBox(width:8),
                        Expanded(child:TextField(
                          controller:_conditions[i].value,
                          decoration:InputDecoration(labelText:codexText(context, 'القيمة المطابقة')),
                        )),
                      ]),
                    ]),
                  ),
                ),
              const Divider(height:26),
              Row(children:[
                Expanded(child:Text(codexText(context, 'الإجراءات'),style:const TextStyle(fontWeight:FontWeight.w800))),
                TextButton.icon(onPressed:_actions.length<5?_addAction:null,icon:const Icon(Icons.add),label:Text(codexText(context, 'إضافة إجراء'))),
              ]),
              Text(codexText(context, 'يمكن تنفيذ حتى 5 إجراءات بالترتيب. لا تُفعّل القاعدة إلا بعد مراجعتها.'),style:TextStyle(fontSize:12,color:Colors.grey)),
              for(var i=0;i<_actions.length;i++)
                Card(
                  margin:const EdgeInsets.only(top:8),
                  child:Padding(
                    padding:const EdgeInsets.all(12),
                    child:Column(
                      crossAxisAlignment:CrossAxisAlignment.stretch,
                      children:[
                        Row(children:[
                          Expanded(child:Text('${codexText(context, 'الإجراء')} ${i+1}',style:const TextStyle(fontWeight:FontWeight.w800))),
                          if(_actions.length>1)IconButton(onPressed:()=>_removeAction(i),icon:const Icon(Icons.delete_outline),tooltip:codexText(context, 'حذف الإجراء')),
                        ]),
                        DropdownButtonFormField<String>(
                          initialValue:_actions[i].type,
                          isExpanded:true,
                          decoration:InputDecoration(labelText:codexText(context, 'نوع الإجراء')),
                          items:[
                            DropdownMenuItem(value:'notify_owner',child:Text(codexText(context, 'إشعار المالك'))),
                            DropdownMenuItem(value:'notify_user',child:Text(codexText(context, 'إشعار المسؤول عن الحدث أو المكلّف'))),
                            DropdownMenuItem(value:'create_task',child:Text(codexText(context, 'إنشاء مهمة تلقائيًا'))),
                          ],
                          onChanged:(value)=>setState(()=>_actions[i].type=value??_actions[i].type),
                        ),
                        const SizedBox(height:8),
                        TextField(
                          controller:_actions[i].title,
                          decoration:InputDecoration(labelText:codexText(context, _actions[i].type=='create_task'?'عنوان المهمة *':'عنوان الإشعار')),
                        ),
                        const SizedBox(height:8),
                        TextField(
                          controller:_actions[i].body,
                          maxLines:2,
                          decoration:InputDecoration(labelText:codexText(context, _actions[i].type=='create_task'?'وصف المهمة':'نص الإشعار')),
                        ),
                        if(_actions[i].type=='notify_user')...[
                          const SizedBox(height:8),
                          TextField(
                            controller:_actions[i].userUid,
                            decoration:InputDecoration(labelText:codexText(context, 'معرف مستخدم محدد (اختياري)')),
                          ),
                        ],
                        if(_actions[i].type=='create_task')...[
                          const SizedBox(height:8),
                          DropdownButtonFormField<String>(
                            initialValue:_actions[i].priority,
                            decoration:InputDecoration(labelText:codexText(context, 'أولوية المهمة')),
                            items:[
                              DropdownMenuItem(value:'low',child:Text(codexText(context, 'منخفضة'))),
                              DropdownMenuItem(value:'medium',child:Text(codexText(context, 'متوسطة'))),
                              DropdownMenuItem(value:'high',child:Text(codexText(context, 'عالية'))),
                              DropdownMenuItem(value:'urgent',child:Text(codexText(context, 'عاجلة'))),
                            ],
                            onChanged:(value)=>setState(()=>_actions[i].priority=value??'medium'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(context),child:Text(codexText(context, 'إلغاء'))),
        FilledButton(onPressed:_save,child:Text(codexText(context, widget.initial == null ? 'حفظ كمتوقفة' : 'حفظ التعديلات'))),
      ],
    ),
  );
}

class _AutomationActionDraft{
  String type='notify_owner';
  String priority='medium';
  final title=TextEditingController();
  final body=TextEditingController();
  final userUid=TextEditingController();
  void dispose(){title.dispose();body.dispose();userUid.dispose();}
}

class _AutomationConditionDraft{
  final field=TextEditingController();
  final value=TextEditingController();
  void dispose(){field.dispose();value.dispose();}
}

class _ControlCenterHero extends StatelessWidget {
  const _ControlCenterHero({required this.icon, required this.eyebrow, required this.title, required this.subtitle});
  final IconData icon;
  final String eyebrow;
  final String title;
  final String subtitle;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(24),
      gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF2563EB), Color(0xFF173B86), Color(0xFF080A0F)]),
      boxShadow: [BoxShadow(color: const Color(0xFF2563EB).withOpacity(.14), blurRadius: 22, offset: const Offset(0, 9))],
    ),
    child: Row(children: [
      Container(width: 48, height: 48, decoration: BoxDecoration(color: Colors.white.withOpacity(.14), borderRadius: BorderRadius.circular(15), border: Border.all(color: Colors.white.withOpacity(.18))), child: Icon(icon, color: Colors.white, size: 25)),
      const SizedBox(width: 13),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(eyebrow, style: const TextStyle(color: Color(0xFFDCE8FF), fontSize: 9, letterSpacing: 1.3, fontWeight: FontWeight.w900)),
        const SizedBox(height: 4),
        Text(title, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
        const SizedBox(height: 4),
        Text(subtitle, style: const TextStyle(color: Color(0xFFDCE8FF), fontSize: 10, height: 1.4)),
      ])),
      const SizedBox(width: 6),
      const Icon(Icons.auto_awesome_rounded, color: Color(0xFFBBD0FF), size: 22),
    ]),
  );
}
