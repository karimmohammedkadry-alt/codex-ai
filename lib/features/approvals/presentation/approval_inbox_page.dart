import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import '../../../core/widgets/codex_loading_skeleton.dart';

String _approvalText(BuildContext context, String ar, String en) =>
    Localizations.localeOf(context).languageCode == 'ar' ? ar : en;

class ApprovalInboxPage extends ConsumerStatefulWidget {
  const ApprovalInboxPage({super.key});

  @override
  ConsumerState<ApprovalInboxPage> createState() => _ApprovalInboxPageState();
}

class _ApprovalInboxPageState extends ConsumerState<ApprovalInboxPage> {
  late Future<_ApprovalInboxData> _future;
  final Set<String> _busy = <String>{};

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_ApprovalInboxData> _load() async {
    final db = ref.read(supabaseClientProvider);
    if (db == null) throw StateError('Supabase is unavailable.');
    final policy = await ref.read(accessPolicyProvider.future);
    final uid = db.auth.currentUser?.id;
    final canReviewAttendance = policy.allows(CodexPermission.reviewAttendance) || policy.allows(CodexPermission.manageAttendance);
    final canReviewTargets = policy.allows(CodexPermission.manageTargets);
    final canReviewFinance = policy.allows(CodexPermission.manageFinance) && policy.allows(CodexPermission.viewFinance);
    final canReviewAi = policy.allows(CodexPermission.manageAi);
    final canReviewKnowledge = policy.allows(CodexPermission.manageKnowledge);
    final warnings = <String>[];

    Future<List<Map<String, dynamic>>> loadRows(
      String key,
      Future<List<dynamic>> Function() request,
    ) async {
      try {
        final rows = await request();
        return rows.map((row) => Map<String, dynamic>.from(row as Map)).toList();
      } catch (_) {
        warnings.add(key);
        return <Map<String, dynamic>>[];
      }
    }

    final results = await Future.wait([
      policy.allows(CodexPermission.reviewAttendance) ||
              policy.allows(CodexPermission.manageAttendance)
          ? loadRows('attendance', () => db
              .from('attendance_period_approvals')
              .select('id,employee_uid,period_start,period_end,present_days,late_days,absent_days,excused_days,worked_minutes,status,submitted_by_uid,submitted_at,review_comment')
              .eq('status', 'pending')
              .neq('submitted_by_uid', uid ?? '')
              .order('submitted_at', ascending: false)
              .limit(100))
          : Future.value(<Map<String, dynamic>>[]),
      policy.allows(CodexPermission.manageTargets)
          ? loadRows('targets', () => db
              .from('employee_target_updates')
              .select('id,target_id,employee_uid,progress_value,note,evidence_url,status,submitted_by_uid,created_at')
              .eq('status', 'pending')
              .neq('submitted_by_uid', uid ?? '')
              .order('created_at', ascending: false)
              .limit(100))
          : Future.value(<Map<String, dynamic>>[]),
      policy.allows(CodexPermission.manageFinance) &&
              policy.allows(CodexPermission.viewFinance)
          ? loadRows('finance', () => db
              .from('client_payment_reversals')
              .select('id,payment_id,invoice_id,amount,currency,reason,reference,status,requested_by_uid,created_at')
              .eq('status', 'pending')
              .neq('requested_by_uid', uid ?? '')
              .order('created_at', ascending: false)
              .limit(100))
          : Future.value(<Map<String, dynamic>>[]),
      policy.allows(CodexPermission.manageAi)
          ? loadRows('ai', () => db
              .from('codex_ai_agent_run_approvals')
              .select('id,run_id,requested_by_uid,decision,created_at')
              .eq('decision', 'pending')
              .neq('requested_by_uid', uid ?? '')
              .order('created_at', ascending: false)
              .limit(100))
          : Future.value(<Map<String, dynamic>>[]),
      canReviewKnowledge
          ? loadRows('knowledge', () => db
              .from('knowledge_articles')
              .select('id,title,category,author_uid,submitted_by_uid,submitted_at,review_due_at')
              .eq('status', 'pending_review')
              .neq('submitted_by_uid', uid ?? '')
              .order('submitted_at', ascending: false)
              .limit(100))
          : Future.value(<Map<String, dynamic>>[]),
    ]);

    final attendance = results[0];
    final targets = results[1];
    final reversals = results[2];
    final aiApprovals = results[3];
    final knowledgeArticles = results[4];

    final employeeIds = <String>{
      ...attendance.map((row) => row['employee_uid']?.toString() ?? ''),
      ...targets.map((row) => row['employee_uid']?.toString() ?? ''),
      ...knowledgeArticles.map((row) => row['author_uid']?.toString() ?? ''),
    }..remove('');
    final employeeNames = <String, String>{};
    if (employeeIds.isNotEmpty && policy.allows(CodexPermission.viewTeam)) {
      try {
        final directory = await db.rpc('get_codex_employee_directory');
        for (final row in directory as List) {
          final id = row['firebase_uid']?.toString();
          final name = row['full_name']?.toString();
          if (id != null && name != null && employeeIds.contains(id)) {
            employeeNames[id] = name;
          }
        }
      } catch (_) {
        warnings.add('directory');
      }
    }

    final runIds = aiApprovals
        .map((row) => row['run_id']?.toString() ?? '')
        .where((id) => id.isNotEmpty)
        .toList();
    final runsById = <String, Map<String, dynamic>>{};
    final agentNames = <String, String>{};
    if (runIds.isNotEmpty) {
      try {
        final runs = await db
            .from('codex_ai_agent_runs')
            .select('id,agent_id,status,input_summary,tool_trace,created_at')
            .inFilter('id', runIds);
        for (final raw in runs) {
          final run = Map<String, dynamic>.from(raw);
          runsById[run['id'].toString()] = run;
        }
        final agentIds = runsById.values
            .map((run) => run['agent_id']?.toString() ?? '')
            .where((id) => id.isNotEmpty)
            .toSet()
            .toList();
        if (agentIds.isNotEmpty) {
          final agents = await db
              .from('codex_ai_agents')
              .select('id,name')
              .inFilter('id', agentIds);
          for (final raw in agents) {
            agentNames[raw['id'].toString()] = raw['name']?.toString() ?? 'AI Agent';
          }
        }
      } catch (_) {
        warnings.add('ai_runs');
      }
    }

    return _ApprovalInboxData(
      attendance: attendance,
      targets: targets,
      reversals: reversals,
      aiApprovals: aiApprovals,
      canReviewAttendance: canReviewAttendance,
      canReviewTargets: canReviewTargets,
      canReviewFinance: canReviewFinance,
      canReviewAi: canReviewAi,
      knowledgeArticles: knowledgeArticles,
      canReviewKnowledge: canReviewKnowledge,
      runsById: runsById,
      employeeNames: employeeNames,
      agentNames: agentNames,
      warnings: warnings,
    );
  }

