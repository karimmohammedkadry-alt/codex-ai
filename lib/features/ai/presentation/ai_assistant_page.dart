import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import '../../../core/widgets/codex_loading_skeleton.dart';
import '../../../core/widgets/codex_page_header.dart';
import '../data/ai_agent_repository.dart';

class AiAssistantPage extends ConsumerStatefulWidget {
  const AiAssistantPage({super.key});

  @override
  ConsumerState<AiAssistantPage> createState() => _AiAssistantPageState();
}

class _AiAssistantPageState extends ConsumerState<AiAssistantPage> {
  final _prompt = TextEditingController();
  late Future<Map<String, dynamic>> _agentFuture;
  late Future<List<Map<String, dynamic>>> _runsFuture;
  bool _working = false;
  String? _answer;
  String? _error;
  Map<String, dynamic>? _pendingRun;

  static const _suggestions = <String>[
    'حلل المهام المتاحة لي، وحدد المتأخر والقريب من موعده.',
    'حلل المشروعات المتاحة لي، وحدد المتأخر والقريب من موعد التسليم.',
    'حلل فرص البيع المفتوحة حسب المراحل والقيمة المتوقعة والعملة.',
    'لخص المهام المتاحة لي حسب الحالة.',
    'لخص المشروعات المتاحة لي حسب الحالة.',
    'لخص حالة العملاء والمتابعات المستحقة والقادمة.',
    'حلل فرص البيع المفتوحة حسب المرحلة والعملة.',
    'حلل أداء فريق المبيعات حسب الفرص الجديدة والـPipeline والمتابعات المسجلة لكل موظف.',
    'اكتشف العملاء الجدد اللي ممكن يكونوا فرص بيع ومفيش لهم فرصة مفتوحة حاليًا.',
    'قارن أداء آخر 30 يوم بالـ30 يوم اللي قبلهم في المهام والمشروعات والمبيعات.',
    'حلل ضغط الشغل على مستوى الفريق حسب الحالة والأولوية والوقت المسجل.',
    'حلل تحقيق أهداف الفريق حسب القسم والمؤشر للفترة الحالية.',
    'اعمل ملخص تشغيلي للأقسام اللي عندي صلاحية أشوفها.',
    'راجع تحقيق الأهداف للفترة الحالية.',
    'جهز تقريرًا تشغيليًا من البيانات المسموح لي أشوفها.',
    'اقترح أولويات متابعة العملاء من غير إرسال أي رسائل.',
    'جهز مسودة عرض سعر، واسألني عن اسم العميل والبنود والأسعار لو أي بيانات ناقصة، من غير إرسال العرض.',
    'قسّم المشروع المحدد لمهام واضحة ومترتبة، واعرضها للموافقة قبل الإنشاء.',
    'أنشئ مهمة لموظف من فريقي، واسألني عن اسمه وتفاصيل المهمة لو ناقصة.',
    'حلل توزيع ضغط الشغل على الموظفين، ووضح المهام المتأخرة والعاجلة لكل موظف.',
    'انقل مهمة موجودة من موظف لموظف تاني بعد ما نراجع اسم المهمة والموظف.',
    'حلل تحقيق كل موظف لأهدافه الحالية وقارن المستهدف بالفعلي.',
    'اعرض العملاء اللي متابعتهم متأخرة أو اللي مفيش لهم موعد متابعة.',
    'جهزلي مسودات رسائل متابعة بالعربي والإنجليزي للعملاء اللي محتاجين متابعة، من غير إرسال.',
    'لخص حالة عميل باسمه من البيانات المسموح لي أشوفها.',
    'حلل فرصة بيع محددة بالاسم وحدد وضعها الحالي.',
    'اقترح خطوات عملية لإغلاق فرصة بيع محددة بالاسم.',
    'حلل المهام اللي متعطلة بسبب اعتمادها على مهام تانية، من غير عرض تفاصيل الموظفين.',
    'حلل معدل إنجاز المهام والوقت التقديري مقابل الفعلي.',
    'اعمل ملخصًا تشغيليًا من المهام والمشروعات والعملاء والمبيعات المتاحة لي.',
    'اقترح أولويات عملية بناءً على ملخص المهام والمشروعات.',
    'اقترح خطوات عامة لتحسين متابعة العملاء بناءً على البيانات المتاحة.',
    'أنشئ مهمة لنفسي بعنوان: مراجعة أولويات الأسبوع.',
  ];

