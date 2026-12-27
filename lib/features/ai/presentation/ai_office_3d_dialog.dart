import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/localization/codex_localization.dart';

class AiOffice3dDialog extends ConsumerStatefulWidget {
  const AiOffice3dDialog({super.key});

  @override
  ConsumerState<AiOffice3dDialog> createState() => _AiOffice3dDialogState();
}

class _AiOffice3dDialogState extends ConsumerState<AiOffice3dDialog> {
  late Future<_OfficeSnapshot> _snapshot;

  @override
  void initState() {
    super.initState();
    _snapshot = _load();
  }

  Future<_OfficeSnapshot> _load() async {
    final db = ref.read(supabaseClientProvider);
    if (db == null) throw StateError('Supabase غير متصل');

    List<Map<String, dynamic>> employees = [];
    List<Map<String, dynamic>> agents = [];
    List<Map<String, dynamic>> tasks = [];
    List<Map<String, dynamic>> runs = [];
    final unavailable = <String>{};

    try {
      final rows = await db.rpc('get_codex_employee_directory');
      employees = (rows as List)
          .where((row) => row['is_active'] == true)
          .map((row) => Map<String, dynamic>.from(row))
          .take(100)
          .toList();
    } catch (_) {
      unavailable.add('الفريق');
    }

    try {
      final rows = await db.from('codex_ai_agents')
          .select('id,name,department_key,enabled')
          .order('created_at', ascending: false)
          .limit(100);
      agents = (rows as List)
          .map((row) => Map<String, dynamic>.from(row)).toList();
    } catch (_) {
      unavailable.add('الوكلاء');
    }

    try {
      final rows = await db.from('tasks')
          .select('id,assigned_to_uid,status,due_at')
          .limit(500);
      tasks = (rows as List)
          .map((row) => Map<String, dynamic>.from(row)).toList();
    } catch (_) {
      unavailable.add('المهام');
    }

    try {
      final rows = await db.from('codex_ai_agent_runs')
          .select('id,agent_id,status,created_at')
          .order('created_at', ascending: false)
          .limit(100);
      runs = (rows as List)
          .map((row) => Map<String, dynamic>.from(row)).toList();
    } catch (_) {
      unavailable.add('نشاط الوكلاء');
    }

    return _OfficeSnapshot(employees, agents, tasks, runs, unavailable);
  }

  String _personName(Map<String, dynamic> row) {
    final value = (row['full_name'] ?? '').toString().trim();
    return value.isEmpty ? 'موظف' : value;
  }