  void _refresh() {
    if (mounted) setState(() => _future = _load());
  }

  Future<void> _refreshAndWait() async {
    _refresh();
    try {
      await _future;
    } catch (_) {
      // The FutureBuilder renders the failure state.
    }
  }

  String _employeeLabel(_ApprovalInboxData data, dynamic uid) {
    final id = uid?.toString() ?? '';
    return data.employeeNames[id] ?? (id.isEmpty ? '—' : '${id.substring(0, id.length > 8 ? 8 : id.length)}…');
  }

  String _date(dynamic value) {
    final parsed = DateTime.tryParse(value?.toString() ?? '');
    if (parsed == null) return '—';
    final local = parsed.toLocal();
    return '${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
  }

  Future<String?> _askRejectionComment(String title) async {
    final controller = TextEditingController();
    String? error;
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: controller,
                autofocus: true,
                minLines: 2,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: _approvalText(context, 'سبب الرفض', 'Reason for rejection'),
                  errorText: error,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(_approvalText(context, 'إلغاء', 'Cancel')),
            ),
            FilledButton(
              onPressed: () {
                if (controller.text.trim().isEmpty) {
                  setDialogState(() => error = _approvalText(
                    context,
                    'اكتب سبب الرفض قبل المتابعة.',
                    'Enter a rejection reason to continue.',
                  ));
                  return;
                }
                Navigator.pop(dialogContext, controller.text.trim());
              },
              child: Text(_approvalText(context, 'تأكيد الرفض', 'Confirm rejection')),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    return result;
  }