  @override
  void initState() {
    super.initState();
    _agentFuture = _loadAgent();
    _runsFuture = _loadRecentRuns();
  }

  @override
  void dispose() {
    _prompt.dispose();
    super.dispose();
  }

  Future<Map<String, dynamic>> _loadAgent() async {
    final client = ref.read(supabaseClientProvider);
    if (client == null) {
      throw const AiAgentException('اتصال CODEX بقاعدة البيانات غير متاح.');
    }
    return AiAgentRepository(client).loadOperationsAgent();
  }

  AiAgentRepository? _repository() {
    final client = ref.read(supabaseClientProvider);
    return client == null ? null : AiAgentRepository(client);
  }

  Future<List<Map<String, dynamic>>> _loadRecentRuns() async {
    final repository = _repository();
    if (repository == null) {
      throw const AiAgentException('اتصال CODEX بقاعدة البيانات غير متاح.');
    }
    return repository.loadRecentRuns();
  }

  Map<String, dynamic> _approvalRun(Map<String, dynamic> row) {
    final trace = row['tool_trace'];
    final calls = trace is Map ? trace['calls'] : null;
    final tools = calls is List
        ? calls
            .whereType<Map>()
            .map((call) => call['tool_key']?.toString() ?? '')
            .where((key) => key.isNotEmpty)
            .toList()
        : <String>[];
    return {
      ...row,
      'run_id': row['id'],
      'summary': row['output_summary'],
      'proposed_tools': tools,
    };
  }

