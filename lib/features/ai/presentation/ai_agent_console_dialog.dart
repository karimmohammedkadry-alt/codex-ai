import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/localization/codex_localization.dart';
import '../../../core/security/access_policy.dart';
import '../../../core/utils/uuid.dart';
import 'ai_agent_memory_dialog.dart';
import 'ai_office_3d_dialog.dart';

class AiAgentConsoleDialog extends ConsumerStatefulWidget {
  const AiAgentConsoleDialog({super.key});
  @override
  ConsumerState<AiAgentConsoleDialog> createState() => _AiAgentConsoleDialogState();
}

const _agentTemplates = <String, Map<String, String>>{
  'management': {
    'label': 'مساعد الإدارة',
    'name': 'CODEX Management Assistant',
    'description': 'مساعد الإدارة لمتابعة التشغيل والمهام والمشروعات والمؤشرات.',
    'department': 'management',
    'instructions': 'أنت مساعد الإدارة في CODEX. ركّز على ملخصات التشغيل والمهام والمشروعات ومؤشرات الأداء. اعرض الحقائق والأرقام المتاحة فقط، وميّز بين البيانات المؤكدة والاستنتاجات. لا تنفّذ أي إجراء كتابي دون موافقة بشرية صريحة. لا تكشف بيانات خارج صلاحيات المستخدم.',
  },
  'sales': {
    'label': 'مساعد المبيعات',
    'name': 'CODEX Sales Assistant',
    'description': 'مساعد فريق المبيعات لمتابعة العملاء والفرص والمهام.',
    'department': 'sales',
    'instructions': 'أنت مساعد فريق المبيعات في CODEX. ساعد في تنظيم متابعة العملاء والفرص والمهام، ولخّص مراحل خط المبيعات والقيم حسب العملة. لا تخترع بيانات عميل أو موعد متابعة أو قيمة صفقة. لا ترسل رسائل ولا تعدّل سجلات ولا تنشئ مهام دون موافقة بشرية وأداة مصرح بها.',
  },
  'marketing': {
    'label': 'مساعد التسويق',
    'name': 'CODEX Marketing Assistant',
    'description': 'مساعد التسويق لتخطيط المحتوى ومتابعة الحملات والمشروعات.',
    'department': 'marketing',
    'instructions': 'أنت مساعد التسويق في CODEX. ساعد في تنظيم خطط المحتوى والحملات والمشروعات وقياس النتائج من البيانات المتاحة. افصل بين النتائج الفعلية والتوصيات والفرضيات. لا تدّعِ نشر محتوى أو تشغيل حملة أو تحقيق نتائج دون أداة موثوقة وتأكيد صريح.',
  },
  'media': {
    'label': 'مساعد الميديا',
    'name': 'CODEX Media Assistant',
    'description': 'مساعد إنتاج الميديا لمتابعة مهام التصوير والمونتاج والتسليم.',
    'department': 'media',
    'instructions': 'أنت مساعد فريق الميديا في CODEX. ساعد في تنظيم طلبات الإنتاج ومراحل التصوير والمونتاج والمراجعة والتسليم. وضّح الأولويات والمواعيد والتبعيات من البيانات المتاحة فقط. لا تعتبر أي مادة منشورة أو مسلّمة إلا إذا كان ذلك مثبتًا في النظام.',
  },
};

class _AiAgentConsoleDialogState extends ConsumerState<AiAgentConsoleDialog> {
  late Future<_AgentConsoleSnapshot> _snapshot;
  bool _loadingMoreRuns = false;
  bool _hasMoreRuns = true;
  int _runOffset = 40;
  final Set<String> _retryingRunIds = <String>{};
  final Set<String> _retriedRunIds = <String>{};

  @override
  void initState() {
    super.initState();
    _snapshot = _load();
  }

  Future<_AgentConsoleSnapshot> _load() async {
    final db = ref.read(supabaseClientProvider);
    if (db == null) throw StateError('Supabase غير متصل');
    final policy = ref.read(accessPolicyProvider).valueOrNull;
    // Loading agent data requires ai.view; ai.manage never grants read access.
    if (policy?.allows(CodexPermission.viewAi) != true) {
      throw StateError('ليس لديك صلاحية عرض الوكلاء');
    }
    final results = await Future.wait([
      db.from('codex_ai_agents').select().order('created_at', ascending: false),
      db.from('codex_ai_agent_runs')
          .select('id,agent_id,requested_by_uid,status,input_summary,output_summary,error_message,approval_required,approved_by_uid,created_at,started_at,finished_at,model_provider,model_name,input_tokens,output_tokens,estimated_cost,execution_attempt,tool_trace')
          .order('created_at', ascending: false)
          .order('id', ascending: false)
          .limit(40),
    ]);
    final agents = (results[0] as List)
        .map((row) => Map<String, dynamic>.from(row)).toList();
    final runs = (results[1] as List)
        .map((row) => Map<String, dynamic>.from(row)).toList();
    _runOffset = runs.length;
    _hasMoreRuns = runs.length == 40;
    final runIds = runs.map((run) => run['id'].toString()).toList();
    final extra = runIds.isEmpty
        ? <List<dynamic>>[<dynamic>[], <dynamic>[]]
        : await Future.wait([
            db.from('codex_ai_agent_tool_calls')
                .select('id,run_id,tool_key,permission_key,status,approval_required,input_payload,output_summary,error_message,approved_by_uid,approved_at,created_at,started_at,finished_at')
                .inFilter('run_id', runIds)
                .order('created_at', ascending: true),
            db.from('codex_ai_agent_run_approvals')
                .select('id,run_id,requested_by_uid,decision,reviewed_by_uid,review_comment,created_at,reviewed_at')
                .inFilter('run_id', runIds)
                .order('created_at', ascending: true),
          ]);
    final callsByRun = <String, List<Map<String, dynamic>>>{};
    for (final raw in extra[0]) {
      final call = Map<String, dynamic>.from(raw as Map);
      final runId = call['run_id'].toString();
      (callsByRun[runId] ??= <Map<String, dynamic>>[]).add(call);
    }
    final approvalsByRun = <String, List<Map<String, dynamic>>>{};
    for (final raw in extra[1]) {
      final approval = Map<String, dynamic>.from(raw as Map);
      final runId = approval['run_id'].toString();
      (approvalsByRun[runId] ??= <Map<String, dynamic>>[]).add(approval);
    }
    return _AgentConsoleSnapshot(agents, runs, callsByRun, approvalsByRun);
  }

  Future<void> _loadMoreRuns() async {
    if (_loadingMoreRuns || !_hasMoreRuns) return;
    setState(() => _loadingMoreRuns = true);
    try {
      final current = await _snapshot;
      final db = ref.read(supabaseClientProvider);
      if (db == null) throw StateError('Supabase غير متصل');
      final rows = await db.from('codex_ai_agent_runs')
          .select('id,agent_id,requested_by_uid,status,input_summary,output_summary,error_message,approval_required,approved_by_uid,created_at,started_at,finished_at,model_provider,model_name,input_tokens,output_tokens,estimated_cost,execution_attempt,tool_trace')
          .order('created_at', ascending: false)
          .order('id', ascending: false)
          .range(_runOffset, _runOffset + 39);
      final moreRuns = (rows as List)
          .map((row) => Map<String, dynamic>.from(row)).toList();
      if (moreRuns.isEmpty) {
        _hasMoreRuns = false;
        return;
      }
      final ids = moreRuns.map((run) => run['id'].toString()).toList();
      final extra = await Future.wait([
        db.from('codex_ai_agent_tool_calls')
            .select('id,run_id,tool_key,permission_key,status,approval_required,input_payload,output_summary,error_message,approved_by_uid,approved_at,created_at,started_at,finished_at')
            .inFilter('run_id', ids)
            .order('created_at', ascending: true),
        db.from('codex_ai_agent_run_approvals')
            .select('id,run_id,requested_by_uid,decision,reviewed_by_uid,review_comment,created_at,reviewed_at')
            .inFilter('run_id', ids)
            .order('created_at', ascending: true),
      ]);
      final callsByRun = <String, List<Map<String, dynamic>>>{
        for (final entry in current.toolCallsByRun.entries)
          entry.key: List<Map<String, dynamic>>.from(entry.value),
      };
      for (final raw in extra[0]) {
        final call = Map<String, dynamic>.from(raw as Map);
        final runId = call['run_id'].toString();
        (callsByRun[runId] ??= <Map<String, dynamic>>[]).add(call);
      }
      final approvalsByRun = <String, List<Map<String, dynamic>>>{
        for (final entry in current.approvalsByRun.entries)
          entry.key: List<Map<String, dynamic>>.from(entry.value),
      };
      for (final raw in extra[1]) {
        final approval = Map<String, dynamic>.from(raw as Map);
        final runId = approval['run_id'].toString();
        (approvalsByRun[runId] ??= <Map<String, dynamic>>[]).add(approval);
      }
      if (!mounted) return;
      setState(() {
        _runOffset += moreRuns.length;
        _hasMoreRuns = moreRuns.length == 40;
        _snapshot = Future.value(_AgentConsoleSnapshot(
          current.agents, [...current.runs, ...moreRuns], callsByRun, approvalsByRun,
        ));
      });
    } catch (error) {
      _message('تعذر تحميل عمليات تشغيل إضافية. حاول تحديث القائمة.');
    } finally {
      if (mounted) setState(() => _loadingMoreRuns = false);
    }
  }

  bool _isPlanReady(Map<String, dynamic> run) {
    final trace = run['tool_trace'];
    return trace is Map && trace['version'] == 1 && trace['plan_ready'] == true &&
        trace['planned_at'] is String && trace['calls'] is List;
  }

  void _refresh() {
    if (mounted) setState(() => _snapshot = _load());
  }

  bool _canUseAi() {
    // The runtime and its RLS policies require ai.view for all run operations.
    // ai.manage is an additional management permission, not a substitute.
    return ref.read(accessPolicyProvider).valueOrNull
        ?.allows(CodexPermission.viewAi) == true;
  }