  Future<bool> _confirmApproval() async {
    return await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(_approvalText(context, 'تأكيد اعتماد الطلب', 'Confirm approval')),
            content: Text(_approvalText(
              context,
              'هيتم تسجيل القرار في مسار الموافقة الأصلي، وممكن يترتب عليه تحديث بيانات فعلية في CODEX. راجع تفاصيل الطلب قبل المتابعة.',
              'This records the decision in the original approval workflow and may update live CODEX data. Review the request details before continuing.',
            )),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: Text(_approvalText(context, 'إلغاء', 'Cancel')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: Text(_approvalText(context, 'تأكيد الاعتماد', 'Confirm approval')),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<bool> _confirmReversal(String decision) async {
    return await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(_approvalText(
              context,
              decision == 'approved' ? 'اعتماد عكس الدفعة' : 'رفض عكس الدفعة',
              decision == 'approved' ? 'Approve payment reversal' : 'Reject payment reversal',
            )),
            content: Text(_approvalText(
              context,
              decision == 'approved'
                  ? 'سيتم عكس قيمة الدفعة وتحديث رصيد الفاتورة. راجع السبب والقيمة قبل التأكيد.'
                  : 'سيتم رفض طلب عكس الدفعة دون تغيير رصيد الفاتورة.',
              decision == 'approved'
                  ? 'This will reverse the payment amount and update the invoice balance. Verify the amount and reason before confirming.'
                  : 'This will reject the reversal request without changing the invoice balance.',
            )),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: Text(_approvalText(context, 'إلغاء', 'Cancel')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: Text(_approvalText(context, 'تأكيد', 'Confirm')),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _review(
    String kind,
    Map<String, dynamic> item,
    String decision,
  ) async {
    final id = item['id']?.toString() ?? '';
    final key = '$kind:$id';
    if (id.isEmpty || _busy.contains(key)) return;

    String? comment;
    if (decision == 'rejected' && kind != 'reversal') {
      comment = await _askRejectionComment(
        _approvalText(context, 'تسجيل سبب رفض الطلب', 'Record rejection reason'),
      );
      if (comment == null) return;
    } else if (kind == 'reversal') {
      if (!await _confirmReversal(decision)) return;
    } else if (decision == 'approved') {
      if (!await _confirmApproval()) return;
    }
    if (!mounted) return;

    final db = ref.read(supabaseClientProvider);
    final uid = db?.auth.currentUser?.id;
    if (db == null || uid == null) return;
    setState(() => _busy.add(key));
    try {
      switch (kind) {
        case 'attendance':
          await db.rpc('review_attendance_period', params: {
            'p_approval_id': id,
            'p_decision': decision,
            'p_comment': comment,
          });
          break;
        case 'target':
          final updated = await db
              .from('employee_target_updates')
              .update({
                'status': decision,
                'reviewed_by_uid': uid,
                'reviewed_at': DateTime.now().toUtc().toIso8601String(),
                'review_note': comment,
                'updated_at': DateTime.now().toUtc().toIso8601String(),
              })
              .eq('id', id)
              .eq('status', 'pending')
              .select('id')
              .maybeSingle();
          if (updated == null) throw StateError('Target update was already reviewed.');
          break;
        case 'reversal':
          await db.rpc('review_codex_payment_reversal', params: {
            'p_reversal_id': id,
            'p_decision': decision,
          });
          break;
        case 'ai':
          await db.rpc('review_codex_ai_agent_run', params: {
            'p_run_id': item['run_id'],
            'p_decision': decision,
            'p_comment': comment,
          });
          break;
        case 'knowledge':
          await db.rpc('review_knowledge_article', params: {
            'p_article_id': item['id'],
            'p_decision': decision,
            'p_comment': comment,
          });
          break;
        default:
          throw StateError('Unknown approval type.');
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(_approvalText(
            context,
            decision == 'approved' ? 'تم اعتماد الطلب.' : 'تم رفض الطلب.',
            decision == 'approved' ? 'Request approved.' : 'Request rejected.',
          )),
        ));
        _refresh();
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(_approvalText(
            context,
            'تعذر مراجعة الطلب. قد يكون تم التعامل معه بالفعل أو لا تملك الصلاحية.',
            'Could not review this request. It may already be handled or you may not have permission.',
          )),
        ));
      }
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  Widget _approvalCard({
    required String kind,
    required Map<String, dynamic> item,
    required String title,
    required String subtitle,
    required String id,
    bool actionsEnabled = true,
  }) {
    final busy = _busy.contains('$kind:$id');
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 5),
            Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 12),
            if (!actionsEnabled) ...[
              Text(
                _approvalText(
                  context,
                  'خطة الـAI لسه بتتجهز أو حالة الطلب اتغيرت. مش متاح اعتمادها دلوقتي.',
                  'The AI plan is still being prepared or the request state changed. Review is temporarily unavailable.',
                ),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
            ],
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: busy || !actionsEnabled ? null : () => _review(kind, item, 'approved'),
                  icon: busy
                      ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.check_rounded, size: 18),
                  label: Text(_approvalText(context, 'اعتماد', 'Approve')),
                ),
                OutlinedButton.icon(
                  onPressed: busy || !actionsEnabled ? null : () => _review(kind, item, 'rejected'),
                  icon: const Icon(Icons.close_rounded, size: 18),
                  label: Text(_approvalText(context, 'رفض', 'Reject')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _section(
    String title,
    IconData icon,
    List<Map<String, dynamic>> items,
    List<Widget> cards,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 14, 2, 8),
          child: Row(
            children: [
              Icon(icon, size: 20),
              const SizedBox(width: 8),
              Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16))),
              Chip(label: Text('${items.length}')),
            ],
          ),
        ),
        if (cards.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              _approvalText(context, 'لا توجد طلبات معلقة في القسم ده.', 'No pending requests in this section.'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          )
        else
          ...cards,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: Directionality.of(context),
      child: Scaffold(
        appBar: AppBar(
          title: Text(_approvalText(context, 'مركز الموافقات', 'Approval inbox')),
          actions: [
            IconButton(
              onPressed: _refresh,
              tooltip: _approvalText(context, 'تحديث', 'Refresh'),
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: FutureBuilder<_ApprovalInboxData>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const CodexLoadingSkeleton();
            }
            if (snapshot.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_approvalText(context, 'تعذر تحميل الموافقات.', 'Could not load approvals.')),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: _refresh,
                        icon: const Icon(Icons.refresh),
                        label: Text(_approvalText(context, 'إعادة المحاولة', 'Try again')),
                      ),
                    ],
                  ),
                ),
              );
            }
            final data = snapshot.data!;
            final attendanceCards = data.attendance.map((item) {
              final employee = _employeeLabel(data, item['employee_uid']);
              return _approvalCard(
                kind: 'attendance',
                item: item,
                id: item['id'].toString(),
                title: _approvalText(context, 'اعتماد حضور $employee', 'Attendance review — $employee'),
                subtitle: _approvalText(
                  context,
                  'الفترة: ${_date(item['period_start'])} إلى ${_date(item['period_end'])} • حضور: ${item['present_days']} • تأخير: ${item['late_days']} • غياب: ${item['absent_days']} • دقائق العمل: ${item['worked_minutes']}',
                  'Period: ${_date(item['period_start'])} to ${_date(item['period_end'])} • Present: ${item['present_days']} • Late: ${item['late_days']} • Absent: ${item['absent_days']} • Worked minutes: ${item['worked_minutes']}',
                ),
              );
            }).toList();

            final targetCards = data.targets.map((item) {
              final employee = _employeeLabel(data, item['employee_uid']);
              final note = item['note']?.toString().trim() ?? '';
              final evidence = item['evidence_url']?.toString().trim() ?? '';
              return _approvalCard(
                kind: 'target',
                item: item,
                id: item['id'].toString(),
                title: _approvalText(context, 'تحديث هدف — $employee', 'Target update — $employee'),
                subtitle: [
                  '${_approvalText(context, 'التقدم المرسل', 'Submitted progress')}: ${item['progress_value']}',
                  if (note.isNotEmpty) note,
                  if (evidence.isNotEmpty) '${_approvalText(context, 'الدليل', 'Evidence')}: $evidence',
                ].join(' • '),
              );
            }).toList();

            final reversalCards = data.reversals.map((item) {
              return _approvalCard(
                kind: 'reversal',
                item: item,
                id: item['id'].toString(),
                title: _approvalText(context, 'عكس دفعة — ${item['amount']} ${item['currency']}', 'Payment reversal — ${item['amount']} ${item['currency']}'),
                subtitle: '${item['reason']} • ${_approvalText(context, 'الفاتورة', 'Invoice')}: ${item['invoice_id']}',
              );
            }).toList();

            final aiCards = data.aiApprovals.map((item) {
              final run = data.runsById[item['run_id']?.toString()];
              final agentId = run?['agent_id']?.toString() ?? '';
              final agentName = data.agentNames[agentId] ?? 'AI Agent';
              final trace = run?['tool_trace'];
              final traceCalls = trace is Map && trace['calls'] is List
                  ? (trace['calls'] as List)
                  : const <dynamic>[];
              final calls = traceCalls.length;
              final plannedTools = traceCalls
                  .whereType<Map>()
                  .map((call) => call['tool_key']?.toString() ?? '')
                  .where((key) => key.isNotEmpty)
                  .toSet()
                  .toList();
              final planReady = run?['status'] == 'awaiting_approval' &&
                  trace is Map &&
                  trace['version'] == 1 &&
                  trace['plan_ready'] == true &&
                  trace['calls'] is List &&
                  (trace['planned_at']?.toString().isNotEmpty ?? false);
              final prompt = run?['input_summary']?.toString() ?? '';
              return _approvalCard(
                kind: 'ai',
                item: item,
                id: item['id'].toString(),
                title: _approvalText(context, 'اعتماد تشغيل $agentName', 'Approve run — $agentName'),
                subtitle: [
                  prompt.isEmpty ? item['run_id']?.toString() ?? '' : prompt,
                  '${_approvalText(context, 'إجراءات مخططة', 'Planned actions')}: $calls',
                  if (plannedTools.isNotEmpty)
                    '${_approvalText(context, 'الأدوات', 'Tools')}: ${plannedTools.join('، ')}',
                ].where((part) => part.isNotEmpty).join(' • '),
                actionsEnabled: planReady,
              );
            }).toList();

            final knowledgeCards = data.knowledgeArticles.map((item) {
              final author = _employeeLabel(data, item['author_uid']);
              return _approvalCard(
                kind: 'knowledge',
                item: item,
                id: item['id'].toString(),
                title: _approvalText(context, 'مراجعة مقال: ${item['title']}', 'Review article: ${item['title']}'),
                subtitle: '${item['category']} • ${_approvalText(context, 'الكاتب', 'Author')}: $author • ${_approvalText(context, 'تاريخ الإرسال', 'Submitted')}: ${_date(item['submitted_at'])}',
              );
            }).toList();

            final total = data.attendance.length + data.targets.length +
                data.reversals.length + data.aiApprovals.length + data.knowledgeArticles.length;

            return RefreshIndicator(
              onRefresh: _refreshAndWait,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          const Icon(Icons.fact_check_outlined, size: 28),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(_approvalText(context, 'طلبات تحتاج مراجعة', 'Requests awaiting review'), style: const TextStyle(fontWeight: FontWeight.w900)),
                                Text(_approvalText(context, 'كل قرار بيتنفذ من مساره الأصلي وبنفس صلاحيات قاعدة البيانات.', 'Each decision uses its original workflow and database permissions.'), style: Theme.of(context).textTheme.bodySmall),
                              ],
                            ),
                          ),
                          Text('$total', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w900)),
                        ],
                      ),
                    ),
                  ),
                  if (data.warnings.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        _approvalText(context, 'فيه قسم أو أكتر تعذر تحميل طلباته؛ راجع الصلاحيات والاتصال.', 'Some approval queues could not be loaded. Check access and connectivity.'),
                        style: TextStyle(color: Theme.of(context).colorScheme.error),
                      ),
                    ),
                  if (total == 0)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 34),
                      child: Column(
                        children: [
                          Icon(Icons.inbox_outlined, size: 48, color: Theme.of(context).colorScheme.onSurfaceVariant),
                          const SizedBox(height: 10),
                          Text(_approvalText(context, 'مفيش طلبات معلقة حاليًا.', 'There are no pending approvals right now.')),
                        ],
                      ),
                    ),
                  if (data.canReviewAttendance) _section(_approvalText(context, 'الحضور الشهري', 'Monthly attendance'), Icons.access_time_rounded, data.attendance, attendanceCards),
                  if (data.canReviewTargets) _section(_approvalText(context, 'تحديثات الأهداف', 'Target updates'), Icons.track_changes_rounded, data.targets, targetCards),
                  if (data.canReviewFinance) _section(_approvalText(context, 'عكس المدفوعات', 'Payment reversals'), Icons.payments_outlined, data.reversals, reversalCards),
                  if (data.canReviewAi) _section(_approvalText(context, 'تشغيل AI Agents', 'AI Agent runs'), Icons.auto_awesome_outlined, data.aiApprovals, aiCards),
                  if (data.canReviewKnowledge) _section(_approvalText(context, 'مراجعة قاعدة المعرفة', 'Knowledge article reviews'), Icons.menu_book_outlined, data.knowledgeArticles, knowledgeCards),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _ApprovalInboxData {
  const _ApprovalInboxData({
    required this.attendance,
    required this.targets,
    required this.reversals,
    required this.aiApprovals,
    required this.canReviewAttendance,
    required this.canReviewTargets,
    required this.canReviewFinance,
    required this.canReviewAi,
    required this.knowledgeArticles,
    required this.canReviewKnowledge,
    required this.runsById,
    required this.employeeNames,
    required this.agentNames,
    required this.warnings,
  });

  final List<Map<String, dynamic>> attendance;
  final List<Map<String, dynamic>> targets;
  final List<Map<String, dynamic>> reversals;
  final List<Map<String, dynamic>> aiApprovals;
  final bool canReviewAttendance;
  final bool canReviewTargets;
  final bool canReviewFinance;
  final bool canReviewAi;
  final List<Map<String, dynamic>> knowledgeArticles;
  final bool canReviewKnowledge;
  final Map<String, Map<String, dynamic>> runsById;
  final Map<String, String> employeeNames;
  final Map<String, String> agentNames;
  final List<String> warnings;
}