  Future<void> _ask(String agentId, [String? suggestion]) async {
    final prompt = (suggestion ?? _prompt.text).trim();
    if (prompt.length < 3 || _working) return;

    setState(() {
      _working = true;
      _error = null;
      _pendingRun = null;
      _answer = null;
    });

    try {
      final result = await _repository()!.plan(agentId: agentId, prompt: prompt);
      if (!mounted) return;
      final status = result['status']?.toString() ?? 'unknown';
      final needsApproval = result['approval_required'] == true ||
          status == 'awaiting_approval';
      setState(() {
        _answer = _resultSummary(result);
        _pendingRun = needsApproval ? result : null;
        _runsFuture = _loadRecentRuns();
        _prompt.clear();
      });
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _approveAndExecute([String? selectedRunId, String? requestedByUid]) async {
    final runId = selectedRunId ?? _pendingRun?['run_id']?.toString();
    if (runId == null || runId.isEmpty || _working) return;
    setState(() {
      _working = true;
      _error = null;
    });
    var reviewRecorded = false;
    try {
      final repository = _repository()!;
      await repository.review(runId: runId, decision: 'approved');
      reviewRecorded = true;
      final currentUserId = ref.read(supabaseClientProvider)?.auth.currentUser?.id;
      if (requestedByUid != null && requestedByUid != currentUserId) {
        if (!mounted) return;
        setState(() {
          _answer = 'تمت الموافقة على الخطة. صاحب الطلب هو اللي يقدر ينفّذها من حسابه.';
          if (_pendingRun?['run_id']?.toString() == runId) _pendingRun = null;
          _runsFuture = _loadRecentRuns();
        });
        return;
      }
      final result = await repository.execute(runId);
      if (!mounted) return;
      setState(() {
        _answer = _resultSummary(result);
        if (_pendingRun?['run_id']?.toString() == runId) _pendingRun = null;
        _runsFuture = _loadRecentRuns();
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = _friendlyError(error);
          if (reviewRecorded && _pendingRun?['run_id']?.toString() == runId) {
            _pendingRun = null;
          }
          if (reviewRecorded) _runsFuture = _loadRecentRuns();
        });
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }


  Future<void> _executeQueuedRun(String runId) async {
    if (runId.isEmpty || _working) return;
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      final result = await _repository()!.execute(runId);
      if (!mounted) return;
      setState(() {
        _answer = _resultSummary(result);
        _runsFuture = _loadRecentRuns();
      });
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _rejectRun([String? selectedRunId]) async {
    final runId = selectedRunId ?? _pendingRun?['run_id']?.toString();
    if (runId == null || runId.isEmpty || _working) return;
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      await _repository()!.review(runId: runId, decision: 'rejected');
      if (!mounted) return;
      setState(() {
        _answer = 'تم رفض الخطة. لم يتم تنفيذ أي إجراء مقترح.';
        if (_pendingRun?['run_id']?.toString() == runId) _pendingRun = null;
        _runsFuture = _loadRecentRuns();
      });
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _cancelRun([String? selectedRunId]) async {
    final runId = selectedRunId ?? _pendingRun?['run_id']?.toString();
    if (runId == null || runId.isEmpty || _working) return;
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      await _repository()!.cancel(runId);
      if (!mounted) return;
      setState(() {
        _answer = 'تم إلغاء الطلب. لم يتم تنفيذ الإجراءات المعلقة.';
        if (_pendingRun?['run_id']?.toString() == runId) _pendingRun = null;
        _runsFuture = _loadRecentRuns();
      });
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }


  Widget _buildRunHistory(bool canManage) {
    final currentRunId = _pendingRun?['run_id']?.toString();
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _runsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.all(18),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasError) {
          return Card(
            child: ListTile(
              leading: const Icon(Icons.history_rounded),
              title: const Text('سجل طلبات المساعد'),
              subtitle: const Text('تعذر تحميل السجل حسب صلاحيات الحساب الحالية.'),
              trailing: IconButton(
                onPressed: () => setState(() => _runsFuture = _loadRecentRuns()),
                icon: const Icon(Icons.refresh_rounded),
              ),
            ),
          );
        }
        final rows = snapshot.data ?? const <Map<String, dynamic>>[];
        final currentUserId = ref.read(supabaseClientProvider)?.auth.currentUser?.id;
        final visibleRows = rows
            .where((row) => row['id']?.toString() != currentRunId)
            .toList(growable: false);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'سجل طلبات المساعد',
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
                  ),
                ),
                TextButton.icon(
                  onPressed: _working
                      ? null
                      : () => setState(() => _runsFuture = _loadRecentRuns()),
                  icon: const Icon(Icons.refresh_rounded, size: 17),
                  label: const Text('تحديث'),
                ),
              ],
            ),
            if (visibleRows.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('لسه مفيش طلبات سابقة ظاهرة في السجل.'),
                ),
              ),
            for (final row in visibleRows)
              if (row['status'] == 'awaiting_approval')
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _ApprovalCard(
                    run: _approvalRun(row),
                    canManage: canManage && row['requested_by_uid'] != currentUserId,
                    working: _working,
                    onApprove: () => _approveAndExecute(row['id']?.toString(), row['requested_by_uid']?.toString()),
                    onReject: () => _rejectRun(row['id']?.toString()),
                    onCancel: () => _cancelRun(row['id']?.toString()),
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _RunHistoryCard(
                    run: row,
                    canExecute: row['status'] == 'queued' && row['requested_by_uid'] == currentUserId,
                    working: _working,
                    onExecute: () => _executeQueuedRun(row['id']?.toString() ?? ''),
                  ),
                ),
          ],
        );
      },
    );
  }

  String _friendlyError(Object error) {
    if (error is AiAgentException) return error.message;
    return 'حصلت مشكلة أثناء الاتصال بالمساعد. حاول تاني بعد شوية.';
  }

  String _resultSummary(Map<String, dynamic> result) {
    final summary = result['summary']?.toString();
    final results = result['results'] ?? result['tool_results'];
    if (results is! List || results.isEmpty) {
      return summary ?? 'تمت معالجة الطلب بنجاح.';
    }
    final details = results.map((item) {
      if (item is! Map) return item.toString();
      final tool = item['tool_key']?.toString() ?? 'نتيجة';
      final output = item['output'];
      final encodedOutput = JsonEncoder.withIndent('  ').convert(output ?? item);
      return '$tool\n$encodedOutput';
    }).join('\n\n');
    return [if (summary != null && summary.isNotEmpty) summary, details].join('\n\n');
  }

  @override
  Widget build(BuildContext context) {
    final canManage = ref.watch(accessPolicyProvider)
            .valueOrNull
            ?.allows(CodexPermission.manageAi) ??
        false;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('مساعد CODEX'),
          actions: [
            IconButton(
              tooltip: 'إعادة تحميل المساعد',
              onPressed: _working
                  ? null
                  : () => setState(() {
                        _agentFuture = _loadAgent();
                        _answer = null;
                        _error = null;
                        _pendingRun = null;
                        _runsFuture = _loadRecentRuns();
                      }),
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        body: FutureBuilder<Map<String, dynamic>>(
          future: _agentFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const CodexLoadingSkeleton();
            }
            if (snapshot.hasError || !snapshot.hasData) {
              return _AgentUnavailable(
                message: snapshot.hasError ? 'تعذر تحميل إعدادات المساعد. راجع اتصال النظام وصلاحيات الحساب.' : 'مساعد العمليات غير متاح.',
                onRetry: () => setState(() => _agentFuture = _loadAgent()),
              );
            }

            final agent = snapshot.data!;
            final agentId = agent['id']?.toString() ?? '';
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const CodexPageHeader(
                  icon: Icons.auto_awesome_rounded,
                  title: 'مساعد CODEX الذكي',
                  subtitle:
                      'مساعد تشغيلي يفهم بيانات العمل المتاحة لحسابك ويحوّلها لتحليل وخطوات قابلة للتنفيذ.',
                ),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.verified_user_outlined, size: 22),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Text(
                                agent['name']?.toString() ?? 'CODEX Operations Assistant',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 16,
                                ),
                              ),
                            ),
                            _StatusPill(
                              label: agent['enabled'] == true ? 'متاح' : 'غير متاح',
                              active: agent['enabled'] == true,
                            ),
                          ],
                        ),
                        const SizedBox(height: 9),
                        const Text(
                          'البيانات اللي يقدر المساعد يشوفها بتتحدد حسب صلاحيات حسابك. التحليل والاستعلام مش بيغيّروا بيانات النظام؛ إنشاء مهمة أو أي إجراء تشغيلي محتاج مراجعة وموافقة بشرية قبل التنفيذ.',
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'اسأل مساعد CODEX',
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _prompt,
                          minLines: 3,
                          maxLines: 6,
                          maxLength: 3000,
                          textInputAction: TextInputAction.newline,
                          decoration: const InputDecoration(
                            hintText: 'اكتب سؤالك أو المهمة اللي عايز المساعد يساعدك فيها...',
                            border: OutlineInputBorder(),
                            alignLabelWithHint: true,
                          ),
                        ),
                        const SizedBox(height: 8),
                        FilledButton.icon(
                          onPressed: _working || agentId.isEmpty
                              ? null
                              : () => _ask(agentId),
                          icon: _working
                              ? const SizedBox(
                                  width: 17,
                                  height: 17,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.send_rounded),
                          label: Text(_working ? 'جاري التحليل...' : 'إرسال للمساعد'),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'ابدأ بطلب جاهز',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final suggestion in _suggestions)
                              ActionChip(
                                label: Text(suggestion),
                                onPressed: _working
                                    ? null
                                    : () => _ask(agentId, suggestion),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  _MessageCard(
                    icon: Icons.error_outline_rounded,
                    color: Theme.of(context).colorScheme.error,
                    title: 'تعذر إكمال الطلب',
                    message: _error!,
                  ),
                ],
                if (_answer != null) ...[
                  const SizedBox(height: 12),
                  _MessageCard(
                    icon: Icons.auto_awesome_outlined,
                    color: Theme.of(context).colorScheme.primary,
                    title: 'نتيجة المساعد',
                    message: _answer!,
                  ),
                ],
                if (_pendingRun != null) ...[
                  const SizedBox(height: 12),
                  _ApprovalCard(
                    run: _pendingRun!,
                    canManage: false,
                    working: _working,
                    onApprove: () => _approveAndExecute(),
                    onReject: () => _rejectRun(),
                    onCancel: () => _cancelRun(),
                  ),
                ],
                const SizedBox(height: 12),
                _buildRunHistory(canManage),
                const SizedBox(height: 20),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _AgentUnavailable extends StatelessWidget {
  const _AgentUnavailable({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_outlined, size: 42),
            const SizedBox(height: 12),
            const Text(
              'مساعد CODEX غير جاهز',
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18),
            ),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('إعادة المحاولة'),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.active});
  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final color = active ? Colors.green.shade700 : Colors.orange.shade800;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withOpacity(.09),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Text(
        label,
        style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w800),
      ),
    );
  }
}