  String _agentState(Map<String, dynamic> agent, _OfficeSnapshot data) {
    if (agent['enabled'] != true) return 'متوقف';
    final latest = data.runs.where((run) => run['agent_id'] == agent['id']).toList();
    if (latest.isEmpty) return 'مفعّل — لا يوجد تشغيل مسجل';
    final status = latest.first['status']?.toString() ?? 'unknown';
    switch (status) {
      case 'running':
        return 'يعمل الآن';
      case 'queued':
      case 'awaiting_approval':
        return 'ينتظر إجراء';
      case 'failed':
        return 'آخر تشغيل فشل';
      case 'succeeded':
        return 'آخر تشغيل اكتمل';
      case 'cancelled':
        return 'آخر تشغيل أُلغي';
      default:
        return 'آخر حالة: $status';
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Directionality(
      textDirection: Directionality.of(context),
      child: AlertDialog(
        title: const _AiOfficeTitle(),
        content: SizedBox(
          width: MediaQuery.sizeOf(context).width < 980 ? MediaQuery.sizeOf(context).width * .88 : 900,
          height: MediaQuery.sizeOf(context).height * .78,
          child: FutureBuilder<_OfficeSnapshot>(
            future: _snapshot,
            builder: (context, state) {
              if (state.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (state.hasError) {
                return Center(child: Text(codexText(context, 'تعذر تحميل المكتب. تحقق من الاتصال والصلاحيات ثم حاول مرة أخرى.')));
              }
              final data = state.data!;
              final activeAgents = data.agents.where((agent) => agent['enabled'] == true).length;
              final openTasks = data.tasks.where((task) =>
                  !['done', 'completed', 'cancelled'].contains(
                    task['status']?.toString().toLowerCase(),
                  )).length;
              final runningAgents = data.agents.where((agent) {
                if (agent['enabled'] != true) return false;
                return data.runs.any((run) =>
                    run['agent_id'] == agent['id'] && run['status'] == 'running');
              }).length;
              return ListView(
                children: [
                  Container(
                    height: 260,
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: CustomPaint(
                      painter: _IsometricOfficePainter(
                        humanCount: data.employees.length,
                        agentCount: data.agents.length,
                        activeAgentCount: activeAgents,
                        runningAgentCount: runningAgents,
                        primary: colors.primary,
                        secondary: colors.secondary,
                        outline: colors.outlineVariant,
                      ),
                      child: const SizedBox.expand(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _OfficeMetric(label: codexText(context, 'موظفون ظاهرون'), value: data.employees.length.toString()),
                      _OfficeMetric(label: codexText(context, 'وكلاء AI'), value: data.agents.length.toString()),
                      _OfficeMetric(label: codexText(context, 'وكلاء مفعّلون'), value: activeAgents.toString()),
                      _OfficeMetric(label: codexText(context, 'وكلاء يعملون الآن'), value: runningAgents.toString()),
                      _OfficeMetric(label: codexText(context, 'مهام مفتوحة ضمن السجلات المقروءة'), value: openTasks.toString()),
                    ],
                  ),
                  if (data.unavailable.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(
                        codexText(context, 'بيانات لم تسمح الصلاحيات بقراءتها: ${data.unavailable.map((item) => codexText(context, item)).join('، ')}. لا يتم عرض نشاط افتراضي.'),
                        style: TextStyle(color: colors.error, fontSize: 12),
                      ),
                    ),
                  const SizedBox(height: 14),
                  Text(codexText(context, 'الفريق البشري'), style: Theme.of(context).textTheme.titleMedium),
                  if (data.employees.isEmpty)
                    ListTile(title: Text(codexText(context, 'لا توجد بيانات فريق متاحة للعرض.'))),
                  for (final employee in data.employees)
                    ListTile(
                      dense: true,
                      leading: const CircleAvatar(child: Icon(Icons.person_outline)),
                      title: Text(codexText(context, _personName(employee))),
                      subtitle: Text(
                        '${codexText(context, employee['department']?.toString() ?? 'بدون قسم')} • ${codexText(context, employee['role']?.toString() ?? 'موظف')}'
                        ' • ${data.tasks.where((task) => task['assigned_to_uid'] == employee['firebase_uid']).length} مهمة مسندة',
                      ),
                    ),
                  const Divider(),
                  Text(codexText(context, 'وكلاء الذكاء الاصطناعي'), style: Theme.of(context).textTheme.titleMedium),
                  if (data.agents.isEmpty)
                    ListTile(title: Text(codexText(context, 'لا توجد وكلاء مسجلون.'))),
                  for (final agent in data.agents)
                    ListTile(
                      dense: true,
                      leading: Icon(
                        Icons.smart_toy_outlined,
                        color: agent['enabled'] == true ? colors.primary : colors.outline,
                      ),
                      title: Text(agent['name']?.toString() ?? 'AI Agent'),
                      subtitle: Text(
                        '${codexText(context, agent['department_key']?.toString() ?? 'بدون قسم')} • ${codexText(context, _agentState(agent, data))}',
                      ),
                    ),
                  const Divider(),
                  Text(codexText(context, 'آخر نشاط مسجل'), style: Theme.of(context).textTheme.titleMedium),
                  if (data.runs.isEmpty)
                    ListTile(title: Text(codexText(context, 'لا توجد عمليات تشغيل مسجلة.'))),
                  for (final run in data.runs.take(12))
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.history),
                      title: Text(
                        data.agents.firstWhere(
                          (agent) => agent['id'] == run['agent_id'],
                          orElse: () => <String, dynamic>{'name': codexText(context, 'وكيل غير معروف')}, 
                        )['name']?.toString() ?? codexText(context, 'وكيل غير معروف'),
                      ),
                      subtitle: Text(
                        '${codexText(context, run['status']?.toString() ?? 'حالة غير معروفة')} • ${codexText(context, run['created_at']?.toString() ?? 'وقت غير متاح')}',
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      codexText(context, 'المشهد يعرض سجلات الموظفين والوكلاء والمهام وعمليات التشغيل المتاحة للمستخدم الحالي. الأعداد مقيدة بحدود القراءة المعروضة، وليست مؤشرات تاريخية شاملة.'),
                      style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => setState(() => _snapshot = _load()),
            child: Text(codexText(context, 'تحديث')),
          ),
          TextButton(onPressed: () => Navigator.pop(context), child: Text(codexText(context, 'إغلاق'))),
        ],
      ),
    );
  }
}

class _OfficeSnapshot {
  const _OfficeSnapshot(
    this.employees,
    this.agents,
    this.tasks,
    this.runs,
    this.unavailable,
  );

  final List<Map<String, dynamic>> employees;
  final List<Map<String, dynamic>> agents;
  final List<Map<String, dynamic>> tasks;
  final List<Map<String, dynamic>> runs;
  final Set<String> unavailable;
}

class _OfficeMetric extends StatelessWidget {
  const _OfficeMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Chip(
      avatar: const Icon(Icons.analytics_outlined, size: 16),
      label: Text('${codexText(context, label)}: $value'),
    );
  }
}

class _IsometricOfficePainter extends CustomPainter {
  const _IsometricOfficePainter({
    required this.humanCount,
    required this.agentCount,
    required this.activeAgentCount,
    required this.runningAgentCount,
    required this.primary,
    required this.secondary,
    required this.outline,
  });

  final int humanCount;
  final int agentCount;
  final int activeAgentCount;
  final int runningAgentCount;
  final Color primary;
  final Color secondary;
  final Color outline;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width / 720, size.height / 260).toDouble();
    canvas.save();
    canvas.translate((size.width / scale - 720) / 2, 0);
    canvas.scale(scale, scale);
    final floor = Paint()..color = const Color(0xFFE9EDF3);
    final wall = Paint()..color = const Color(0xFFF7F8FA);
    final edge = Paint()
      ..color = const Color(0xFFB7C1CE)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final floorPath = Path()
      ..moveTo(80, 92)
      ..lineTo(360, 26)
      ..lineTo(650, 104)
      ..lineTo(360, 226)
      ..close();
    canvas.drawPath(floorPath, floor);
    final backWall = Path()
      ..moveTo(80, 92)
      ..lineTo(80, 28)
      ..lineTo(360, 0)
      ..lineTo(360, 26)
      ..close();
    canvas.drawPath(backWall, wall);
    canvas.drawPath(floorPath, edge);
    canvas.drawLine(const Offset(80, 92), const Offset(360, 226), edge);
    canvas.drawLine(const Offset(650, 104), const Offset(360, 226), edge);

    final windowPaint = Paint()..color = const Color(0xFFD4E8F5);
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(150, 35, 78, 26), const Radius.circular(4)),
      windowPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(250, 25, 78, 24), const Radius.circular(4)),
      windowPaint,
    );

    void desk(double x, double y, {bool robot = false, bool active = false}) {
      final deskPaint = Paint()..color = robot ? const Color(0xFFDCE4F1) : const Color(0xFFC8D3DF);
      final deskPath = Path()
        ..moveTo(x, y)
        ..lineTo(x + 42, y - 12)
        ..lineTo(x + 82, y + 2)
        ..lineTo(x + 40, y + 18)
        ..close();
      canvas.drawPath(deskPath, deskPaint);
      canvas.drawPath(deskPath, edge);
      final dot = Paint()..color = active ? const Color(0xFF16A36A) : outline;
      canvas.drawCircle(Offset(x + 41, y - 2), 5, dot);
      final personPaint = Paint()..color = robot ? secondary : primary;
      canvas.drawCircle(Offset(x + 42, y + 25), robot ? 9 : 8, personPaint);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(x + 42, y + 43), width: 22, height: 19),
          const Radius.circular(5),
        ),
        personPaint,
      );
    }

    final humanSlots = humanCount.clamp(0, 6);
    final agentSlots = agentCount.clamp(0, 5);
    for (var i = 0; i < humanSlots; i++) {
      final x = 125.0 + (i % 3) * 145;
      final y = 112.0 + (i ~/ 3) * 75;
      desk(x, y);
    }
    for (var i = 0; i < agentSlots; i++) {
      final x = 185.0 + (i % 3) * 145;
      final y = 72.0 + (i ~/ 3) * 80;
      desk(x, y, robot: true, active: i < activeAgentCount);
    }

    final label = TextPainter(
      text: TextSpan(
        text: 'CODEX OFFICE  •  $humanCount TEAM  •  $agentCount AGENTS',
        style: const TextStyle(
          color: Color(0xFF344054),
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: 620);
    label.paint(canvas, const Offset(94, 238));
    final activeLabel = TextPainter(
      text: TextSpan(
        text: '$runningAgentCount RUNNING',
        style: const TextStyle(
          color: Color(0xFF16865A),
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    activeLabel.paint(canvas, const Offset(560, 238));
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _IsometricOfficePainter oldDelegate) =>
      humanCount != oldDelegate.humanCount ||
      agentCount != oldDelegate.agentCount ||
      activeAgentCount != oldDelegate.activeAgentCount ||
      runningAgentCount != oldDelegate.runningAgentCount ||
      primary != oldDelegate.primary ||
      secondary != oldDelegate.secondary ||
      outline != oldDelegate.outline;
}


class _AiOfficeTitle extends StatelessWidget {
  const _AiOfficeTitle();
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(16),
      gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF2563EB), Color(0xFF173B86), Color(0xFF1C2A3D]),
    ),
    child: Row(children: [
      Icon(Icons.view_in_ar_rounded, color: Colors.white, size: 25),
      SizedBox(width: 10),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('CODEX SPATIAL WORKSPACE', style: TextStyle(color: Color(0xFFDCE8FF), fontSize: 9, letterSpacing: 1.2, fontWeight: FontWeight.w900)),
        SizedBox(height: 3),
        Text(codexText(context, 'مكتب CODEX ثلاثي الأبعاد'), style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w900)),
      ])),
    ]),
  );
}