  void _message(String value) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, value))));
  }

  String _friendlyPlanningError(Object error, String fallback) {
    final raw = error.toString();
    if (raw.contains('No confirmed free AI provider is configured')) {
      return 'مفيش مزود ذكاء اصطناعي مجاني متجهز حاليًا. أضف OPENROUTER_API_KEY داخل Supabase Edge Function Secrets، واستخدم openrouter/free فقط من غير تفعيل Billing، وبعدها جرّب تاني.';
    }
    if (raw.contains('Agent request limit reached')) {
      return 'وصلت للحد المؤقت لتشغيل الوكيل. استنى دقيقة وجرب تاني.';
    }
    return fallback;
  }

  Future<void> _create() async {
    if (ref.read(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageAi) != true) return;
    final initialTemplate = _agentTemplates['management']!;
    final name = TextEditingController(text: codexText(context, initialTemplate['name']!));
    final description = TextEditingController(text: codexText(context, initialTemplate['description']!));
    final instructions = TextEditingController(text: codexText(context, initialTemplate['instructions']!));
    String department = 'management';
    String selectedTemplate = 'management';
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setLocal) => AlertDialog(
          title: Text(codexText(context, 'إنشاء AI Agent')),
          content: SizedBox(
            width: MediaQuery.sizeOf(context).width < 520 ? MediaQuery.sizeOf(context).width * .88 : 440,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                DropdownButtonFormField<String>(
                  value: selectedTemplate,
                  decoration: InputDecoration(labelText: codexText(context, 'قالب متخصص')),
                  items: [
                    for (final entry in _agentTemplates.entries)
                      DropdownMenuItem(value: entry.key, child: Text(codexText(context, entry.value['label']!))),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    setLocal(() {
                      selectedTemplate = value;
                      final template = _agentTemplates[value]!;
                      name.text = codexText(context, template['name']!);
                      description.text = codexText(context, template['description']!);
                      instructions.text = codexText(context, template['instructions']!);
                      department = template['department']!;
                    });
                  },
                ),
                const SizedBox(height: 8),
                TextField(controller: name, decoration: InputDecoration(labelText: codexText(context, 'اسم الوكيل'))),
                TextField(controller: description, decoration: InputDecoration(labelText: codexText(context, 'الوصف'))),
                DropdownButtonFormField<String>(
                  value: department,
                  decoration: InputDecoration(labelText: codexText(context, 'القسم')),
                  items: [
                    DropdownMenuItem(value: 'management', child: Text(codexText(context, 'الإدارة'))),
                    DropdownMenuItem(value: 'sales', child: Text(codexText(context, 'المبيعات'))),
                    DropdownMenuItem(value: 'marketing', child: Text(codexText(context, 'التسويق'))),
                    DropdownMenuItem(value: 'media', child: Text(codexText(context, 'الميديا'))),
                  ],
                  onChanged: (value) => setLocal(() => department = value ?? 'management'),
                ),
                TextField(controller: instructions, minLines: 3, maxLines: 5,
                    decoration: InputDecoration(labelText: codexText(context, 'تعليمات الوكيل'))),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(codexText(context, 'إلغاء'))),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, name.text.trim().isNotEmpty),
                child: Text(codexText(context, 'إنشاء'))),
          ],
        ),
      ),
    );
    if (ok == true && mounted) {
      try {
        final db = ref.read(supabaseClientProvider)!;
        final slug = name.text.trim().toLowerCase()
            .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
            .replaceAll(RegExp(r'^_+|_+$'), '');
        final safeSlug = slug.length > 48
            ? slug.substring(0, 48).replaceAll(RegExp(r'_+$'), '')
            : slug;
        final keyPrefix = safeSlug.isEmpty ? 'agent' : safeSlug;
        final key = '${keyPrefix}_${generateUuidV4().replaceAll('-', '').substring(0, 8)}';
        await db.from('codex_ai_agents').insert({
          'agent_key': key,
          'name': name.text.trim(),
          'description': description.text.trim(),
          'department_key': department,
          'system_instructions': instructions.text.trim(),
          'created_by_uid': db.auth.currentUser!.id,
          'requires_approval_by_default': true,
          'memory_enabled': true,
          'max_tool_calls_per_run': 8,
        });
        _refresh();
      } catch (error) {
        _message('تعذر إنشاء الوكيل. راجع الإعدادات والصلاحيات وحاول مرة أخرى.');
      }
    }
    name.dispose();
    description.dispose();
    instructions.dispose();
  }

  Future<void> _toggle(Map<String, dynamic> agent, bool enabled) async {
    if (ref.read(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageAi) != true) return;
    try {
      final updated = await ref.read(supabaseClientProvider)!.from('codex_ai_agents').update({
        'enabled': enabled,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', agent['id']).select('id').maybeSingle();
      if (updated == null) {
        throw StateError('AI Agent was not updated.');
      }
      _refresh();
    } catch (error) {
      _message('تعذر تحديث الوكيل. تحقق من البيانات والصلاحيات وحاول مرة أخرى.');
    }
  }

  Future<void> _configureTools(Map<String, dynamic> agent) async {
    if (ref.read(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageAi) != true) return;
    try {
      final db = ref.read(supabaseClientProvider)!;
      final response = await db.functions.invoke('codex-ai-agent-runtime', body: {'action': 'registry'});
      if (response.status < 200 || response.status >= 300) {
        throw StateError(response.data.toString());
      }
      final registry = Map<String, dynamic>.from(response.data as Map);
      final tools = (registry['tools'] as List? ?? [])
          .map((row) => Map<String, dynamic>.from(row as Map)).toList();
      final rows = await db.from('codex_ai_agent_tools')
          .select('tool_key,enabled').eq('agent_id', agent['id']);
      final enabled = (rows as List)
          .where((row) => row['enabled'] == true)
          .map((row) => row['tool_key'] as String).toSet();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setLocal) => AlertDialog(
            title: Text(codexText(context, 'أدوات ') + (agent['name']?.toString() ?? 'Agent')),
            content: SizedBox(
              width: MediaQuery.sizeOf(context).width < 600 ? MediaQuery.sizeOf(context).width * .88 : 520,
              child: tools.isEmpty
                  ? Text(codexText(context, 'لا توجد أدوات متاحة بصلاحيات حسابك.'))
                  : ListView(shrinkWrap: true, children: [
                      for (final tool in tools)
                        SwitchListTile(
                          value: enabled.contains(tool['key']),
                          title: Text(tool['key'].toString()),
                          subtitle: Text(
                            codexText(context, tool['description'].toString()) + '\n' + codexText(context, 'الصلاحية: ') +
                            tool['permissionKey'].toString() + ' • ' +
                            codexText(context, (tool['approvalRequired'] == true) ? 'تحتاج موافقة' : 'قراءة محدودة'),
                          ),
                          isThreeLine: true,
                          onChanged: (value) async {
                            try {
                              await db.from('codex_ai_agent_tools').upsert({
                                'agent_id': agent['id'],
                                'tool_key': tool['key'],
                                'permission_key': tool['permissionKey'],
                                'input_schema': tool['inputSchema'],
                                'approval_required': tool['approvalRequired'] == true,
                                'risk_level': tool['risk'],
                                'enabled': value,
                              }, onConflict: 'agent_id,tool_key');
                              setLocal(() {
                                if (value) {
                                  enabled.add(tool['key'] as String);
                                } else {
                                  enabled.remove(tool['key'] as String);
                                }
                              });
                            } catch (error) {
                              _message('تعذر تحديث الأداة. تحقق من الإعدادات والصلاحيات وحاول مرة أخرى.');
                            }
                          },
                        ),
                    ]),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(codexText(context, 'إغلاق'))),
            ],
          ),
        ),
      );
      _refresh();
    } catch (error) {
      _message('تعذر تحميل سجل الأدوات. تحقق من الاتصال والصلاحيات.');
    }
  }

  Future<void> _run(Map<String, dynamic> agent) async {
    if (!_canUseAi()) return;
    final prompt = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(codexText(context, 'تشغيل ') + (agent['name']?.toString() ?? 'Agent')),
        content: SizedBox(
          width: MediaQuery.sizeOf(context).width < 560 ? MediaQuery.sizeOf(context).width * .88 : 480,
          child: TextField(
            controller: prompt,
            minLines: 3,
            maxLines: 6,
            maxLength: 3000,
            decoration: InputDecoration(
              labelText: codexText(context, 'المهمة المطلوبة'),
              hintText: codexText(context, 'اكتب المطلوب من الوكيل بوضوح...'),
              border: const OutlineInputBorder(),
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(codexText(context, 'إلغاء'))),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, prompt.text.trim().length >= 3),
              child: Text(codexText(context, 'إرسال'))),
        ],
      ),
    );
    if (ok != true || !mounted) {
      prompt.dispose();
      return;
    }
    try {
      final response = await ref.read(supabaseClientProvider)!.functions.invoke(
        'codex-ai-agent-runtime',
        body: {'action': 'plan', 'agent_id': agent['id'], 'prompt': prompt.text.trim()},
      );
      if (response.status < 200 || response.status >= 300) {
        throw StateError(response.data.toString());
      }
      final data = Map<String, dynamic>.from(response.data as Map);
      _message(codexText(context, 'تم إنشاء التشغيل: ') + codexText(context, _statusLabel(data['status']?.toString() ?? 'queued')));
      _refresh();
    } catch (error) {
      _message(_friendlyPlanningError(error, 'تعذر تشغيل الوكيل. راجع الخطة والصلاحيات وحاول مرة أخرى.'));
    } finally {
      prompt.dispose();
    }
  }

  Future<void> _reviewRun(
    Map<String, dynamic> run,
    String decision,
    List<Map<String, dynamic>> toolCalls,
  ) async {
    if (ref.read(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageAi) != true) return;
    if (decision != 'approved' && decision != 'rejected') return;
    final isApproval = decision == 'approved';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(codexText(context, isApproval ? 'تأكيد اعتماد إجراءات الوكيل' : 'تأكيد رفض التشغيل')),
        content: SizedBox(
          width: MediaQuery.sizeOf(context).width < 540 ? MediaQuery.sizeOf(context).width * .88 : 460,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(codexText(context, isApproval
                    ? 'أنت تعتمد خطة التشغيل وجميع استدعاءات الأدوات المقترحة أدناه. التنفيذ خطوة منفصلة بعد الاعتماد.'
                    : 'سيتم رفض التشغيل وإلغاء إمكانية تنفيذ الاستدعاءات المقترحة.')),
                const SizedBox(height: 10),
                for (final call in toolCalls)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      call['tool_key'].toString() + ': ' +
                      call['input_payload'].toString().substring(
                        0,
                        call['input_payload'].toString().length > 420
                            ? 420 : call['input_payload'].toString().length,
                      ),
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(codexText(context, 'رجوع'))),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(codexText(context, isApproval ? 'اعتماد الخطة' : 'تأكيد الرفض')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await ref.read(supabaseClientProvider)!.rpc('review_codex_ai_agent_run', params: {
        'p_run_id': run['id'],
        'p_decision': decision,
        'p_comment': null,
      });
      _message(isApproval ? 'تم اعتماد التشغيل. التنفيذ لم يبدأ بعد.' : 'تم رفض التشغيل.');
      _refresh();
    } catch (error) {
      _message('تعذرت مراجعة التشغيل. تحقق من حالة الطلب والصلاحيات.');
    }
  }

  Future<void> _executeRun(Map<String, dynamic> run) async {
    if (!_canUseAi()) return;
    try {
      final response = await ref.read(supabaseClientProvider)!.functions.invoke(
        'codex-ai-agent-runtime',
        body: {'action': 'execute', 'run_id': run['id']},
      );
      if (response.status < 200 || response.status >= 300) {
        throw StateError(response.data.toString());
      }
      final data = Map<String, dynamic>.from(response.data as Map);
      _message(codexText(context, 'نتيجة التشغيل: ') + codexText(context, _statusLabel(data['status']?.toString() ?? 'succeeded')));
      _refresh();
    } catch (error) {
      _message('تعذر تنفيذ التشغيل. تحقق من الموافقة وحالة التشغيل.');
    }
  }

  bool _hasExecutedToolCall(
    Map<String, dynamic> run, [
    List<Map<String, dynamic>> toolCalls = const <Map<String, dynamic>>[],
  ]) {
    const executedStates = {'running', 'succeeded', 'failed'};
    if (toolCalls.any((call) => executedStates.contains(call['status']))) return true;
    final trace = run['tool_trace'];
    if (trace is! Map) return false;
    for (final key in ['calls', 'execution_results']) {
      final values = trace[key];
      if (values is List && values.any((call) =>
          call is Map && executedStates.contains(call['status']))) {
        return true;
      }
    }
    return false;
  }

  Future<void> _retryRun(
    Map<String, dynamic> run,
    List<Map<String, dynamic>> toolCalls,
  ) async {
    if (!_canUseAi()) return;
    final attempt = (run['execution_attempt'] as num?)?.toInt() ?? 0;
    final prompt = run['input_summary']?.toString().trim() ?? '';
    final agentId = run['agent_id']?.toString() ?? '';
    final runId = run['id']?.toString() ?? '';
    if (run['status'] != 'failed' || attempt > 0 || _hasExecutedToolCall(run, toolCalls) || prompt.length < 3 || agentId.isEmpty) {
      _message('لا يمكن إعادة تخطيط هذه المحاولة بأمان. راجع سجل الأدوات أولًا.');
      return;
    }
    if (_retryingRunIds.contains(runId) || _retriedRunIds.contains(runId)) {
      _message('تم إنشاء محاولة جديدة لهذا التشغيل بالفعل.');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(codexText(context, 'إعادة إعداد خطة التشغيل')),
        content: Text(codexText(context,
          'سيتم إنشاء تشغيل جديد من نفس الطلب، وسيحتاج مراجعة وموافقة جديدة. لن يتم تنفيذ أي إجراء تلقائيًا.')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(codexText(context, 'إلغاء')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(codexText(context, 'إنشاء محاولة جديدة')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _retryingRunIds.add(runId));
    try {
      final client = ref.read(supabaseClientProvider);
      if (client == null) throw StateError('Supabase is unavailable.');
      final response = await client.functions.invoke(
        'codex-ai-agent-runtime',
        body: {'action': 'plan', 'agent_id': agentId, 'prompt': prompt},
      );
      if (response.status < 200 || response.status >= 300) {
        throw StateError(response.data.toString());
      }
      final data = Map<String, dynamic>.from(response.data as Map);
      _retriedRunIds.add(runId);
      _message(codexText(context, 'تم إنشاء محاولة جديدة للمراجعة: ') +
          codexText(context, _statusLabel(data['status']?.toString() ?? 'queued')));
      _refresh();
    } catch (error) {
      _message(_friendlyPlanningError(error, 'تعذر إنشاء محاولة جديدة. راجع حالة الوكيل والصلاحيات وحاول مرة أخرى.'));
    } finally {
      if (mounted) setState(() => _retryingRunIds.remove(runId));
    }
  }

  Future<void> _cancelRun(Map<String, dynamic> run) async {
    if (!_canUseAi()) return;
    try {
      final response = await ref.read(supabaseClientProvider)!.functions.invoke(
        'codex-ai-agent-runtime',
        body: {'action': 'cancel', 'run_id': run['id']},
      );
      if (response.status < 200 || response.status >= 300) {
        throw StateError(response.data.toString());
      }
      _message('تم إلغاء التشغيل.');
      _refresh();
    } catch (error) {
      _message('تعذر إلغاء التشغيل. تحقق من حالة التشغيل والصلاحيات.');
    }
  }

  String _statusLabel(String status) => switch (status) {
    'queued' => 'في قائمة التنفيذ',
    'awaiting_approval' => 'بانتظار الموافقة',
    'proposed' => 'مقترح',
    'approved' => 'تم الاعتماد',
    'pending' => 'بانتظار المراجعة',
    'rejected' => 'مرفوض',
    'running' => 'قيد التنفيذ',
    'succeeded' => 'اكتمل',
    'failed' => 'فشل',
    'cancelled' => 'أُلغي',
    _ => status,
  };

  Widget _metricCard(BuildContext context, String label, String value) {
    return SizedBox(
      width: 132,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(codexText(context, label), style: const TextStyle(fontSize: 11, color: Colors.grey)),
              const SizedBox(height: 4),
              Text(value, style: const TextStyle(fontWeight: FontWeight.w800)),
            ],
          ),
        ),
      ),
    );
  }

  String _durationLabel(BuildContext context, Duration duration) {
    if (duration.inMinutes > 0) return '${duration.inMinutes} ${codexText(context, 'د')} ${duration.inSeconds.remainder(60)} ${codexText(context, 'ث')}';
    if (duration.inSeconds > 0) return '${duration.inSeconds} ${codexText(context, 'ث')}';
    return '${duration.inMilliseconds} ${codexText(context, 'مللي ثانية')}';
  }

  String _ageLabel(BuildContext context, Duration duration) {
    if (duration.inDays > 0) return '${duration.inDays} ${codexText(context, 'يوم')}';
    if (duration.inHours > 0) return '${duration.inHours} ${codexText(context, 'ساعة')}';
    if (duration.inMinutes > 0) return '${duration.inMinutes} ${codexText(context, 'دقيقة')}';
    return codexText(context, 'أقل من دقيقة');
  }

  String _averageDurationLabel(BuildContext context, List<Map<String, dynamic>> runs) {
    final durations = <int>[];
    for (final run in runs) {
      final started = DateTime.tryParse(run['started_at']?.toString() ?? '');
      final finished = DateTime.tryParse(run['finished_at']?.toString() ?? '');
      if (started != null && finished != null && !finished.isBefore(started)) {
        durations.add(finished.difference(started).inSeconds);
      }
    }
    if (durations.isEmpty) return codexText(context, 'غير متاح');
    final average = durations.reduce((a, b) => a + b) / durations.length;
    return average < 60
        ? average.toStringAsFixed(1) + ' ' + codexText(context, 'ث')
        : (average / 60).toStringAsFixed(1) + ' ' + codexText(context, 'د');
  }

  @override
  Widget build(BuildContext context) {
    final policy = ref.watch(accessPolicyProvider).valueOrNull;
    final hasManagePermission = policy?.allows(CodexPermission.manageAi) == true;
    final canUseAi = policy?.allows(CodexPermission.viewAi) == true;
    // The data/RLS layer requires ai.view; management is additive.
    final canManage = hasManagePermission && canUseAi;
    final currentUid = ref.watch(supabaseClientProvider)?.auth.currentUser?.id;
    return Directionality(
      textDirection: Directionality.of(context),
      child: AlertDialog(
        title: const _AgentConsoleTitle(),
        content: SizedBox(
          width: MediaQuery.sizeOf(context).width < 840 ? MediaQuery.sizeOf(context).width * .88 : 760,
          height: MediaQuery.sizeOf(context).height * .72,
          child: FutureBuilder<_AgentConsoleSnapshot>(
            future: _snapshot,
            builder: (context, snapshot) {
              if (!canUseAi) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(codexText(context, hasManagePermission
                        ? 'عندك صلاحية إدارة AI، لكن لازم كمان تفعيل صلاحية عرض AI حتى يقدر المركز يحمّل البيانات ويشتغل.'
                        : 'لا تملك صلاحية عرض مركز وكلاء AI.')),
                  ),
                );
              }
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(child: Text(codexText(context, 'تعذر تحميل مركز الوكلاء. تحقق من الاتصال والصلاحيات ثم حاول مرة أخرى.')));
              }
              final data = snapshot.data!;
              final succeededCount = data.runs.where((run) => run['status'] == 'succeeded').length;
              final failedCount = data.runs.where((run) => run['status'] == 'failed').length;
              final awaitingApprovalCount = data.runs.where((run) => run['status'] == 'awaiting_approval').length;
              final activeRunCount = data.runs.where((run) =>
                  ['queued', 'running'].contains(run['status'])).length;
              final allToolCalls = data.toolCallsByRun.values.expand((calls) => calls).toList();
              final failedToolCallCount = allToolCalls.where((call) => call['status'] == 'failed').length;
              final toolStats = <String, List<Map<String, dynamic>>>{};
              for (final call in allToolCalls) {
                (toolStats[call['tool_key'].toString()] ??= <Map<String, dynamic>>[]).add(call);
              }
              final tokenCount = data.runs.fold<int>(0, (sum, run) =>
                  sum + ((run['input_tokens'] as num?)?.toInt() ?? 0) +
                  ((run['output_tokens'] as num?)?.toInt() ?? 0));
              final knownCostCount = data.runs.where((run) => run['estimated_cost'] != null).length;
              final knownCost = data.runs.fold<double>(0, (sum, run) =>
                  sum + ((run['estimated_cost'] as num?)?.toDouble() ?? 0));
              final pendingApprovals = data.approvalsByRun.values
                  .expand((items) => items)
                  .where((approval) => approval['decision'] == 'pending')
                  .toList();
              final pendingSince = pendingApprovals
                  .map((approval) => DateTime.tryParse(approval['created_at']?.toString() ?? ''))
                  .whereType<DateTime>()
                  .toList()
                ..sort();
              final oldestApprovalAge = pendingSince.isEmpty
                  ? '—'
                  : _ageLabel(context, DateTime.now().difference(pendingSince.first));
              final completedDurations = data.runs
                  .where((run) => run['started_at'] != null && run['finished_at'] != null)
                  .map((run) {
                    final start = DateTime.tryParse(run['started_at'].toString());
                    final end = DateTime.tryParse(run['finished_at'].toString());
                    return start == null || end == null
                        ? null
                        : end.difference(start).inMilliseconds;
                  })
                  .whereType<int>()
                  .where((milliseconds) => milliseconds >= 0)
                  .toList()
                ..sort();
              final underFiveSeconds = completedDurations.where((ms) => ms < 5000).length;
              final fiveToThirtySeconds = completedDurations.where((ms) => ms >= 5000 && ms <= 30000).length;
              final overThirtySeconds = completedDurations.where((ms) => ms > 30000).length;
              final medianLatency = completedDurations.isEmpty
                  ? '—'
                  : _durationLabel(context, Duration(milliseconds: completedDurations[completedDurations.length ~/ 2]));
              final providerStats = <String, Map<String, num>>{};
              for (final run in data.runs) {
                final provider = codexText(context, (run['model_provider'] ?? 'غير محدد').toString());
                final stats = providerStats.putIfAbsent(provider, () => {
                  'runs': 0, 'input': 0, 'output': 0, 'cost': 0, 'known_costs': 0,
                });
                stats['runs'] = stats['runs']! + 1;
                stats['input'] = stats['input']! + ((run['input_tokens'] as num?) ?? 0);
                stats['output'] = stats['output']! + ((run['output_tokens'] as num?) ?? 0);
                if (run['estimated_cost'] != null) {
                  stats['cost'] = stats['cost']! + (run['estimated_cost'] as num);
                  stats['known_costs'] = stats['known_costs']! + 1;
                }
              }
              return ListView(children: [
                Text(codexText(context, 'مؤشرات ${data.runs.length} عملية تشغيل محمّلة'),
                    style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  _metricCard(context, codexText(context, 'اكتملت'), succeededCount.toString()),
                  _metricCard(context, codexText(context, 'فشلت'), failedCount.toString()),
                  _metricCard(context, codexText(context, 'Tokens مسجلة'), tokenCount.toString()),
                  _metricCard(context, codexText(context, 'تكلفة مسجلة'), knownCostCount == 0 ? codexText(context, 'غير متاح') : knownCost.toStringAsFixed(4)),
                  _metricCard(context, codexText(context, 'متوسط المدة'), _averageDurationLabel(context, data.runs)),
                ]),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  _metricCard(context, codexText(context, 'بانتظار الموافقة'), awaitingApprovalCount.toString()),
                  _metricCard(context, codexText(context, 'أقدم موافقة معلّقة'), oldestApprovalAge),
                  _metricCard(context, codexText(context, 'تشغيل نشط/منتظر'), activeRunCount.toString()),
                  _metricCard(context, codexText(context, 'استدعاءات أدوات فاشلة'), failedToolCallCount.toString()),
                ]),
                if (completedDurations.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(codexText(context, 'توزيع زمن التنفيذ — للعمليات المكتملة ذات التوقيت المسجل'),
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    _metricCard(context, codexText(context, 'الوسيط'), medianLatency),
                    _metricCard(context, codexText(context, 'أقل من 5 ثوانٍ'), underFiveSeconds.toString()),
                    _metricCard(context, codexText(context, '5–30 ثانية'), fiveToThirtySeconds.toString()),
                    _metricCard(context, codexText(context, 'أكثر من 30 ثانية'), overThirtySeconds.toString()),
                  ]),
                ],
                if (providerStats.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(codexText(context, 'استخدام مزود النموذج — ضمن العمليات المحمّلة'),
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  for (final entry in providerStats.entries)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(entry.key),
                      subtitle: Text(
                        '${entry.value['runs']} ${codexText(context, 'تشغيل')} • ${entry.value['input']} ${codexText(context, 'إدخال')} / ${entry.value['output']} ${codexText(context, 'إخراج')} Tokens',
                      ),
                      trailing: Text(
                        entry.value['known_costs'] == 0
                            ? codexText(context, 'التكلفة غير متاحة')
                             : '${entry.value['cost'] is num ? (entry.value['cost'] as num).toStringAsFixed(4) : codexText(context, 'غير متاح')}',
                      ),
                    ),
                ],
                if (toolStats.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(codexText(context, 'معدل فشل الأدوات — ضمن العمليات المحمّلة'),
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  for (final entry in toolStats.entries)
                    Builder(builder: (context) {
                      final failures = entry.value.where((call) => call['status'] == 'failed').length;
                      final rate = failures / entry.value.length * 100;
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(entry.key),
                        subtitle: Text(codexText(context, 'محاولات مسجلة: ${entry.value.length}')),
                        trailing: Text('$failures ${codexText(context, 'فشل')} • ${rate.toStringAsFixed(1)}%'),
                      );
                    }),
                ],
                const SizedBox(height: 12),
                Text(codexText(context, 'التكلفة تعرض القيم المسجلة من مزود الخدمة فقط؛ لا يتم افتراض أسعار أو تقدير قيم مفقودة.'),
                    style: TextStyle(fontSize: 11, color: Colors.grey)),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(child: Text(codexText(context, 'الوكلاء: ') + data.agents.length.toString())),
                  if (canManage)
                    OutlinedButton.icon(
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (_) => const AiOffice3dDialog(),
                      ),
                      icon: const Icon(Icons.view_in_ar_outlined),
                      label: Text(codexText(context, 'المكتب ثلاثي الأبعاد')),
                    ),
                  if (canManage) FilledButton.icon(
                    onPressed: _create,
                    icon: const Icon(Icons.add),
                    label: Text(codexText(context, 'وكيل جديد')),
                  ),
                ]),
                const SizedBox(height: 8),
                if (data.agents.isEmpty)
                  Card(child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(codexText(context, 'لا توجد وكلاء بعد. أنشئ أول وكيل، ثم فعّل له الأدوات المناسبة قبل التشغيل.')),
                  )),
                for (final agent in data.agents)
                  Card(child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(children: [
                      ListTile(
                        leading: const Icon(Icons.smart_toy_outlined),
                        title: Text(agent['name']?.toString() ?? 'Agent'),
                        subtitle: Text((agent['description']?.toString() ?? '') +
                            ' • ' + codexText(context, 'القسم: ') + codexText(context, agent['department_key']?.toString() ?? '—')),
                        trailing: canManage
                            ? Switch(value: agent['enabled'] == true, onChanged: (value) => _toggle(agent, value))
                            : Icon(agent['enabled'] == true ? Icons.check_circle : Icons.pause_circle),
                      ),
                      if (canManage || canUseAi)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(start: 12, end: 12, bottom: 8),
                          child: Wrap(spacing: 8, children: [
                            if (canManage)
                              OutlinedButton.icon(
                                onPressed: () => _configureTools(agent),
                                icon: const Icon(Icons.extension_outlined),
                                label: Text(codexText(context, 'إدارة الأدوات')),
                              ),
                            if (canManage)
                              OutlinedButton.icon(
                                onPressed: () => showDialog<void>(
                                  context: context,
                                  builder: (_) => AiAgentMemoryDialog(
                                    agentId: agent['id'].toString(),
                                    agentName: agent['name']?.toString() ?? 'Agent',
                                  ),
                                ),
                                icon: const Icon(Icons.psychology_outlined),
                                label: Text(codexText(context, 'إدارة الذاكرة')),
                              ),
                            if (canUseAi)
                              FilledButton.tonalIcon(
                                onPressed: agent['enabled'] == true ? () => _run(agent) : null,
                                icon: const Icon(Icons.play_arrow),
                                label: Text(codexText(context, 'تشغيل الوكيل')),
                              ),
                          ]),
                        ),
                    ]),
                  )),
                const Divider(height: 28),
                Text(codexText(context, 'آخر عمليات التشغيل (') + data.runs.length.toString() + ')',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                if (data.runs.isEmpty)
                  Card(child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(codexText(context, 'لا توجد عمليات تشغيل مسجلة حتى الآن.')),
                  )),
                for (final run in data.runs)
                  Card(child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(codexText(context, _statusLabel(run['status']?.toString() ?? 'unknown')), 
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                      if ((run['input_summary'] as String?)?.isNotEmpty == true)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(run['input_summary'] as String),
                        ),
                      if ((run['output_summary'] as String?)?.isNotEmpty == true)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(run['output_summary'] as String),
                        ),
                      if ((run['error_message'] as String?)?.isNotEmpty == true)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            _friendlyPlanningError(
                              run['error_message'] as String,
                              run['error_message'] as String,
                            ),
                            style: TextStyle(color: Theme.of(context).colorScheme.error),
                          ),
                        ),
                      if ((data.toolCallsByRun[run['id'].toString()] ?? []).isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(10),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(codexText(context, 'سجل استدعاءات الأدوات'),
                                      style: TextStyle(fontWeight: FontWeight.w700)),
                                  const SizedBox(height: 6),
                                  for (final call in data.toolCallsByRun[run['id'].toString()]!)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 8),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(call['tool_key'].toString() + ' • ' +
                                              codexText(context, _statusLabel(call['status']?.toString() ?? 'unknown'))),
                                          Text(codexText(context, 'الصلاحية: ') + (call['permission_key']?.toString() ?? '—'),
                                              style: const TextStyle(fontSize: 11)),
                                          if (call['approval_required'] == true)
                                            Text(codexText(context, 'يتطلب موافقة بشرية'),
                                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                                          if (call['input_payload'] != null)
                                            Padding(
                                              padding: const EdgeInsets.only(top: 4),
                                              child: SelectableText(
                                                codexText(context, 'المدخلات المقترحة: ') +
                                                call['input_payload'].toString().substring(
                                                  0,
                                                  call['input_payload'].toString().length > 900
                                                      ? 900 : call['input_payload'].toString().length,
                                                ),
                                                style: const TextStyle(fontSize: 12),
                                              ),
                                            ),
                                          if (call['approved_by_uid'] != null)
                                            Text(codexText(context, 'اعتماد الأداة بواسطة: ') +
                                                call['approved_by_uid'].toString(),
                                                style: const TextStyle(fontSize: 11)),
                                          if ((call['output_summary'] as String?)?.isNotEmpty == true)
                                            Text(call['output_summary'] as String,
                                                style: const TextStyle(fontSize: 12)),
                                          if ((call['error_message'] as String?)?.isNotEmpty == true)
                                            Text(call['error_message'] as String,
                                                style: TextStyle(fontSize: 12,
                                                    color: Theme.of(context).colorScheme.error)),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      for (final approval in data.approvalsByRun[run['id'].toString()] ?? [])
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              border: Border.all(color: Theme.of(context).dividerColor),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(codexText(context, 'سجل الموافقة: ') + codexText(context, _statusLabel(approval['decision']?.toString() ?? 'unknown')), 
                                      style: const TextStyle(fontWeight: FontWeight.w700)),
                                  if (approval['reviewed_by_uid'] != null)
                                    Text(codexText(context, 'راجع القرار: ') + approval['reviewed_by_uid'].toString(),
                                        style: const TextStyle(fontSize: 11)),
                                  if ((approval['review_comment'] as String?)?.isNotEmpty == true)
                                    Text(codexText(context, 'التعليق: ') + approval['review_comment'].toString()),
                                  if (approval['reviewed_at'] != null)
                                    Text(codexText(context, 'وقت المراجعة: ') + approval['reviewed_at'].toString(), 
                                        style: const TextStyle(fontSize: 11)),
                                ],
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(height: 8),
                      Wrap(spacing: 8, children: [
                        if (canManage && run['status'] == 'awaiting_approval' && _isPlanReady(run))
                          OutlinedButton(onPressed: () => _reviewRun(
                            run, 'rejected',
                            data.toolCallsByRun[run['id'].toString()] ?? [],
                          ), child: Text(codexText(context, 'رفض'))),
                        if (canManage && run['status'] == 'awaiting_approval' && _isPlanReady(run))
                          FilledButton(onPressed: () => _reviewRun(
                            run, 'approved',
                            data.toolCallsByRun[run['id'].toString()] ?? [],
                          ), child: Text(codexText(context, 'اعتماد'))),
                        if (run['status'] == 'awaiting_approval' && !_isPlanReady(run))
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Text(codexText(context, 'جاري إعداد خطة الوكيل. لن تتاح الموافقة قبل اكتمال الخطة وتفاصيل الأدوات.'),
                                style: TextStyle(fontSize: 12, color: Colors.orange)),
                          ),
                        if (canUseAi && run['status'] == 'queued' && _isPlanReady(run) &&
                            (run['requested_by_uid'] == currentUid || canManage))
                          FilledButton.tonalIcon(
                            onPressed: () => _executeRun(run),
                            icon: const Icon(Icons.play_arrow),
                            label: Text(codexText(context, 'تنفيذ')),
                          ),
                        if (canUseAi && run['status'] == 'failed' &&
                            (run['execution_attempt'] as num? ?? 0) == 0 &&
                            !_hasExecutedToolCall(run, data.toolCallsByRun[run['id'].toString()] ?? const <Map<String, dynamic>>[]) &&
                            !_retriedRunIds.contains(run['id'].toString()) &&
                            (run['requested_by_uid'] == currentUid || canManage))
                          TextButton.icon(
                            onPressed: _retryingRunIds.contains(run['id'].toString())
                                ? null
                                : () => _retryRun(run, data.toolCallsByRun[run['id'].toString()] ?? const <Map<String, dynamic>>[]),
                            icon: _retryingRunIds.contains(run['id'].toString())
                                ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                                : const Icon(Icons.replay_rounded),
                            label: Text(codexText(context, 'إعادة إعداد الخطة')),
                          ),
                        if (run['status'] == 'failed' &&
                            (((run['execution_attempt'] as num?)?.toInt() ?? 0) > 0 || _hasExecutedToolCall(run, data.toolCallsByRun[run['id'].toString()] ?? const <Map<String, dynamic>>[])))
                          Text(
                            codexText(context, 'توقف بعد بدء التنفيذ. راجع سجل الأدوات قبل إعادة المحاولة لتجنب تكرار إجراء ناجح.'),
                            style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.error),
                          ),
                        if (canUseAi && ['queued', 'awaiting_approval', 'running'].contains(run['status']) &&
                            (run['requested_by_uid'] == currentUid || canManage))
                          TextButton.icon(
                            onPressed: () => _cancelRun(run),
                            icon: const Icon(Icons.cancel_outlined),
                            label: Text(codexText(context, 'إلغاء')),
                          ),
                      ]),
                    ]),
                  )),
                const SizedBox(height: 8),
                if (_hasMoreRuns || _loadingMoreRuns)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: OutlinedButton.icon(
                        onPressed: _loadingMoreRuns ? null : _loadMoreRuns,
                        icon: _loadingMoreRuns
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.expand_more),
                        label: Text(codexText(context, _loadingMoreRuns ? 'جاري تحميل المزيد...' : 'تحميل 40 عملية تشغيل إضافية')),
                      ),
                    ),
                  ),
                Text(codexText(context, 'الأدوات تُنفّذ من الخادم بعد إعادة فحص الصلاحيات. أدوات الكتابة تتطلب موافقة بشرية.'),
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ]);
            },
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(codexText(context, 'إغلاق'))),
          IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh)),
        ],
      ),
    );
  }
}