class _RunHistoryCard extends StatelessWidget {
  const _RunHistoryCard({required this.run, this.canExecute = false, this.working = false, this.onExecute});

  final Map<String, dynamic> run;
  final bool canExecute;
  final bool working;
  final VoidCallback? onExecute;

  @override
  Widget build(BuildContext context) {
    final status = run['status']?.toString() ?? 'unknown';
    final prompt = run['input_summary']?.toString() ?? 'طلب بدون وصف';
    final result = run['output_summary']?.toString();
    final error = run['error_message']?.toString();
    final timestamp = DateTime.tryParse(run['created_at']?.toString() ?? '')?.toLocal();
    final day = timestamp?.day.toString().padLeft(2, '0') ?? '';
    final month = timestamp?.month.toString().padLeft(2, '0') ?? '';
    final year = timestamp?.year.toString() ?? '';
    final hour = timestamp?.hour.toString().padLeft(2, '0') ?? '';
    final minute = timestamp?.minute.toString().padLeft(2, '0') ?? '';
    final dateLabel = timestamp == null ? '' : '$day/$month/$year  $hour:$minute';
    final statusLabel = switch (status) {
      'succeeded' => 'اكتمل',
      'partial' => 'اكتمل جزئيًا',
      'failed' => 'فشل',
      'cancelled' => 'اتلغى',
      'queued' => 'في الانتظار',
      'running' => 'جاري التنفيذ',
      'awaiting_approval' => 'محتاج موافقة',
      _ => status,
    };
    final statusColor = switch (status) {
      'succeeded' => Colors.green.shade700,
      'partial' => Colors.orange.shade800,
      'failed' => Theme.of(context).colorScheme.error,
      'cancelled' => Colors.grey.shade700,
      'awaiting_approval' => Colors.orange.shade800,
      _ => Theme.of(context).colorScheme.primary,
    };
    return Card(
      child: ExpansionTile(
        leading: Icon(Icons.history_rounded, color: statusColor),
        title: Text(
          prompt,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Text(
            [statusLabel, if (dateLabel.isNotEmpty) dateLabel].join(' • '),
            style: TextStyle(color: statusColor, fontSize: 11, fontWeight: FontWeight.w700),
          ),
        ),
        children: [
          if (canExecute)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: FilledButton.icon(
                  onPressed: working ? null : onExecute,
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('تنفيذ الخطة الموافق عليها'),
                ),
              ),
            ),
          if (result != null && result.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: SelectableText(result),
              ),
            ),
          if (error != null && error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(error, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            ),
          if ((result == null || result.isEmpty) && (error == null || error.isEmpty))
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text('مفيش تفاصيل إضافية محفوظة للطلب ده.'),
              ),
            ),
        ],
      ),
    );
  }
}

