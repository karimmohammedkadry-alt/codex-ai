import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/localization/codex_localization.dart';
import 'ai_agent_console_dialog.dart';

class AiOperationsDashboardPanel extends ConsumerStatefulWidget {
  const AiOperationsDashboardPanel({super.key});

  @override
  ConsumerState<AiOperationsDashboardPanel> createState() =>
      _AiOperationsDashboardPanelState();
}

class _AiOperationsDashboardPanelState
    extends ConsumerState<AiOperationsDashboardPanel> {
  late Future<_AiOperationsSnapshot> _snapshot;
  _AiOperationsSnapshot? _cachedSnapshot;
  bool _refreshing=false;
  bool _refreshRequested=false;

  @override
  void initState() {
    super.initState();
    _snapshot = _loadAndCache();
  }

  Future<_AiOperationsSnapshot> _loadAndCache() async {
    final data = await _load();
    _cachedSnapshot = data;
    return data;
  }

  void _refresh() {
    if (_refreshing) { _refreshRequested = true; return; }
    setState(() { _refreshing = true; _snapshot = _loadAndCache(); });
    _snapshot.then((_) {}, onError: (Object error, StackTrace stackTrace) {
      if (mounted && _cachedSnapshot != null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر تحديث مؤشرات الوكلاء. البيانات الحالية ما زالت معروضة.'))));
      }
    }).whenComplete(() {
      if (!mounted) return;
      final refreshAgain = _refreshRequested;
      _refreshRequested = false;
      setState(() => _refreshing = false);
      if (refreshAgain) _refresh();
    });
  }

  Future<_AiOperationsSnapshot> _load() async {
    final db = ref.read(supabaseClientProvider);
    if (db == null) throw StateError('تعذر الاتصال بالخدمة');
    final since = DateTime.now()
        .subtract(const Duration(days: 7))
        .toUtc()
        .toIso8601String();

    Future<_AiOpsPagedRows> loadPagedRows(
      Future<List<dynamic>> Function(int from, int to) fetch,
    ) async {
      const pageSize = 500;
      const maxRows = 5000;
      final output = <Map<String, dynamic>>[];
      var offset = 0;
      while (offset < maxRows) {
        final end = (offset + pageSize > maxRows ? maxRows : offset + pageSize) - 1;
        final page = await fetch(offset, end);
        output.addAll(page.map((row) => Map<String, dynamic>.from(row)));
        if (page.length < end - offset + 1) {
          return _AiOpsPagedRows(output, false);
        }
        offset += page.length;
      }
      // One-row lookahead makes the cap visible instead of silently presenting
      // a partial result as a complete operational metric.
      final probe = await fetch(maxRows, maxRows);
      return _AiOpsPagedRows(output, probe.isNotEmpty);
    }

    final results = await Future.wait<_AiOpsPagedRows>([
      loadPagedRows((from, to) async => await db.from('codex_ai_agents')
          .select('id,enabled').order('id').range(from, to)),
      loadPagedRows((from, to) async => await db.from('codex_ai_agent_runs')
          .select('id,status,created_at')
          .gte('created_at', since)
          .order('created_at', ascending: false).order('id')
          .range(from, to)),
      loadPagedRows((from, to) async => await db.from('codex_ai_agent_run_approvals')
          .select('id,decision').eq('decision', 'pending')
          .order('id').range(from, to)),
    ]);
    final agents = results[0].rows;
    final runs = results[1].rows;
    final approvals = results[2].rows;
    final runIds = runs.map((run) => run['id'].toString()).toList();
    var failedCalls = 0;
    var toolCallsMayBeTruncated = false;
    if (runIds.isNotEmpty) {
      const batchSize = 200;
      for (var offset = 0; offset < runIds.length; offset += batchSize) {
        final batch = runIds.skip(offset).take(batchSize).toList();
        final calls = await loadPagedRows((from, to) async => await db
            .from('codex_ai_agent_tool_calls')
            .select('id,status')
            .inFilter('run_id', batch)
            .order('id')
            .range(from, to));
        failedCalls += calls.rows.where((call) => call['status'] == 'failed').length;
        toolCallsMayBeTruncated = toolCallsMayBeTruncated || calls.truncated;
      }
    }
    return _AiOperationsSnapshot(
      agentCount: agents.length,
      enabledAgentCount: agents.where((agent) => agent['enabled'] == true).length,
      runs: runs,
      pendingApprovals: approvals.length,
      failedToolCalls: failedCalls,
      runWindowMayBeTruncated: results[1].truncated,
      agentsMayBeTruncated: results[0].truncated,
      approvalsMayBeTruncated: results[2].truncated,
      toolCallsMayBeTruncated: toolCallsMayBeTruncated,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _AiOperationsHeader(
              onRefresh: _refresh,
            ),
            const SizedBox(height: 8),
            FutureBuilder<_AiOperationsSnapshot>(
              future: _snapshot,
              builder: (context, state) {
                final data = state.data ?? _cachedSnapshot;
                if (data == null && state.connectionState == ConnectionState.waiting) {
                  return const LinearProgressIndicator();
                }
                if (data == null && state.hasError) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        codexText(context, 'تعذر تحميل مؤشرات الوكلاء الآن. حاول مرة أخرى.'),
                        style: TextStyle(color: colors.error),
                      ),
                      TextButton(onPressed: _refresh, child: Text(codexText(context, 'إعادة المحاولة'))),
                    ],
                  );
                }
                if (data == null) return const LinearProgressIndicator();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_refreshing) const LinearProgressIndicator(minHeight: 2),
                final succeeded = data.runs
                    .where((run) => run['status'] == 'succeeded').length;
                final failed = data.runs
                    .where((run) => run['status'] == 'failed').length;
                final running = data.runs
                    .where((run) => run['status'] == 'running').length;
                final queued = data.runs
                    .where((run) => ['queued', 'awaiting_approval']
                        .contains(run['status'])).length;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _AiOpsMetric(
                          label: 'الوكلاء المفعّلون',
                          value: '${data.enabledAgentCount}/${data.agentCount}',
                        ),
                        _AiOpsMetric(
                          label: 'تشغيل آخر 7 أيام',
                          value: data.runs.length.toString(),
                        ),
                        _AiOpsMetric(
                          label: 'موافقات معلّقة',
                          value: data.pendingApprovals.toString(),
                        ),
                        _AiOpsMetric(
                          label: 'أدوات فشلت',
                          value: data.failedToolCalls.toString(),
                        ),
                        _AiOpsMetric(label: 'اكتملت', value: succeeded.toString()),
                        _AiOpsMetric(label: 'فشلت', value: failed.toString()),
                        _AiOpsMetric(label: 'تعمل الآن', value: running.toString()),
                        _AiOpsMetric(label: 'بانتظار إجراء', value: queued.toString()),
                      ],
                    ),
                    if (data.runWindowMayBeTruncated ||
                        data.agentsMayBeTruncated ||
                        data.approvalsMayBeTruncated ||
                        data.toolCallsMayBeTruncated)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          codexText(context, 'بعض المؤشرات محدودة بأول 5000 سجل؛ الأرقام المعروضة قد تكون جزئية.'),
                          style: TextStyle(fontSize: 11, color: Colors.orange),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        codexText(context, 'تعكس المؤشرات نشاط الوكلاء المسجل خلال الفترة المحددة.'),
                        style: TextStyle(fontSize: 11, color: Colors.grey),
                      ),
                    ),
                  ],
                    ),
                );
              },
            ),
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton.icon(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => const AiAgentConsoleDialog(),
                ),
                icon: const Icon(Icons.settings_suggest_outlined),
                label: Text(codexText(context, 'فتح مركز إدارة AI Agents')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AiOperationsSnapshot {
  const _AiOperationsSnapshot({
    required this.agentCount,
    required this.enabledAgentCount,
    required this.runs,
    required this.pendingApprovals,
    required this.failedToolCalls,
    required this.runWindowMayBeTruncated,
    required this.agentsMayBeTruncated,
    required this.approvalsMayBeTruncated,
    required this.toolCallsMayBeTruncated,
  });

  final int agentCount;
  final int enabledAgentCount;
  final List<Map<String, dynamic>> runs;
  final int pendingApprovals;
  final int failedToolCalls;
  final bool runWindowMayBeTruncated;
  final bool agentsMayBeTruncated;
  final bool approvalsMayBeTruncated;
  final bool toolCallsMayBeTruncated;
}

class _AiOpsMetric extends StatelessWidget {
  const _AiOpsMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Chip(
      avatar: const Icon(Icons.insights_outlined, size: 16),
      label: Text('${codexText(context, label)}: $value'),
    );
  }
}


class _AiOperationsHeader extends StatelessWidget {
  const _AiOperationsHeader({required this.onRefresh});
  final VoidCallback onRefresh;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(17),
      gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF2563EB), Color(0xFF173B86), Color(0xFF080A0F)]),
    ),
    child: Row(children: [
      Container(width: 38, height: 38, decoration: BoxDecoration(color: Colors.white.withOpacity(.14), borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.smart_toy_rounded, color: Colors.white)),
      const SizedBox(width: 10),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('CODEX AI OPERATIONS', style: TextStyle(color: Color(0xFFDCE8FF), fontSize: 9, letterSpacing: 1.2, fontWeight: FontWeight.w900)),
        SizedBox(height: 3),
        Text(codexText(context, 'مؤشرات تشغيل الذكاء الاصطناعي'), style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w900)),
      ])),
      IconButton(tooltip: codexText(context, 'تحديث'), onPressed: onRefresh, icon: const Icon(Icons.refresh_rounded, color: Colors.white)),
    ]),
  );
}


class _AiOpsPagedRows {
  const _AiOpsPagedRows(this.rows, this.truncated);

  final List<Map<String, dynamic>> rows;
  final bool truncated;
}