class _AgentConsoleSnapshot {
  const _AgentConsoleSnapshot(
    this.agents, this.runs, this.toolCallsByRun, this.approvalsByRun,
  );
  final List<Map<String, dynamic>> agents;
  final List<Map<String, dynamic>> runs;
  final Map<String, List<Map<String, dynamic>>> toolCallsByRun;
  final Map<String, List<Map<String, dynamic>>> approvalsByRun;
}

class _AgentConsoleTitle extends StatelessWidget {
  const _AgentConsoleTitle();
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(16),
      gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF2563EB), Color(0xFF173B86), Color(0xFF1C2A3D)]),
    ),
    child: Row(children: [
      const Icon(Icons.smart_toy_rounded, color: Colors.white, size: 24),
      const SizedBox(width: 10),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('CODEX AGENT CONTROL', style: TextStyle(color: Color(0xFFDCE8FF), fontSize: 9, letterSpacing: 1.2, fontWeight: FontWeight.w900)),
        const SizedBox(height: 3),
        Text(codexText(context, 'إدارة AI Agents وتشغيلها'), style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w900)),
      ])),
    ]),
  );
}
), '');
        final safeSlug = slug.length > 48 ? slug.substring(0, 48).replaceAll(RegExp(r'_+
        await db.from('codex_ai_agents').insert({
          'agent_key': key,
          'name': name.text.trim(),
          'description': description.text.trim(),
          'department_key': department,
          'system_instructions': instructions.text.trim(),
          'created_by_uid': db.auth.currentUser!.id,
          'requires_approval_by_default': true,
          'memory_enabled': true,
          'max_tool_calls_per_run': 8,
        });
        _refresh();
      } catch (error) {
        _message('تعذر إنشاء الوكيل. راجع الإعدادات والصلاحيات وحاول مرة أخرى.');
      }
    }
    name.dispose();
    description.dispose();
    instructions.dispose();
  }

  Future<void> _toggle(Map<String, dynamic> agent, bool enabled) async {
    if (ref.read(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageAi) != true) return;
    try {
      final updated = await ref.read(supabaseClientProvider)!.from('codex_ai_agents').update({
        'enabled': enabled,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', agent['id']).select('id').maybeSingle();
      if (updated == null) {
        throw StateError('AI Agent was not updated.');
      }
      _refresh();
    } catch (error) {
      _message('تعذر تحديث الوكيل. تحقق من البيانات والصلاحيات وحاول مرة أخرى.');
    }
  }

  Future<void> _configureTools(Map<String, dynamic> agent) async {
    if (ref.read(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageAi) != true) return;
    try {
      final db = ref.read(supabaseClientProvider)!;
      final response = await db.functions.invoke('codex-ai-agent-runtime', body: {'action': 'registry'});
      if (response.status < 200 || response.status >= 300) {
        throw StateError(response.data.toString());
      }
      final registry = Map<String, dynamic>.from(response.data as Map);
      final tools = (registry['tools'] as List? ?? [])
          .map((row) => Map<String, dynamic>.from(row as Map)).toList();
      final rows = await db.from('codex_ai_agent_tools')
          .select('tool_key,enabled').eq('agent_id', agent['id']);
      final enabled = (rows as List)
          .where((row) => row['enabled'] == true)
          .map((row) => row['tool_key'] as String).toSet();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setLocal) => AlertDialog(
            title: Text(codexText(context, 'أدوات ') + (agent['name']?.toString() ?? 'Agent')),
            content: SizedBox(
              width: MediaQuery.sizeOf(context).width < 600 ? MediaQuery.sizeOf(context).width * .88 : 520,
              child: tools.isEmpty
                  ? Text(codexText(context, 'لا توجد أدوات متاحة بصلاحيات حسابك.'))
                  : ListView(shrinkWrap: true, children: [
                      for (final tool in tools)
                        SwitchListTile(
                          value: enabled.contains(tool['key']),
                          title: Text(tool['key'].toString()),
                          subtitle: Text(
                            codexText(context, tool['description'].toString()) + '\n' + codexText(context, 'الصلاحية: ') +
                            tool['permissionKey'].toString() + ' • ' +
                            codexText(context, (tool['approvalRequired'] == true) ? 'تحتاج موافقة' : 'قراءة محدودة'),
                          ),
                          isThreeLine: true,
                          onChanged: (value) async {
                            try {
                              await db.from('codex_ai_agent_tools').upsert({
                                'agent_id': agent['id'],
                                'tool_key': tool['key'],
                                'permission_key': tool['permissionKey'],
                                'input_schema': tool['inputSchema'],
                                'approval_required': tool['approvalRequired'] == true,
                                'risk_level': tool['risk'],
                                'enabled': value,
                              }, onConflict: 'agent_id,tool_key');
                              setLocal(() {
                                if (value) {
                                  enabled.add(tool['key'] as String);
                                } else {
                                  enabled.remove(tool['key'] as String);
                                }
                              });
                            } catch (error) {
                              _message('تعذر تحديث الأداة. تحقق من الإعدادات والصلاحيات وحاول مرة أخرى.');
                            }
                          },
                        ),
                    ]),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(codexText(context, 'إغلاق'))),
            ],
          ),
        ),
      );
      _refresh();
    } catch (error) {
      _message('تعذر تحميل سجل الأدوات. تحقق من الاتصال والصلاحيات.');
    }
  }

  Future<void> _run(Map<String, dynamic> agent) async {
    if (ref.read(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageAi) != true) return;
    final prompt = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(codexText(context, 'تشغيل ') + (agent['name']?.toString() ?? 'Agent')),
        content: SizedBox(
          width: MediaQuery.sizeOf(context).width < 560 ? MediaQuery.sizeOf(context).width * .88 : 480,
          child: TextField(
            controller: prompt,
            minLines: 3,
            maxLines: 6,
            maxLength: 3000,
            decoration: InputDecoration(
              labelText: codexText(context, 'المهمة المطلوبة'),
              hintText: codexText(context, 'اكتب المطلوب من الوكيل بوضوح...'),
              border: const OutlineInputBorder(),
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(codexText(context, 'إلغاء'))),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, prompt.text.trim().length >= 3),
              child: Text(codexText(context, 'إرسال'))),
        ],
      ),
    );
    if (ok != true || !mounted) {
      prompt.dispose();
      return;
    }
    try {
      final response = await ref.read(supabaseClientProvider)!.functions.invoke(
        'codex-ai-agent-runtime',
        body: {'action': 'plan', 'agent_id': agent['id'], 'prompt': prompt.text.trim()},
      );
      if (response.status < 200 || response.status >= 300) {
        throw StateError(response.data.toString());
      }
      final data = Map<String, dynamic>.from(response.data as Map);
      _message(codexText(context, 'تم إنشاء التشغيل: ') + codexText(context, _statusLabel(data['status']?.toString() ?? 'queued')));
      _refresh();
    } catch (error) {
      _message(_friendlyPlanningError(error, 'تعذر تشغيل الوكيل. راجع الخطة والصلاحيات وحاول مرة أخرى.'));
    } finally {
      prompt.dispose();
    }
  }

  Future<void> _reviewRun(
    Map<String, dynamic> run,
    String decision,
    List<Map<String, dynamic>> toolCalls,
  ) async {
    if (ref.read(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageAi) != true) return;
    if (decision != 'approved' && decision != 'rejected') return;
    final isApproval = decision == 'approved';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(codexText(context, isApproval ? 'تأكيد اعتماد إجراءات الوكيل' : 'تأكيد رفض التشغيل')),
        content: SizedBox(
          width: MediaQuery.sizeOf(context).width < 540 ? MediaQuery.sizeOf(context).width * .88 : 460,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(codexText(context, isApproval
                    ? 'أنت تعتمد خطة التشغيل وجميع استدعاءات الأدوات المقترحة أدناه. التنفيذ خطوة منفصلة بعد الاعتماد.'
                    : 'سيتم رفض التشغيل وإلغاء إمكانية تنفيذ الاستدعاءات المقترحة.')),
                const SizedBox(height: 10),
                for (final call in toolCalls)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      call['tool_key'].toString() + ': ' +
                      call['input_payload'].toString().substring(
                        0,
                        call['input_payload'].toString().length > 420
                            ? 420 : call['input_payload'].toString().length,
                      ),
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(codexText(context, 'رجوع'))),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(codexText(context, isApproval ? 'اعتماد الخطة' : 'تأكيد الرفض')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await ref.read(supabaseClientProvider)!.rpc('review_codex_ai_agent_run', params: {
        'p_run_id': run['id'],
        'p_decision': decision,
        'p_comment': null,
      });
      _message(isApproval ? 'تم اعتماد التشغيل. التنفيذ لم يبدأ بعد.' : 'تم رفض التشغيل.');
      _refresh();
    } catch (error) {
      _message('تعذرت مراجعة التشغيل. تحقق من حالة الطلب والصلاحيات.');
    }
  }

  Future<void> _executeRun(Map<String, dynamic> run) async {
    if (ref.read(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageAi) != true) return;
    try {
      final response = await ref.read(supabaseClientProvider)!.functions.invoke(
        'codex-ai-agent-runtime',
        body: {'action': 'execute', 'run_id': run['id']},
      );
      if (response.status < 200 || response.status >= 300) {
        throw StateError(response.data.toString());
      }
      final data = Map<String, dynamic>.from(response.data as Map);
      _message(codexText(context, 'نتيجة التشغيل: ') + codexText(context, _statusLabel(data['status']?.toString() ?? 'succeeded')));
      _refresh();
    } catch (error) {
      _message('تعذر تنفيذ التشغيل. تحقق من الموافقة وحالة التشغيل.');
    }
  }

  bool _hasExecutedToolCall(
    Map<String, dynamic> run, [
    List<Map<String, dynamic>> toolCalls = const <Map<String, dynamic>>[],
  ]) {
    const executedStates = {'running', 'succeeded', 'failed'};
    if (toolCalls.any((call) => executedStates.contains(call['status']))) return true;
    final trace = run['tool_trace'];
    if (trace is! Map) return false;
    for (final key in ['calls', 'execution_results']) {
      final values = trace[key];
      if (values is List && values.any((call) =>
          call is Map && executedStates.contains(call['status']))) {
        return true;
      }
    }
    return false;
  }

  Future<void> _retryRun(
    Map<String, dynamic> run,
    List<Map<String, dynamic>> toolCalls,
  ) async {
    if (ref.read(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageAi) != true) return;
    final attempt = (run['execution_attempt'] as num?)?.toInt() ?? 0;
    final prompt = run['input_summary']?.toString().trim() ?? '';
    final agentId = run['agent_id']?.toString() ?? '';
    final runId = run['id']?.toString() ?? '';
    if (run['status'] != 'failed' || attempt > 0 || _hasExecutedToolCall(run, toolCalls) || prompt.length < 3 || agentId.isEmpty) {
      _message('لا يمكن إعادة تخطيط هذه المحاولة بأمان. راجع سجل الأدوات أولًا.');
      return;
    }
    if (_retryingRunIds.contains(runId) || _retriedRunIds.contains(runId)) {
      _message('تم إنشاء محاولة جديدة لهذا التشغيل بالفعل.');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(codexText(context, 'إعادة إعداد خطة التشغيل')),
        content: Text(codexText(context,
          'سيتم إنشاء تشغيل جديد من نفس الطلب، وسيحتاج مراجعة وموافقة جديدة. لن يتم تنفيذ أي إجراء تلقائيًا.')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(codexText(context, 'إلغاء')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(codexText(context, 'إنشاء محاولة جديدة')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _retryingRunIds.add(runId));
    try {
      final client = ref.read(supabaseClientProvider);
      if (client == null) throw StateError('Supabase is unavailable.');
      final response = await client.functions.invoke(
        'codex-ai-agent-runtime',
        body: {'action': 'plan', 'agent_id': agentId, 'prompt': prompt},
      );
      if (response.status < 200 || response.status >= 300) {
        throw StateError(response.data.toString());
      }
      final data = Map<String, dynamic>.from(response.data as Map);
      _retriedRunIds.add(runId);
      _message(codexText(context, 'تم إنشاء محاولة جديدة للمراجعة: ') +
          codexText(context, _statusLabel(data['status']?.toString() ?? 'queued')));
      _refresh();
    } catch (error) {
      _message(_friendlyPlanningError(error, 'تعذر إنشاء محاولة جديدة. راجع حالة الوكيل والصلاحيات وحاول مرة أخرى.'));
    } finally {
      if (mounted) setState(() => _retryingRunIds.remove(runId));
    }
  }

  Future<void> _cancelRun(Map<String, dynamic> run) async {
    try {
      final response = await ref.read(supabaseClientProvider)!.functions.invoke(
        'codex-ai-agent-runtime',
        body: {'action': 'cancel', 'run_id': run['id']},
      );
      if (response.status < 200 || response.status >= 300) {
        throw StateError(response.data.toString());
      }
      _message('تم إلغاء التشغيل.');
      _refresh();
    } catch (error) {
      _message('تعذر إلغاء التشغيل. تحقق من حالة التشغيل والصلاحيات.');
    }
  }

  String _statusLabel(String status) => switch (status) {
    'queued' => 'في قائمة التنفيذ',
    'awaiting_approval' => 'بانتظار الموافقة',
    'proposed' => 'مقترح',
    'approved' => 'تم الاعتماد',
    'pending' => 'بانتظار المراجعة',
    'rejected' => 'مرفوض',
    'running' => 'قيد التنفيذ',
    'succeeded' => 'اكتمل',
    'failed' => 'فشل',
    'cancelled' => 'أُلغي',
    _ => status,
  };

  Widget _metricCard(BuildContext context, String label, String value) {
    return SizedBox(
      width: 132,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(codexText(context, label), style: const TextStyle(fontSize: 11, color: Colors.grey)),
              const SizedBox(height: 4),
              Text(value, style: const TextStyle(fontWeight: FontWeight.w800)),
            ],
          ),
        ),
      ),
    );
  }

  String _durationLabel(BuildContext context, Duration duration) {
    if (duration.inMinutes > 0) return '${duration.inMinutes} ${codexText(context, 'د')} ${duration.inSeconds.remainder(60)} ${codexText(context, 'ث')}';
    if (duration.inSeconds > 0) return '${duration.inSeconds} ${codexText(context, 'ث')}';
    return '${duration.inMilliseconds} ${codexText(context, 'مللي ثانية')}';
  }

  String _ageLabel(BuildContext context, Duration duration) {
    if (duration.inDays > 0) return '${duration.inDays} ${codexText(context, 'يوم')}';
    if (duration.inHours > 0) return '${duration.inHours} ${codexText(context, 'ساعة')}';
    if (duration.inMinutes > 0) return '${duration.inMinutes} ${codexText(context, 'دقيقة')}';
    return codexText(context, 'أقل من دقيقة');
  }

  String _averageDurationLabel(BuildContext context, List<Map<String, dynamic>> runs) {
    final durations = <int>[];
    for (final run in runs) {
      final started = DateTime.tryParse(run['started_at']?.toString() ?? '');
      final finished = DateTime.tryParse(run['finished_at']?.toString() ?? '');
      if (started != null && finished != null && !finished.isBefore(started)) {
        durations.add(finished.difference(started).inSeconds);
      }
    }
    if (durations.isEmpty) return codexText(context, 'غير متاح');
    final average = durations.reduce((a, b) => a + b) / durations.length;
    return average < 60
        ? average.toStringAsFixed(1) + ' ' + codexText(context, 'ث')
        : (average / 60).toStringAsFixed(1) + ' ' + codexText(context, 'د');
  }

  @override
  Widget build(BuildContext context) {
    final policy = ref.watch(accessPolicyProvider).valueOrNull;
    final canManage = policy?.allows(CodexPermission.manageAi) == true;
    final canUseAi = policy?.allows(CodexPermission.viewAi) == true || canManage;
    final currentUid = ref.watch(supabaseClientProvider)?.auth.currentUser?.id;
    return Directionality(
      textDirection: Directionality.of(context),
      child: AlertDialog(
        title: const _AgentConsoleTitle(),
        content: SizedBox(
          width: MediaQuery.sizeOf(context).width < 840 ? MediaQuery.sizeOf(context).width * .88 : 760,
          height: MediaQuery.sizeOf(context).height * .72,
          child: FutureBuilder<_AgentConsoleSnapshot>(
            future: _snapshot,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(child: Text(codexText(context, 'تعذر تحميل مركز الوكلاء. تحقق من الاتصال والصلاحيات ثم حاول مرة أخرى.')));
              }
              final data = snapshot.data!;
              final succeededCount = data.runs.where((run) => run['status'] == 'succeeded').length;
              final failedCount = data.runs.where((run) => run['status'] == 'failed').length;
              final awaitingApprovalCount = data.runs.where((run) => run['status'] == 'awaiting_approval').length;
              final activeRunCount = data.runs.where((run) =>
                  ['queued', 'running'].contains(run['status'])).length;
              final allToolCalls = data.toolCallsByRun.values.expand((calls) => calls).toList();
              final failedToolCallCount = allToolCalls.where((call) => call['status'] == 'failed').length;
              final toolStats = <String, List<Map<String, dynamic>>>{};
              for (final call in allToolCalls) {
                (toolStats[call['tool_key'].toString()] ??= <Map<String, dynamic>>[]).add(call);
              }
              final tokenCount = data.runs.fold<int>(0, (sum, run) =>
                  sum + ((run['input_tokens'] as num?)?.toInt() ?? 0) +
                  ((run['output_tokens'] as num?)?.toInt() ?? 0));
              final knownCostCount = data.runs.where((run) => run['estimated_cost'] != null).length;
              final knownCost = data.runs.fold<double>(0, (sum, run) =>
                  sum + ((run['estimated_cost'] as num?)?.toDouble() ?? 0));
              final pendingApprovals = data.approvalsByRun.values
                  .expand((items) => items)
                  .where((approval) => approval['decision'] == 'pending')
                  .toList();
              final pendingSince = pendingApprovals
                  .map((approval) => DateTime.tryParse(approval['created_at']?.toString() ?? ''))
                  .whereType<DateTime>()
                  .toList()
                ..sort();
              final oldestApprovalAge = pendingSince.isEmpty
                  ? '—'
                  : _ageLabel(context, DateTime.now().difference(pendingSince.first));
              final completedDurations = data.runs
                  .where((run) => run['started_at'] != null && run['finished_at'] != null)
                  .map((run) {
                    final start = DateTime.tryParse(run['started_at'].toString());
                    final end = DateTime.tryParse(run['finished_at'].toString());
                    return start == null || end == null
                        ? null
                        : end.difference(start).inMilliseconds;
                  })
                  .whereType<int>()
                  .where((milliseconds) => milliseconds >= 0)
                  .toList()
                ..sort();
              final underFiveSeconds = completedDurations.where((ms) => ms < 5000).length;
              final fiveToThirtySeconds = completedDurations.where((ms) => ms >= 5000 && ms <= 30000).length;
              final overThirtySeconds = completedDurations.where((ms) => ms > 30000).length;
              final medianLatency = completedDurations.isEmpty
                  ? '—'
                  : _durationLabel(context, Duration(milliseconds: completedDurations[completedDurations.length ~/ 2]));
              final providerStats = <String, Map<String, num>>{};
              for (final run in data.runs) {
                final provider = codexText(context, (run['model_provider'] ?? 'غير محدد').toString());
                final stats = providerStats.putIfAbsent(provider, () => {
                  'runs': 0, 'input': 0, 'output': 0, 'cost': 0, 'known_costs': 0,
                });
                stats['runs'] = stats['runs']! + 1;
                stats['input'] = stats['input']! + ((run['input_tokens'] as num?) ?? 0);
                stats['output'] = stats['output']! + ((run['output_tokens'] as num?) ?? 0);
                if (run['estimated_cost'] != null) {
                  stats['cost'] = stats['cost']! + (run['estimated_cost'] as num);
                  stats['known_costs'] = stats['known_costs']! + 1;
                }
              }
              return ListView(children: [
                Text(codexText(context, 'مؤشرات ${data.runs.length} عملية تشغيل محمّلة'),
                    style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  _metricCard(context, codexText(context, 'اكتملت'), succeededCount.toString()),
                  _metricCard(context, codexText(context, 'فشلت'), failedCount.toString()),
                  _metricCard(context, codexText(context, 'Tokens مسجلة'), tokenCount.toString()),
                  _metricCard(context, codexText(context, 'تكلفة مسجلة'), knownCostCount == 0 ? codexText(context, 'غير متاح') : knownCost.toStringAsFixed(4)),
                  _metricCard(context, codexText(context, 'متوسط المدة'), _averageDurationLabel(context, data.runs)),
                ]),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  _metricCard(context, codexText(context, 'بانتظار الموافقة'), awaitingApprovalCount.toString()),
                  _metricCard(context, codexText(context, 'أقدم موافقة معلّقة'), oldestApprovalAge),
                  _metricCard(context, codexText(context, 'تشغيل نشط/منتظر'), activeRunCount.toString()),
                  _metricCard(context, codexText(context, 'استدعاءات أدوات فاشلة'), failedToolCallCount.toString()),
                ]),
                if (completedDurations.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(codexText(context, 'توزيع زمن التنفيذ — للعمليات المكتملة ذات التوقيت المسجل'),
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    _metricCard(context, codexText(context, 'الوسيط'), medianLatency),
                    _metricCard(context, codexText(context, 'أقل من 5 ثوانٍ'), underFiveSeconds.toString()),
                    _metricCard(context, codexText(context, '5–30 ثانية'), fiveToThirtySeconds.toString()),
                    _metricCard(context, codexText(context, 'أكثر من 30 ثانية'), overThirtySeconds.toString()),
                  ]),
                ],
                if (providerStats.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(codexText(context, 'استخدام مزود النموذج — ضمن العمليات المحمّلة'),
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  for (final entry in providerStats.entries)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(entry.key),
                      subtitle: Text(
                        '${entry.value['runs']} ${codexText(context, 'تشغيل')} • ${entry.value['input']} ${codexText(context, 'إدخال')} / ${entry.value['output']} ${codexText(context, 'إخراج')} Tokens',
                      ),
                      trailing: Text(
                        entry.value['known_costs'] == 0
                            ? codexText(context, 'التكلفة غير متاحة')
                             : '${entry.value['cost'] is num ? (entry.value['cost'] as num).toStringAsFixed(4) : codexText(context, 'غير متاح')}',
                      ),
                    ),
                ],
                if (toolStats.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(codexText(context, 'معدل فشل الأدوات — ضمن العمليات المحمّلة'),
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  for (final entry in toolStats.entries)
                    Builder(builder: (context) {
                      final failures = entry.value.where((call) => call['status'] == 'failed').length;
                      final rate = failures / entry.value.length * 100;
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(entry.key),
                        subtitle: Text(codexText(context, 'محاولات مسجلة: ${entry.value.length}')),
                        trailing: Text('$failures ${codexText(context, 'فشل')} • ${rate.toStringAsFixed(1)}%'),
                      );
                    }),
                ],
                const SizedBox(height: 12),
                Text(codexText(context, 'التكلفة تعرض القيم المسجلة من مزود الخدمة فقط؛ لا يتم افتراض أسعار أو تقدير قيم مفقودة.'),
                    style: TextStyle(fontSize: 11, color: Colors.grey)),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(child: Text(codexText(context, 'الوكلاء: ') + data.agents.length.toString())),
                  if (canManage)
                    OutlinedButton.icon(
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (_) => const AiOffice3dDialog(),
                      ),
                      icon: const Icon(Icons.view_in_ar_outlined),
                      label: Text(codexText(context, 'المكتب ثلاثي الأبعاد')),
                    ),
                  if (canManage) FilledButton.icon(
                    onPressed: _create,
                    icon: const Icon(Icons.add),
                    label: Text(codexText(context, 'وكيل جديد')),
                  ),
                ]),
                const SizedBox(height: 8),
                if (data.agents.isEmpty)
                  Card(child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(codexText(context, 'لا توجد وكلاء بعد. أنشئ أول وكيل، ثم فعّل له الأدوات المناسبة قبل التشغيل.')),
                  )),
                for (final agent in data.agents)
                  Card(child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(children: [
                      ListTile(
                        leading: const Icon(Icons.smart_toy_outlined),
                        title: Text(agent['name']?.toString() ?? 'Agent'),
                        subtitle: Text((agent['description']?.toString() ?? '') +
                            ' • ' + codexText(context, 'القسم: ') + codexText(context, agent['department_key']?.toString() ?? '—')),
                        trailing: canManage
                            ? Switch(value: agent['enabled'] == true, onChanged: (value) => _toggle(agent, value))
                            : Icon(agent['enabled'] == true ? Icons.check_circle : Icons.pause_circle),
                      ),
                      if (canManage || canUseAi)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(start: 12, end: 12, bottom: 8),
                          child: Wrap(spacing: 8, children: [
                            if (canManage)
                              OutlinedButton.icon(
                                onPressed: () => _configureTools(agent),
                                icon: const Icon(Icons.extension_outlined),
                                label: Text(codexText(context, 'إدارة الأدوات')),
                              ),
                            if (canManage)
                              OutlinedButton.icon(
                                onPressed: () => showDialog<void>(
                                  context: context,
                                  builder: (_) => AiAgentMemoryDialog(
                                    agentId: agent['id'].toString(),
                                    agentName: agent['name']?.toString() ?? 'Agent',
                                  ),
                                ),
                                icon: const Icon(Icons.psychology_outlined),
                                label: Text(codexText(context, 'إدارة الذاكرة')),
                              ),
                            if (canUseAi)
                              FilledButton.tonalIcon(
                                onPressed: agent['enabled'] == true ? () => _run(agent) : null,
                                icon: const Icon(Icons.play_arrow),
                                label: Text(codexText(context, 'تشغيل الوكيل')),
                              ),
                          ]),
                        ),
                    ]),
                  )),
                const Divider(height: 28),
                Text(codexText(context, 'آخر عمليات التشغيل (') + data.runs.length.toString() + ')',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                if (data.runs.isEmpty)
                  Card(child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(codexText(context, 'لا توجد عمليات تشغيل مسجلة حتى الآن.')),
                  )),
                for (final run in data.runs)
                  Card(child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(codexText(context, _statusLabel(run['status']?.toString() ?? 'unknown')), 
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                      if ((run['input_summary'] as String?)?.isNotEmpty == true)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(run['input_summary'] as String),
                        ),
                      if ((run['output_summary'] as String?)?.isNotEmpty == true)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(run['output_summary'] as String),
                        ),
                      if ((run['error_message'] as String?)?.isNotEmpty == true)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            _friendlyPlanningError(
                              run['error_message'] as String,
                              run['error_message'] as String,
                            ),
                            style: TextStyle(color: Theme.of(context).colorScheme.error),
                          ),
                        ),
                      if ((data.toolCallsByRun[run['id'].toString()] ?? []).isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(10),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(codexText(context, 'سجل استدعاءات الأدوات'),
                                      style: TextStyle(fontWeight: FontWeight.w700)),
                                  const SizedBox(height: 6),
                                  for (final call in data.toolCallsByRun[run['id'].toString()]!)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 8),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(call['tool_key'].toString() + ' • ' +
                                              codexText(context, _statusLabel(call['status']?.toString() ?? 'unknown'))),
                                          Text(codexText(context, 'الصلاحية: ') + (call['permission_key']?.toString() ?? '—'),
                                              style: const TextStyle(fontSize: 11)),
                                          if (call['approval_required'] == true)
                                            Text(codexText(context, 'يتطلب موافقة بشرية'),
                                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                                          if (call['input_payload'] != null)
                                            Padding(
                                              padding: const EdgeInsets.only(top: 4),
                                              child: SelectableText(
                                                codexText(context, 'المدخلات المقترحة: ') +
                                                call['input_payload'].toString().substring(
                                                  0,
                                                  call['input_payload'].toString().length > 900
                                                      ? 900 : call['input_payload'].toString().length,
                                                ),
                                                style: const TextStyle(fontSize: 12),
                                              ),
                                            ),
                                          if (call['approved_by_uid'] != null)
                                            Text(codexText(context, 'اعتماد الأداة بواسطة: ') +
                                                call['approved_by_uid'].toString(),
                                                style: const TextStyle(fontSize: 11)),
                                          if ((call['output_summary'] as String?)?.isNotEmpty == true)
                                            Text(call['output_summary'] as String,
                                                style: const TextStyle(fontSize: 12)),
                                          if ((call['error_message'] as String?)?.isNotEmpty == true)
                                            Text(call['error_message'] as String,
                                                style: TextStyle(fontSize: 12,
                                                    color: Theme.of(context).colorScheme.error)),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      for (final approval in data.approvalsByRun[run['id'].toString()] ?? [])
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              border: Border.all(color: Theme.of(context).dividerColor),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(codexText(context, 'سجل الموافقة: ') + codexText(context, _statusLabel(approval['decision']?.toString() ?? 'unknown')), 
                                      style: const TextStyle(fontWeight: FontWeight.w700)),
                                  if (approval['reviewed_by_uid'] != null)
                                    Text(codexText(context, 'راجع القرار: ') + approval['reviewed_by_uid'].toString(),
                                        style: const TextStyle(fontSize: 11)),
                                  if ((approval['review_comment'] as String?)?.isNotEmpty == true)
                                    Text(codexText(context, 'التعليق: ') + approval['review_comment'].toString()),
                                  if (approval['reviewed_at'] != null)
                                    Text(codexText(context, 'وقت المراجعة: ') + approval['reviewed_at'].toString(), 
                                        style: const TextStyle(fontSize: 11)),
                                ],
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(height: 8),
                      Wrap(spacing: 8, children: [
                        if (canManage && run['status'] == 'awaiting_approval' && _isPlanReady(run))
                          OutlinedButton(onPressed: () => _reviewRun(
                            run, 'rejected',
                            data.toolCallsByRun[run['id'].toString()] ?? [],
                          ), child: Text(codexText(context, 'رفض'))),
                        if (canManage && run['status'] == 'awaiting_approval' && _isPlanReady(run))
                          FilledButton(onPressed: () => _reviewRun(
                            run, 'approved',
                            data.toolCallsByRun[run['id'].toString()] ?? [],
                          ), child: Text(codexText(context, 'اعتماد'))),
                        if (run['status'] == 'awaiting_approval' && !_isPlanReady(run))
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Text(codexText(context, 'جاري إعداد خطة الوكيل. لن تتاح الموافقة قبل اكتمال الخطة وتفاصيل الأدوات.'),
                                style: TextStyle(fontSize: 12, color: Colors.orange)),
                          ),
                        if (run['status'] == 'queued' && _isPlanReady(run) &&
                            (run['requested_by_uid'] == currentUid || canManage))
                          FilledButton.tonalIcon(
                            onPressed: () => _executeRun(run),
                            icon: const Icon(Icons.play_arrow),
                            label: Text(codexText(context, 'تنفيذ')),
                          ),
                        if (run['status'] == 'failed' &&
                            (run['execution_attempt'] as num? ?? 0) == 0 &&
                            !_hasExecutedToolCall(run, data.toolCallsByRun[run['id'].toString()] ?? const <Map<String, dynamic>>[]) &&
                            !_retriedRunIds.contains(run['id'].toString()) &&
                            (run['requested_by_uid'] == currentUid || canManage))
                          TextButton.icon(
                            onPressed: _retryingRunIds.contains(run['id'].toString())
                                ? null
                                : () => _retryRun(run, data.toolCallsByRun[run['id'].toString()] ?? const <Map<String, dynamic>>[]),
                            icon: _retryingRunIds.contains(run['id'].toString())
                                ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                                : const Icon(Icons.replay_rounded),
                            label: Text(codexText(context, 'إعادة إعداد الخطة')),
                          ),
                        if (run['status'] == 'failed' &&
                            (((run['execution_attempt'] as num?)?.toInt() ?? 0) > 0 || _hasExecutedToolCall(run, data.toolCallsByRun[run['id'].toString()] ?? const <Map<String, dynamic>>[])))
                          Text(
                            codexText(context, 'توقف بعد بدء التنفيذ. راجع سجل الأدوات قبل إعادة المحاولة لتجنب تكرار إجراء ناجح.'),
                            style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.error),
                          ),
                        if (['queued', 'awaiting_approval', 'running'].contains(run['status']) &&
                            (run['requested_by_uid'] == currentUid || canManage))
                          TextButton.icon(
                            onPressed: () => _cancelRun(run),
                            icon: const Icon(Icons.cancel_outlined),
                            label: Text(codexText(context, 'إلغاء')),
                          ),
                      ]),
                    ]),
                  )),
                const SizedBox(height: 8),
                if (_hasMoreRuns || _loadingMoreRuns)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: OutlinedButton.icon(
                        onPressed: _loadingMoreRuns ? null : _loadMoreRuns,
                        icon: _loadingMoreRuns
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.expand_more),
                        label: Text(codexText(context, _loadingMoreRuns ? 'جاري تحميل المزيد...' : 'تحميل 40 عملية تشغيل إضافية')),
                      ),
                    ),
                  ),
                Text(codexText(context, 'الأدوات تُنفّذ من الخادم بعد إعادة فحص الصلاحيات. أدوات الكتابة تتطلب موافقة بشرية.'),
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ]);
            },
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(codexText(context, 'إغلاق'))),
          IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh)),
        ],
      ),
    );
  }
}