class _MessageCard extends StatelessWidget {
  const _MessageCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: color),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(title, style: const TextStyle(fontWeight: FontWeight.w900)),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SelectableText(message),
          ],
        ),
      ),
    );
  }
}

class _ApprovalCard extends StatelessWidget {
  const _ApprovalCard({
    required this.run,
    required this.canManage,
    required this.working,
    required this.onApprove,
    required this.onReject,
    required this.onCancel,
  });

  final Map<String, dynamic> run;
  final bool canManage;
  final bool working;
  final VoidCallback onApprove;
  final VoidCallback onReject;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final proposed = (run['proposed_tools'] as List? ?? const [])
        .map((item) => item.toString())
        .toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.pending_actions_outlined),
                SizedBox(width: 9),
                Expanded(
                  child: Text(
                    'الخطة محتاجة موافقة',
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text('المساعد اقترح إجراء أو أكتر ممكن يغيّر بيانات النظام. راجع الخطة قبل السماح بالتنفيذ.'),
            if (proposed.isNotEmpty) ...[
              const SizedBox(height: 10),
              for (final tool in proposed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: Row(
                    children: [
                      const Icon(Icons.arrow_back_ios_new_rounded, size: 12),
                      const SizedBox(width: 7),
                      Expanded(child: Text(tool)),
                    ],
                  ),
                ),
            ],
            const SizedBox(height: 12),
            if (canManage)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: working ? null : onApprove,
                    icon: const Icon(Icons.check_circle_outline),
                    label: const Text('موافقة وتنفيذ'),
                  ),
                  OutlinedButton.icon(
                    onPressed: working ? null : onReject,
                    icon: const Icon(Icons.close_rounded),
                    label: const Text('رفض'),
                  ),
                ],
              )
            else
              const Text(
                'الطلب مستني موافقة شخص تاني عنده صلاحية إدارة AI. صاحب الطلب مينفعش يوافق على طلبه بنفسه.',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            if (!canManage) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: working ? null : onCancel,
                icon: const Icon(Icons.cancel_outlined),
                label: const Text('إلغاء طلبي'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