class _AgentConsoleSnapshot {
  const _AgentConsoleSnapshot(
    this.agents, this.runs, this.toolCallsByRun, this.approvalsByRun,
  );
  final List<Map<String, dynamic>> agents;
  final List<Map<String, dynamic>> runs;
  final Map<String, List<Map<String, dynamic>>> toolCallsByRun;
  final Map<String, List<Map<String, dynamic>>> approvalsByRun;
}

class _AgentConsoleTitle extends StatelessWidget {
  const _AgentConsoleTitle();
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(16),
      gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF2563EB), Color(0xFF173B86), Color(0xFF1C2A3D)]),
    ),
    child: Row(children: [
      const Icon(Icons.smart_toy_rounded, color: Colors.white, size: 24),
      const SizedBox(width: 10),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('CODEX AGENT CONTROL', style: TextStyle(color: Color(0xFFDCE8FF), fontSize: 9, letterSpacing: 1.2, fontWeight: FontWeight.w900)),
        const SizedBox(height: 3),
        Text(codexText(context, 'إدارة AI Agents وتشغيلها'), style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w900)),
      ])),
    ]),
  );
}
), '') : slug;
        final key = '${safeSlug.isEmpty ? 'agent' : safeSlug}_${generateUuidV4().replaceAll('-', '').substring(0, 8)}';
        await db.from('codex_ai_agents').insert({
          'agent_key': key,
          'name': name.text.trim(),
          'description': description.text.trim(),
          'department_key': department,
          'system_instructions': instructions.text.trim(),
          'created_by_uid': db.auth.currentUser!.id,
          'requires_approval_by_default': true,
          'memory_enabled': true,
          'max_tool_calls_per_run': 8,
        });
        _refresh();
      } catch (error) {
        _message('تعذر إنشاء الوكيل. راجع الإعدادات والصلاحيات وحاول مرة أخرى.');
      }
    }
    name.dispose();
    description.dispose();
    instructions.dispose();
  }

  Future<void> _toggle(Map<String, dynamic> agent, bool enabled) async {
    if (ref.read(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageAi) != true) return;
    try {
      final updated = await ref.read(supabaseClientProvider)!.from('codex_ai_agents').update({
        'enabled': enabled,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', agent['id']).select('id').maybeSingle();
      if (updated == null) {
        throw StateError('AI Agent was not updated.');
      }
      _refresh();
    } catch (error) {
      _message('تعذر تحديث الوكيل. تحقق من البيانات والصلاحيات وحاول مرة أخرى.');
    }
  }

  Future<void> _configureTools(Map<String, dynamic> agent) async {
    if (ref.read(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageAi) != true) return;
    try {
      final db = ref.read(supabaseClientProvider)!;
      final response = await db.functions.invoke('codex-ai-agent-runtime', body: {'action': 'registry'});
      if (response.status < 200 || response.status >= 300) {
        throw StateError(response.data.toString());
      }
      final registry = Map<String, dynamic>.from(response.data as Map);
      final tools = (registry['tools'] as List? ?? [])
          .map((row) => Map<String, dynamic>.from(row as Map)).toList();
      final rows = await db.from('codex_ai_agent_tools')
          .select('tool_key,enabled').eq('agent_id', agent['id']);
      final enabled = (rows as List)
          .where((row) => row['enabled'] == true)
          .map((row) => row['tool_key'] as String).toSet();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setLocal) => AlertDialog(
            title: Text(codexText(context, 'أدوات ') + (agent['name']?.toString() ?? 'Agent')),
            content: SizedBox(
              width: MediaQuery.sizeOf(context).width < 600 ? MediaQuery.sizeOf(context).width * .88 : 520,
              child: tools.isEmpty
                  ? Text(codexText(context, 'لا توجد أدوات متاحة بصلاحيات حسابك.'))
                  : ListView(shrinkWrap: true, children: [
                      for (final tool in tools)
                        SwitchListTile(
                          value: enabled.contains(tool['key']),
                          title: Text(tool['key'].toString()),
                          subtitle: Text(
                            codexText(context, tool['description'].toString()) + '\n' + codexText(context, 'الصلاحية: ') +
                            tool['permissionKey'].toString() + ' • ' +
                            codexText(context, (tool['approvalRequired'] == true) ? 'تحتاج موافقة' : 'قراءة محدودة'),
                          ),
                          isThreeLine: true,
                          onChanged: (value) async {
                            try {
                              await db.from('codex_ai_agent_tools').upsert({
                                'agent_id': agent['id'],
                                'tool_key': tool['key'],
                                'permission_key': tool['permissionKey'],
                                'input_schema': tool['inputSchema'],
                                'approval_required': tool['approvalRequired'] == true,
                                'risk_level': tool['risk'],
                                'enabled': value,
                              }, onConflict: 'agent_id,tool_key');
                              setLocal(() {
                                if (value) {
                                  enabled.add(tool['key'] as String);
                                } else {
                                  enabled.remove(tool['key'] as String);
                                }
                              });
                            } catch (error) {
                              _message('تعذر تحديث الأداة. تحقق من الإعدادات والصلاحيات وحاول مرة أخرى.');
                            }
                          },
                        ),
                    ]),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(codexText(context, 'إغلاق'))),
            ],
          ),
        ),
      );
      _refresh();
    } catch (error) {
      _message('تعذر تحميل سجل الأدوات. تحقق من الاتصال والصلاحيات.');
    }
  }

  Future<void> _run(Map<String, dynamic> agent) async {
    if (ref.read(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageAi) != true) return;
    final prompt = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(codexText(context, 'تشغيل ') + (agent['name']?.toString() ?? 'Agent')),
        content: SizedBox(
          width: MediaQuery.sizeOf(context).width < 560 ? MediaQuery.sizeOf(context).width * .88 : 480,
          child: TextField(
            controller: prompt,
            minLines: 3,
            maxLines: 6,
            maxLength: 3000,
            decoration: InputDecoration(
              labelText: codexText(context, 'المهمة المطلوبة'),
              hintText: codexText(context, 'اكتب المطلوب من الوكيل بوضوح...'),
              border: const OutlineInputBorder(),
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(codexText(context, 'إلغاء'))),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, prompt.text.trim().length >= 3),
              child: Text(codexText(context, 'إرسال'))),
        ],
      ),
    );
    if (ok != true || !mounted) {
      prompt.dispose();
      return;
    }
    try {
      final response = await ref.read(supabaseClientProvider)!.functions.invoke(
        'codex-ai-agent-runtime',
        body: {'action': 'plan', 'agent_id': agent['id'], 'prompt': prompt.text.trim()},
      );
      if (response.status < 200 || response.status >= 300) {
        throw StateError(response.data.toString());
      }
      final data = Map<String, dynamic>.from(response.data as Map);
      _message(codexText(context, 'تم إنشاء التشغيل: ') + codexText(context, _statusLabel(data['status']?.toString() ?? 'queued')));
      _refresh();
    } catch (error) {
      _message(_friendlyPlanningError(error, 'تعذر تشغيل الوكيل. راجع الخطة والصلاحيات وحاول مرة أخرى.'));
    } finally {
      prompt.dispose();
    }
  }

  Future<void> _reviewRun(
    Map<String, dynamic> run,
    String decision,
    List<Map<String, dynamic>> toolCalls,
  ) async {
    if (ref.read(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageAi) != true) return;
    if (decision != 'approved' && decision != 'rejected') return;
    final isApproval = decision == 'approved';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(codexText(context, isApproval ? 'تأكيد اعتماد إجراءات الوكيل' : 'تأكيد رفض التشغيل')),
        content: SizedBox(
          width: MediaQuery.sizeOf(context).width < 540 ? MediaQuery.sizeOf(context).width * .88 : 460,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(codexText(context, isApproval
                    ? 'أنت تعتمد خطة التشغيل وجميع استدعاءات الأدوات المقترحة أدناه. التنفيذ خطوة منفصلة بعد الاعتماد.'
                    : 'سيتم رفض التشغيل وإلغاء إمكانية تنفيذ الاستدعاءات المقترحة.')),
                const SizedBox(height: 10),
                for (final call in toolCalls)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      call['tool_key'].toString() + ': ' +
                      call['input_payload'].toString().substring(
                        0,
                        call['input_payload'].toString().length > 420
                            ? 420 : call['input_payload'].toString().length,
                      ),
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(codexText(context, 'رجوع'))),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(codexText(context, isApproval ? 'اعتماد الخطة' : 'تأكيد الرفض')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await ref.read(supabaseClientProvider)!.rpc('review_codex_ai_agent_run', params: {
        'p_run_id': run['id'],
        'p_decision': decision,
        'p_comment': null,
      });
      _message(isApproval ? 'تم اعتماد التشغيل. التنفيذ لم يبدأ بعد.' : 'تم رفض التشغيل.');
      _refresh();
    } catch (error) {
      _message('تعذرت مراجعة التشغيل. تحقق من حالة الطلب والصلاحيات.');
    }
  }

  Future<void> _executeRun(Map<String, dynamic> run) async {
    if (ref.read(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageAi) != true) return;
    try {
      final response = await ref.read(supabaseClientProvider)!.functions.invoke(
        'codex-ai-agent-runtime',
        body: {'action': 'execute', 'run_id': run['id']},
      );
      if (response.status < 200 || response.status >= 300) {
        throw StateError(response.data.toString());
      }
      final data = Map<String, dynamic>.from(response.data as Map);
      _message(codexText(context, 'نتيجة التشغيل: ') + codexText(context, _statusLabel(data['status']?.toString() ?? 'succeeded')));
      _refresh();
    } catch (error) {
      _message('تعذر تنفيذ التشغيل. تحقق من الموافقة وحالة التشغيل.');
    }
  }

  bool _hasExecutedToolCall(
    Map<String, dynamic> run, [
    List<Map<String, dynamic>> toolCalls = const <Map<String, dynamic>>[],
  ]) {
    const executedStates = {'running', 'succeeded', 'failed'};
    if (toolCalls.any((call) => executedStates.contains(call['status']))) return true;
    final trace = run['tool_trace'];
    if (trace is! Map) return false;
    for (final key in ['calls', 'execution_results']) {
      final values = trace[key];
      if (values is List && values.any((call) =>
          call is Map && executedStates.contains(call['status']))) {
        return true;
      }
    }
    return false;
  }

  Future<void> _retryRun(
    Map<String, dynamic> run,
    List<Map<String, dynamic>> toolCalls,
  ) async {
    if (ref.read(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageAi) != true) return;
    final attempt = (run['execution_attempt'] as num?)?.toInt() ?? 0;
    final prompt = run['input_summary']?.toString().trim() ?? '';
    final agentId = run['agent_id']?.toString() ?? '';
    final runId = run['id']?.toString() ?? '';
    if (run['status'] != 'failed' || attempt > 0 || _hasExecutedToolCall(run, toolCalls) || prompt.length < 3 || agentId.isEmpty) {
      _message('لا يمكن إعادة تخطيط هذه المحاولة بأمان. راجع سجل الأدوات أولًا.');
      return;
    }
    if (_retryingRunIds.contains(runId) || _retriedRunIds.contains(runId)) {
      _message('تم إنشاء محاولة جديدة لهذا التشغيل بالفعل.');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(codexText(context, 'إعادة إعداد خطة التشغيل')),
        content: Text(codexText(context,
          'سيتم إنشاء تشغيل جديد من نفس الطلب، وسيحتاج مراجعة وموافقة جديدة. لن يتم تنفيذ أي إجراء تلقائيًا.')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(codexText(context, 'إلغاء')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(codexText(context, 'إنشاء محاولة جديدة')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _retryingRunIds.add(runId));
    try {
      final client = ref.read(supabaseClientProvider);
      if (client == null) throw StateError('Supabase is unavailable.');
      final response = await client.functions.invoke(
        'codex-ai-agent-runtime',
        body: {'action': 'plan', 'agent_id': agentId, 'prompt': prompt},
      );
      if (response.status < 200 || response.status >= 300) {
        throw StateError(response.data.toString());
      }
      final data = Map<String, dynamic>.from(response.data as Map);
      _retriedRunIds.add(runId);
      _message(codexText(context, 'تم إنشاء محاولة جديدة للمراجعة: ') +
          codexText(context, _statusLabel(data['status']?.toString() ?? 'queued')));
      _refresh();
    } catch (error) {
      _message(_friendlyPlanningError(error, 'تعذر إنشاء محاولة جديدة. راجع حالة الوكيل والصلاحيات وحاول مرة أخرى.'));
    } finally {
      if (mounted) setState(() => _retryingRunIds.remove(runId));
    }
  }

  Future<void> _cancelRun(Map<String, dynamic> run) async {
    try {
      final response = await ref.read(supabaseClientProvider)!.functions.invoke(
        'codex-ai-agent-runtime',
        body: {'action': 'cancel', 'run_id': run['id']},
      );
      if (response.status < 200 || response.status >= 300) {
        throw StateError(response.data.toString());
      }
      _message('تم إلغاء التشغيل.');
      _refresh();
    } catch (error) {
      _message('تعذر إلغاء التشغيل. تحقق من حالة التشغيل والصلاحيات.');
    }
  }

  String _statusLabel(String status) => switch (status) {
    'queued' => 'في قائمة التنفيذ',
    'awaiting_approval' => 'بانتظار الموافقة',
    'proposed' => 'مقترح',
    'approved' => 'تم الاعتماد',
    'pending' => 'بانتظار المراجعة',
    'rejected' => 'مرفوض',
    'running' => 'قيد التنفيذ',
    'succeeded' => 'اكتمل',
    'failed' => 'فشل',
    'cancelled' => 'أُلغي',
    _ => status,
  };

  Widget _metricCard(BuildContext context, String label, String value) {
    return SizedBox(
      width: 132,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(codexText(context, label), style: const TextStyle(fontSize: 11, color: Colors.grey)),
              const SizedBox(height: 4),
              Text(value, style: const TextStyle(fontWeight: FontWeight.w800)),
            ],
          ),
        ),
      ),
    );
  }

  String _durationLabel(BuildContext context, Duration duration) {
    if (duration.inMinutes > 0) return '${duration.inMinutes} ${codexText(context, 'د')} ${duration.inSeconds.remainder(60)} ${codexText(context, 'ث')}';
    if (duration.inSeconds > 0) return '${duration.inSeconds} ${codexText(context, 'ث')}';
    return '${duration.inMilliseconds} ${codexText(context, 'مللي ثانية')}';
  }

  String _ageLabel(BuildContext context, Duration duration) {
    if (duration.inDays > 0) return '${duration.inDays} ${codexText(context, 'يوم')}';
    if (duration.inHours > 0) return '${duration.inHours} ${codexText(context, 'ساعة')}';
    if (duration.inMinutes > 0) return '${duration.inMinutes} ${codexText(context, 'دقيقة')}';
    return codexText(context, 'أقل من دقيقة');
  }

  String _averageDurationLabel(BuildContext context, List<Map<String, dynamic>> runs) {
    final durations = <int>[];
    for (final run in runs) {
      final started = DateTime.tryParse(run['started_at']?.toString() ?? '');
      final finished = DateTime.tryParse(run['finished_at']?.toString() ?? '');
      if (started != null && finished != null && !finished.isBefore(started)) {
        durations.add(finished.difference(started).inSeconds);
      }
    }
    if (durations.isEmpty) return codexText(context, 'غير متاح');
    final average = durations.reduce((a, b) => a + b) / durations.length;
    return average < 60
        ? average.toStringAsFixed(1) + ' ' + codexText(context, 'ث')
        : (average / 60).toStringAsFixed(1) + ' ' + codexText(context, 'د');
  }

  @override
  Widget build(BuildContext context) {
    final policy = ref.watch(accessPolicyProvider).valueOrNull;
    final canManage = policy?.allows(CodexPermission.manageAi) == true;
    final canUseAi = policy?.allows(CodexPermission.viewAi) == true || canManage;
    final currentUid = ref.watch(supabaseClientProvider)?.auth.currentUser?.id;
    return Directionality(
      textDirection: Directionality.of(context),
      child: AlertDialog(
        title: const _AgentConsoleTitle(),
        content: SizedBox(
          width: MediaQuery.sizeOf(context).width < 840 ? MediaQuery.sizeOf(context).width * .88 : 760,
          height: MediaQuery.sizeOf(context).height * .72,
          child: FutureBuilder<_AgentConsoleSnapshot>(
            future: _snapshot,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(child: Text(codexText(context, 'تعذر تحميل مركز الوكلاء. تحقق من الاتصال والصلاحيات ثم حاول مرة أخرى.')));
              }
              final data = snapshot.data!;
              final succeededCount = data.runs.where((run) => run['status'] == 'succeeded').length;
              final failedCount = data.runs.where((run) => run['status'] == 'failed').length;
              final awaitingApprovalCount = data.runs.where((run) => run['status'] == 'awaiting_approval').length;
              final activeRunCount = data.runs.where((run) =>
                  ['queued', 'running'].contains(run['status'])).length;
              final allToolCalls = data.toolCallsByRun.values.expand((calls) => calls).toList();
              final failedToolCallCount = allToolCalls.where((call) => call['status'] == 'failed').length;
              final toolStats = <String, List<Map<String, dynamic>>>{};
              for (final call in allToolCalls) {
                (toolStats[call['tool_key'].toString()] ??= <Map<String, dynamic>>[]).add(call);
              }
              final tokenCount = data.runs.fold<int>(0, (sum, run) =>
                  sum + ((run['input_tokens'] as num?)?.toInt() ?? 0) +
                  ((run['output_tokens'] as num?)?.toInt() ?? 0));
              final knownCostCount = data.runs.where((run) => run['estimated_cost'] != null).length;
              final knownCost = data.runs.fold<double>(0, (sum, run) =>
                  sum + ((run['estimated_cost'] as num?)?.toDouble() ?? 0));
              final pendingApprovals = data.approvalsByRun.values
                  .expand((items) => items)
                  .where((approval) => approval['decision'] == 'pending')
                  .toList();
              final pendingSince = pendingApprovals
                  .map((approval) => DateTime.tryParse(approval['created_at']?.toString() ?? ''))
                  .whereType<DateTime>()
                  .toList()
                ..sort();
              final oldestApprovalAge = pendingSince.isEmpty
                  ? '—'
                  : _ageLabel(context, DateTime.now().difference(pendingSince.first));
              final completedDurations = data.runs
                  .where((run) => run['started_at'] != null && run['finished_at'] != null)
                  .map((run) {
                    final start = DateTime.tryParse(run['started_at'].toString());
                    final end = DateTime.tryParse(run['finished_at'].toString());
                    return start == null || end == null
                        ? null
                        : end.difference(start).inMilliseconds;
                  })
                  .whereType<int>()
                  .where((milliseconds) => milliseconds >= 0)
                  .toList()
                ..sort();
              final underFiveSeconds = completedDurations.where((ms) => ms < 5000).length;
              final fiveToThirtySeconds = completedDurations.where((ms) => ms >= 5000 && ms <= 30000).length;
              final overThirtySeconds = completedDurations.where((ms) => ms > 30000).length;
              final medianLatency = completedDurations.isEmpty
                  ? '—'
                  : _durationLabel(context, Duration(milliseconds: completedDurations[completedDurations.length ~/ 2]));
              final providerStats = <String, Map<String, num>>{};
              for (final run in data.runs) {
                final provider = codexText(context, (run['model_provider'] ?? 'غير محدد').toString());
                final stats = providerStats.putIfAbsent(provider, () => {
                  'runs': 0, 'input': 0, 'output': 0, 'cost': 0, 'known_costs': 0,
                });
                stats['runs'] = stats['runs']! + 1;
                stats['input'] = stats['input']! + ((run['input_tokens'] as num?) ?? 0);
                stats['output'] = stats['output']! + ((run['output_tokens'] as num?) ?? 0);
                if (run['estimated_cost'] != null) {
                  stats['cost'] = stats['cost']! + (run['estimated_cost'] as num);
                  stats['known_costs'] = stats['known_costs']! + 1;
                }
              }
              return ListView(children: [
                Text(codexText(context, 'مؤشرات ${data.runs.length} عملية تشغيل محمّلة'),
                    style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  _metricCard(context, codexText(context, 'اكتملت'), succeededCount.toString()),
                  _metricCard(context, codexText(context, 'فشلت'), failedCount.toString()),
                  _metricCard(context, codexText(context, 'Tokens مسجلة'), tokenCount.toString()),
                  _metricCard(context, codexText(context, 'تكلفة مسجلة'), knownCostCount == 0 ? codexText(context, 'غير متاح') : knownCost.toStringAsFixed(4)),
                  _metricCard(context, codexText(context, 'متوسط المدة'), _averageDurationLabel(context, data.runs)),
                ]),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  _metricCard(context, codexText(context, 'بانتظار الموافقة'), awaitingApprovalCount.toString()),
                  _metricCard(context, codexText(context, 'أقدم موافقة معلّقة'), oldestApprovalAge),
                  _metricCard(context, codexText(context, 'تشغيل نشط/منتظر'), activeRunCount.toString()),
                  _metricCard(context, codexText(context, 'استدعاءات أدوات فاشلة'), failedToolCallCount.toString()),
                ]),
                if (completedDurations.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(codexText(context, 'توزيع زمن التنفيذ — للعمليات المكتملة ذات التوقيت المسجل'),
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    _metricCard(context, codexText(context, 'الوسيط'), medianLatency),
                    _metricCard(context, codexText(context, 'أقل من 5 ثوانٍ'), underFiveSeconds.toString()),
                    _metricCard(context, codexText(context, '5–30 ثانية'), fiveToThirtySeconds.toString()),
                    _metricCard(context, codexText(context, 'أكثر من 30 ثانية'), overThirtySeconds.toString()),
                  ]),
                ],
                if (providerStats.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(codexText(context, 'استخدام مزود النموذج — ضمن العمليات المحمّلة'),
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  for (final entry in providerStats.entries)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(entry.key),
                      subtitle: Text(
                        '${entry.value['runs']} ${codexText(context, 'تشغيل')} • ${entry.value['input']} ${codexText(context, 'إدخال')} / ${entry.value['output']} ${codexText(context, 'إخراج')} Tokens',
                      ),
                      trailing: Text(
                        entry.value['known_costs'] == 0
                            ? codexText(context, 'التكلفة غير متاحة')
                             : '${entry.value['cost'] is num ? (entry.value['cost'] as num).toStringAsFixed(4) : codexText(context, 'غير متاح')}',
                      ),
                    ),
                ],
                if (toolStats.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(codexText(context, 'معدل فشل الأدوات — ضمن العمليات المحمّلة'),
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  for (final entry in toolStats.entries)
                    Builder(builder: (context) {
                      final failures = entry.value.where((call) => call['status'] == 'failed').length;
                      final rate = failures / entry.value.length * 100;
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(entry.key),
                        subtitle: Text(codexText(context, 'محاولات مسجلة: ${entry.value.length}')),
                        trailing: Text('$failures ${codexText(context, 'فشل')} • ${rate.toStringAsFixed(1)}%'),
                      );
                    }),
                ],
                const SizedBox(height: 12),
                Text(codexText(context, 'التكلفة تعرض القيم المسجلة من مزود الخدمة فقط؛ لا يتم افتراض أسعار أو تقدير قيم مفقودة.'),
                    style: TextStyle(fontSize: 11, color: Colors.grey)),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(child: Text(codexText(context, 'الوكلاء: ') + data.agents.length.toString())),
                  if (canManage)
                    OutlinedButton.icon(
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (_) => const AiOffice3dDialog(),
                      ),
                      icon: const Icon(Icons.view_in_ar_outlined),
                      label: Text(codexText(context, 'المكتب ثلاثي الأبعاد')),
                    ),
                  if (canManage) FilledButton.icon(
                    onPressed: _create,
                    icon: const Icon(Icons.add),
                    label: Text(codexText(context, 'وكيل جديد')),
                  ),
                ]),
                const SizedBox(height: 8),
                if (data.agents.isEmpty)
                  Card(child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(codexText(context, 'لا توجد وكلاء بعد. أنشئ أول وكيل، ثم فعّل له الأدوات المناسبة قبل التشغيل.')),
                  )),
                for (final agent in data.agents)
                  Card(child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(children: [
                      ListTile(
                        leading: const Icon(Icons.smart_toy_outlined),
                        title: Text(agent['name']?.toString() ?? 'Agent'),
                        subtitle: Text((agent['description']?.toString() ?? '') +
                            ' • ' + codexText(context, 'القسم: ') + codexText(context, agent['department_key']?.toString() ?? '—')),
                        trailing: canManage
                            ? Switch(value: agent['enabled'] == true, onChanged: (value) => _toggle(agent, value))
                            : Icon(agent['enabled'] == true ? Icons.check_circle : Icons.pause_circle),
                      ),
                      if (canManage || canUseAi)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(start: 12, end: 12, bottom: 8),
                          child: Wrap(spacing: 8, children: [
                            if (canManage)
                              OutlinedButton.icon(
                                onPressed: () => _configureTools(agent),
                                icon: const Icon(Icons.extension_outlined),
                                label: Text(codexText(context, 'إدارة الأدوات')),
                              ),
                            if (canManage)
                              OutlinedButton.icon(
                                onPressed: () => showDialog<void>(
                                  context: context,
                                  builder: (_) => AiAgentMemoryDialog(
                                    agentId: agent['id'].toString(),
                                    agentName: agent['name']?.toString() ?? 'Agent',
                                  ),
                                ),
                                icon: const Icon(Icons.psychology_outlined),
                                label: Text(codexText(context, 'إدارة الذاكرة')),
                              ),
                            if (canUseAi)
                              FilledButton.tonalIcon(
                                onPressed: agent['enabled'] == true ? () => _run(agent) : null,
                                icon: const Icon(Icons.play_arrow),
                                label: Text(codexText(context, 'تشغيل الوكيل')),
                              ),
                          ]),
                        ),
                    ]),
                  )),
                const Divider(height: 28),
                Text(codexText(context, 'آخر عمليات التشغيل (') + data.runs.length.toString() + ')',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                if (data.runs.isEmpty)
                  Card(child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(codexText(context, 'لا توجد عمليات تشغيل مسجلة حتى الآن.')),
                  )),
                for (final run in data.runs)
                  Card(child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(codexText(context, _statusLabel(run['status']?.toString() ?? 'unknown')), 
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                      if ((run['input_summary'] as String?)?.isNotEmpty == true)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(run['input_summary'] as String),
                        ),
                      if ((run['output_summary'] as String?)?.isNotEmpty == true)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(run['output_summary'] as String),
                        ),
                      if ((run['error_message'] as String?)?.isNotEmpty == true)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            _friendlyPlanningError(
                              run['error_message'] as String,
                              run['error_message'] as String,
                            ),
                            style: TextStyle(color: Theme.of(context).colorScheme.error),
                          ),
                        ),
                      if ((data.toolCallsByRun[run['id'].toString()] ?? []).isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(10),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(codexText(context, 'سجل استدعاءات الأدوات'),
                                      style: TextStyle(fontWeight: FontWeight.w700)),
                                  const SizedBox(height: 6),
                                  for (final call in data.toolCallsByRun[run['id'].toString()]!)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 8),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(call['tool_key'].toString() + ' • ' +
                                              codexText(context, _statusLabel(call['status']?.toString() ?? 'unknown'))),
                                          Text(codexText(context, 'الصلاحية: ') + (call['permission_key']?.toString() ?? '—'),
                                              style: const TextStyle(fontSize: 11)),
                                          if (call['approval_required'] == true)
                                            Text(codexText(context, 'يتطلب موافقة بشرية'),
                                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                                          if (call['input_payload'] != null)
                                            Padding(
                                              padding: const EdgeInsets.only(top: 4),
                                              child: SelectableText(
                                                codexText(context, 'المدخلات المقترحة: ') +
                                                call['input_payload'].toString().substring(
                                                  0,
                                                  call['input_payload'].toString().length > 900
                                                      ? 900 : call['input_payload'].toString().length,
                                                ),
                                                style: const TextStyle(fontSize: 12),
                                              ),
                                            ),
                                          if (call['approved_by_uid'] != null)
                                            Text(codexText(context, 'اعتماد الأداة بواسطة: ') +
                                                call['approved_by_uid'].toString(),
                                                style: const TextStyle(fontSize: 11)),
                                          if ((call['output_summary'] as String?)?.isNotEmpty == true)
                                            Text(call['output_summary'] as String,
                                                style: const TextStyle(fontSize: 12)),
                                          if ((call['error_message'] as String?)?.isNotEmpty == true)
                                            Text(call['error_message'] as String,
                                                style: TextStyle(fontSize: 12,
                                                    color: Theme.of(context).colorScheme.error)),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      for (final approval in data.approvalsByRun[run['id'].toString()] ?? [])
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              border: Border.all(color: Theme.of(context).dividerColor),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(codexText(context, 'سجل الموافقة: ') + codexText(context, _statusLabel(approval['decision']?.toString() ?? 'unknown')), 
                                      style: const TextStyle(fontWeight: FontWeight.w700)),
                                  if (approval['reviewed_by_uid'] != null)
                                    Text(codexText(context, 'راجع القرار: ') + approval['reviewed_by_uid'].toString(),
                                        style: const TextStyle(fontSize: 11)),
                                  if ((approval['review_comment'] as String?)?.isNotEmpty == true)
                                    Text(codexText(context, 'التعليق: ') + approval['review_comment'].toString()),
                                  if (approval['reviewed_at'] != null)
                                    Text(codexText(context, 'وقت المراجعة: ') + approval['reviewed_at'].toString(), 
                                        style: const TextStyle(fontSize: 11)),
                                ],
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(height: 8),
                      Wrap(spacing: 8, children: [
                        if (canManage && run['status'] == 'awaiting_approval' && _isPlanReady(run))
                          OutlinedButton(onPressed: () => _reviewRun(
                            run, 'rejected',
                            data.toolCallsByRun[run['id'].toString()] ?? [],
                          ), child: Text(codexText(context, 'رفض'))),
                        if (canManage && run['status'] == 'awaiting_approval' && _isPlanReady(run))
                          FilledButton(onPressed: () => _reviewRun(
                            run, 'approved',
                            data.toolCallsByRun[run['id'].toString()] ?? [],
                          ), child: Text(codexText(context, 'اعتماد'))),
                        if (run['status'] == 'awaiting_approval' && !_isPlanReady(run))
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Text(codexText(context, 'جاري إعداد خطة الوكيل. لن تتاح الموافقة قبل اكتمال الخطة وتفاصيل الأدوات.'),
                                style: TextStyle(fontSize: 12, color: Colors.orange)),
                          ),
                        if (run['status'] == 'queued' && _isPlanReady(run) &&
                            (run['requested_by_uid'] == currentUid || canManage))
                          FilledButton.tonalIcon(
                            onPressed: () => _executeRun(run),
                            icon: const Icon(Icons.play_arrow),
                            label: Text(codexText(context, 'تنفيذ')),
                          ),
                        if (run['status'] == 'failed' &&
                            (run['execution_attempt'] as num? ?? 0) == 0 &&
                            !_hasExecutedToolCall(run, data.toolCallsByRun[run['id'].toString()] ?? const <Map<String, dynamic>>[]) &&
                            !_retriedRunIds.contains(run['id'].toString()) &&
                            (run['requested_by_uid'] == currentUid || canManage))
                          TextButton.icon(
                            onPressed: _retryingRunIds.contains(run['id'].toString())
                                ? null
                                : () => _retryRun(run, data.toolCallsByRun[run['id'].toString()] ?? const <Map<String, dynamic>>[]),
                            icon: _retryingRunIds.contains(run['id'].toString())
                                ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                                : const Icon(Icons.replay_rounded),
                            label: Text(codexText(context, 'إعادة إعداد الخطة')),
                          ),
                        if (run['status'] == 'failed' &&
                            (((run['execution_attempt'] as num?)?.toInt() ?? 0) > 0 || _hasExecutedToolCall(run, data.toolCallsByRun[run['id'].toString()] ?? const <Map<String, dynamic>>[])))
                          Text(
                            codexText(context, 'توقف بعد بدء التنفيذ. راجع سجل الأدوات قبل إعادة المحاولة لتجنب تكرار إجراء ناجح.'),
                            style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.error),
                          ),
                        if (['queued', 'awaiting_approval', 'running'].contains(run['status']) &&
                            (run['requested_by_uid'] == currentUid || canManage))
                          TextButton.icon(
                            onPressed: () => _cancelRun(run),
                            icon: const Icon(Icons.cancel_outlined),
                            label: Text(codexText(context, 'إلغاء')),
                          ),
                      ]),
                    ]),
                  )),
                const SizedBox(height: 8),
                if (_hasMoreRuns || _loadingMoreRuns)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: OutlinedButton.icon(
                        onPressed: _loadingMoreRuns ? null : _loadMoreRuns,
                        icon: _loadingMoreRuns
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.expand_more),
                        label: Text(codexText(context, _loadingMoreRuns ? 'جاري تحميل المزيد...' : 'تحميل 40 عملية تشغيل إضافية')),
                      ),
                    ),
                  ),
                Text(codexText(context, 'الأدوات تُنفّذ من الخادم بعد إعادة فحص الصلاحيات. أدوات الكتابة تتطلب موافقة بشرية.'),
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ]);
            },
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(codexText(context, 'إغلاق'))),
          IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh)),
        ],
      ),
    );
  }
}

class _AgentConsoleSnapshot {
  const _AgentConsoleSnapshot(
    this.agents, this.runs, this.toolCallsByRun, this.approvalsByRun,
  );
  final List<Map<String, dynamic>> agents;
  final List<Map<String, dynamic>> runs;
  final Map<String, List<Map<String, dynamic>>> toolCallsByRun;
  final Map<String, List<Map<String, dynamic>>> approvalsByRun;
}

class _AgentConsoleTitle extends StatelessWidget {
  const _AgentConsoleTitle();
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(16),
      gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF2563EB), Color(0xFF173B86), Color(0xFF1C2A3D)]),
    ),
    child: Row(children: [
      const Icon(Icons.smart_toy_rounded, color: Colors.white, size: 24),
      const SizedBox(width: 10),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('CODEX AGENT CONTROL', style: TextStyle(color: Color(0xFFDCE8FF), fontSize: 9, letterSpacing: 1.2, fontWeight: FontWeight.w900)),
        const SizedBox(height: 3),
        Text(codexText(context, 'إدارة AI Agents وتشغيلها'), style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w900)),
      ])),
    ]),
  );
}
