import 'package:flutter/material.dart';
import '../../../core/localization/codex_localization.dart';
import '../../../core/widgets/codex_loading_skeleton.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import '../../attendance/presentation/attendance_cairo_business_date_provider.dart';

class EmployeeTargetsPage extends ConsumerStatefulWidget {
  const EmployeeTargetsPage({super.key});

  @override
  ConsumerState<EmployeeTargetsPage> createState() => _EmployeeTargetsPageState();
}

class _EmployeeTargetsPageState extends ConsumerState<EmployeeTargetsPage> {
  bool _loading = true;
  DateTime? _businessDate;
  String? _error;
  List<Map<String, dynamic>> _targets = [];
  List<Map<String, dynamic>> _updates = [];
  List<Map<String, dynamic>> _employees = [];

  static const _departments = <String, String>{
    'marketing': 'Marketing',
    'sales': 'Sales',
    'page_management': 'Page Manager',
    'management': 'Management',
    'general': 'عام',
  };

  static const _templates = <String, Map<String, dynamic>>{
    'marketing_leads_researched': {'department': 'marketing', 'label': 'Leads تم البحث عنها', 'target': 20},
    'marketing_qualified_leads': {'department': 'marketing', 'label': 'Leads مؤهلة', 'target': 10},
    'marketing_competitor_reviews': {'department': 'marketing', 'label': 'مراجعة منافسين', 'target': 3},
    'marketing_market_analyses': {'department': 'marketing', 'label': 'تحليل السوق', 'target': 2},
    'marketing_partnerships': {'department': 'marketing', 'label': 'فرص شراكة', 'target': 3},
    'marketing_ideas': {'department': 'marketing', 'label': 'أفكار تسويقية', 'target': 3},
    'sales_outreach': {'department': 'sales', 'label': 'رسائل تواصل أولية', 'target': 15},
    'sales_followups': {'department': 'sales', 'label': 'متابعات العملاء', 'target': 10},
    'sales_serious_conversations': {'department': 'sales', 'label': 'محادثات جادة', 'target': 5},
    'sales_meetings': {'department': 'sales', 'label': 'اجتماعات', 'target': 2},
    'sales_proposals': {'department': 'sales', 'label': 'عروض أسعار مرسلة', 'target': 2},
    'page_videos': {'department': 'page_management', 'label': 'فيديوهات منشورة', 'target': 5},
    'page_inbox_days': {'department': 'page_management', 'label': 'أيام متابعة الرسائل والتعليقات', 'target': 6},
    'page_competitor_reviews': {'department': 'page_management', 'label': 'صفحات منافسين تمت مراجعتها', 'target': 3},
    'page_content_ideas': {'department': 'page_management', 'label': 'أفكار محتوى', 'target': 5},
  };

  DateTime get _weekStart {
    // CODEX reporting periods follow the server's Africa/Cairo business date,
    // not the employee device timezone.
    final now = _businessDate;
    if (now == null) {
      throw StateError('Cairo business date must load before calculating target periods.');
    }
    final offset = (now.weekday + 1) % 7; // Saturday is the first workday.
    return DateTime(now.year, now.month, now.day).subtract(Duration(days: offset));
  }

  // Saturday through Friday is the full CODEX work week.
  DateTime get _weekEnd => _weekStart.add(const Duration(days: 6));

  String _dateKey(DateTime value) =>
      '${value.year}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

  String _dateLabel(DateTime value) =>
      '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final db = ref.read(supabaseClientProvider);
    if (db == null) {
      setState(() { _loading = false; _error = codexText(context, 'تعذر الاتصال بالخدمة.'); });
      return;
    }
    setState(() { _loading = true; _error = null; });
    try {
      _businessDate = await ref.read(attendanceCairoBusinessDateProvider.future);
      final policy = await ref.read(accessPolicyProvider.future);
      if (!policy.allows(CodexPermission.viewTargets)) {
        if (!mounted) return;
        setState(() {
          _targets = [];
          _updates = [];
          _employees = [];
          _loading = false;
          _error = codexText(context, 'ليس لديك صلاحية عرض الأهداف.');
        });
        return;
      }
      // PostgREST may cap responses at 1,000 rows. Page both target and
      // progress queries so managers never see a silently truncated team view.
      const targetPageSize = 500;
      final targetRows = <Map<String, dynamic>>[];
      var targetOffset = 0;
      while (true) {
        final page = await db.from('employee_targets')
            .select('id,employee_uid,metric_key,metric_label,department_key,period_type,period_start,period_end,target_value,actual_value,unit,notes,created_at')
            .eq('period_type', 'weekly')
            .eq('period_start', _dateKey(_weekStart))
            .order('created_at')
            .order('id')
            .range(targetOffset, targetOffset + targetPageSize - 1);
        targetRows.addAll(page.map((e) => Map<String, dynamic>.from(e)));
        if (page.length < targetPageSize) break;
        targetOffset += page.length;
      }

      final ids = targetRows.map((e) => e['id'] as String).toList();
      List<Map<String, dynamic>> updates = [];
      const targetIdBatchSize = 200;
      const updatePageSize = 500;
      for (var idOffset = 0; idOffset < ids.length; idOffset += targetIdBatchSize) {
        final batch = ids.skip(idOffset).take(targetIdBatchSize).toList();
        var updateOffset = 0;
        while (true) {
          final page = await db.from('employee_target_updates')
              .select('id,target_id,employee_uid,submitted_by_uid,progress_value,note,evidence_url,status,reviewed_by_uid,reviewed_at,review_note,created_at')
              .inFilter('target_id', batch)
              .order('created_at', ascending: false)
              .order('id', ascending: false)
              .range(updateOffset, updateOffset + updatePageSize - 1);
          updates.addAll(page.map((e) => Map<String, dynamic>.from(e)));
          if (page.length < updatePageSize) break;
          updateOffset += page.length;
        }
      }
      List<Map<String, dynamic>> employees = [];
      if (policy.allows(CodexPermission.manageTargets) &&
          policy.allows(CodexPermission.viewTeam)) {
        final directory = await db.rpc('get_codex_employee_directory');
        final rows = (directory as List)
            .where((row) => row['is_active'] == true && row['role'] == 'member')
            .toList();
        employees = rows.map((row) => {
          'firebase_uid': row['firebase_uid'],
          'full_name': row['full_name'],
          'job_title': row['job_title'],
          'department': row['department'],
        }).toList();
      }
      if (!mounted) return;
      setState(() {
        _targets = targetRows;
        _updates = updates;
        _employees = employees;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { _loading = false; _error = codexText(context, 'تعذر تحميل الأهداف. تحقق من الاتصال والصلاحيات ثم حاول مرة أخرى.'); });
    }
  }

  Future<void> _createTarget() async {
    final policy = await ref.read(accessPolicyProvider.future);
    if (!mounted) return;
    if (!policy.allows(CodexPermission.viewTargets) ||
        !policy.allows(CodexPermission.manageTargets) ||
        !policy.allows(CodexPermission.viewTeam)) {
      _message(codexText(context, 'إنشاء أهداف الفريق يتطلب صلاحية إدارة الأهداف وعرض الفريق.'));
      return;
    }
    final db = ref.read(supabaseClientProvider);
    final uid = db?.auth.currentUser?.id;
    if (db == null || uid == null) return;
    if (_employees.isEmpty) {
      _message(codexText(context, 'لا يوجد موظفون نشطون بدور Member لإسناد أهداف إليهم.'));
      return;
    }
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _CreateTargetDialog(employees: _employees, templates: _templates),
    );
    if (values == null || !mounted) return;
    try {
      final inserted = await db.from('employee_targets').insert({
        ...values,
        'period_type': 'weekly',
        'period_start': _dateKey(_weekStart),
        'period_end': _dateKey(_weekEnd),
        'created_by_uid': uid,
        'actual_value': 0,
        'unit': 'count',
      }).select('id').maybeSingle();
      if (inserted == null) {
        throw StateError('Employee target was not created.');
      }
      _message(codexText(context, 'تم إنشاء الهدف الأسبوعي.'));
      await _load();
    } catch (e) {
      _message(codexText(context, 'تعذر إنشاء الهدف. راجع البيانات والصلاحيات وحاول مرة أخرى.'));
    }
  }

  Future<void> _submitProgress(Map<String, dynamic> target) async {
    final policy = await ref.read(accessPolicyProvider.future);
    if (!mounted) return;
    final currentUid = ref.read(supabaseClientProvider)?.auth.currentUser?.id;
    if (!policy.allows(CodexPermission.viewTargets) ||
        target['employee_uid']?.toString() != currentUid) {
      _message(codexText(context, 'يمكنك إرسال إنجاز للأهداف المسندة إليك فقط.'));
      return;
    }
    final db = ref.read(supabaseClientProvider);
    final uid = db?.auth.currentUser?.id;
    if (db == null || uid == null) return;
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _ProgressDialog(metricLabel: target['metric_label'] as String? ?? codexText(context, 'الهدف')),
    );
    if (values == null || !mounted) return;
    try {
      final inserted = await db.from('employee_target_updates').insert({
        'target_id': target['id'],
        'employee_uid': uid,
        'submitted_by_uid': uid,
        'progress_value': values['progress_value'],
        'note': values['note'],
        'evidence_url': values['evidence_url'],
        'status': 'pending',
      }).select('id').maybeSingle();
      if (inserted == null) {
        throw StateError('Target progress update was not submitted.');
      }
      _message(codexText(context, 'تم إرسال الإنجاز للمراجعة.'));
      await _load();
    } catch (e) {
      _message(codexText(context, 'تعذر إرسال الإنجاز. تحقق من البيانات والصلاحيات وحاول مرة أخرى.'));
    }
  }

  Future<void> _review(Map<String, dynamic> update, bool approve) async {
    final currentUid = ref.read(supabaseClientProvider)?.auth.currentUser?.id;
    if (currentUid == null || update['submitted_by_uid']?.toString() == currentUid) {
      _message(codexText(context, 'لا يمكنك مراجعة إنجاز قمت بإرساله بنفسك.'));
      return;
    }
    final policy = await ref.read(accessPolicyProvider.future);
    if (!mounted) return;
    if (!policy.allows(CodexPermission.viewTargets) ||
        !policy.allows(CodexPermission.manageTargets)) {
      _message(codexText(context, 'لا تملك صلاحية مراجعة إنجازات الموظفين.'));
      return;
    }
    final db = ref.read(supabaseClientProvider);
    final uid = db?.auth.currentUser?.id;
    if (db == null || uid == null) return;
    try {
      final reviewed = await db.from('employee_target_updates').update({
        'status': approve ? 'approved' : 'rejected',
        'reviewed_by_uid': uid,
        'reviewed_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', update['id']).select('id').maybeSingle();
      if (reviewed == null) {
        throw StateError('Target progress review was not saved.');
      }
      _message(codexText(context, approve ? 'تم اعتماد الإنجاز وتحديث النسبة.' : 'تم رفض الإدخال.'));
      await _load();
    } catch (e) {
      _message(codexText(context, 'تعذرت مراجعة الإنجاز. تحقق من حالة الطلب والصلاحيات.'));
    }
  }

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  @override
  Widget build(BuildContext context) {
    final policy = ref.watch(accessPolicyProvider).valueOrNull;
    final canManage = (policy?.allows(CodexPermission.viewTargets) ?? false) &&
        (policy?.allows(CodexPermission.manageTargets) ?? false);
    final canCreateTarget = canManage &&
        (policy?.allows(CodexPermission.viewTeam) ?? false);
    final uid = ref.watch(supabaseClientProvider)?.auth.currentUser?.id;
    final pending = _updates.where((e) => e['status'] == 'pending').toList();
    final completed = _targets.where((e) => (e['actual_value'] as num? ?? 0) >= (e['target_value'] as num? ?? 1)).length;

    return Directionality(
      textDirection: Directionality.of(context),
      child: Scaffold(
        appBar: AppBar(
          title: Text(codexText(context, 'أهداف الموظفين والأداء')),
          actions: [IconButton(onPressed: _load, tooltip: codexText(context, 'تحديث'), icon: const Icon(Icons.refresh))],
        ),
        floatingActionButton: canCreateTarget
            ? FloatingActionButton.extended(
                onPressed: _createTarget,
                icon: const Icon(Icons.add_task),
                label: Text(codexText(context, 'إضافة هدف أسبوعي')),
              )
            : null,
        body: _loading
            ? const CodexLoadingSkeleton()
            : _error != null
                ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(_error!, textAlign: TextAlign.center),
                    TextButton(onPressed: _load, child: Text(codexText(context, 'إعادة المحاولة'))),
                  ])))
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
                      children: [
                        _TargetsHero(total: _targets.length, completed: completed, pending: canManage ? pending.length : null, period: Localizations.localeOf(context).languageCode == 'en' ? 'From ${_dateLabel(_weekStart)} to ${_dateLabel(_weekEnd)}' : 'من ${_dateLabel(_weekStart)} إلى ${_dateLabel(_weekEnd)}'),
                        const SizedBox(height: 12),
                        Row(children: [
                          Expanded(child: _Metric(value: '${_targets.length}', label: codexText(context, 'الأهداف'))),
                          const SizedBox(width: 8),
                          Expanded(child: _Metric(value: '$completed', label: codexText(context, 'أهداف محققة'))),
                          if (canManage) ...[
                            const SizedBox(width: 8),
                            Expanded(child: _Metric(value: '${pending.length}', label: codexText(context, 'بانتظار المراجعة'))),
                          ],
                        ]),
                        const SizedBox(height: 18),
                        if (canManage) ...[
                          Row(children: [
                            Expanded(child: Text(codexText(context, 'إنجازات تحتاج مراجعة'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900))),
                            Text('${pending.length}${codexText(context, ' طلب')}', style: Theme.of(context).textTheme.bodySmall),
                          ]),
                          const SizedBox(height: 8),
                          if (pending.isEmpty)
                            Card(child: Padding(padding: const EdgeInsets.all(16), child: Text(codexText(context, 'لا توجد إنجازات معلقة للمراجعة.'))))
                          else
                            ...pending.map((entry) => _ReviewCard(
                              entry: entry,
                              employeeName: _employeeName(entry['employee_uid'] as String?),
                              canReview: canManage && entry['submitted_by_uid']?.toString() != uid,
                              onApprove: () => _review(entry, true),
                              onReject: () => _review(entry, false),
                            )),
                          const SizedBox(height: 18),
                        ],
                        Text(codexText(context, canManage ? 'أهداف الفريق' : 'أهدافك لهذا الأسبوع'),
                            style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
                        const SizedBox(height: 8),
                        if (_targets.isEmpty)
                          Card(child: Padding(
                            padding: const EdgeInsets.all(22),
                            child: Text(
                              canManage
                                  ? codexText(context, 'لم يتم إنشاء أهداف لهذا الأسبوع بعد. أضف أهداف الموظفين من الزر بالأسفل.')
                                  : codexText(context, 'لم يتم إسناد أهداف لك لهذا الأسبوع بعد. راجع مديرك.'),
                              textAlign: TextAlign.center,
                            ),
                          ))
                        else
                          ..._targets.map((target) {
                            final targetUpdates = _updates.where((e) => e['target_id'] == target['id']).toList();
                            final myPending = targetUpdates.any((e) => e['status'] == 'pending' && e['employee_uid'] == uid);
                            return _TargetCard(
                              target: target,
                              employeeName: _employeeName(target['employee_uid'] as String?),
                              departmentName: codexText(context, _departments[target['department_key']] ?? 'عام'),
                              updates: targetUpdates,
                              canManage: canManage,
                              canSubmit: target['employee_uid'] == uid && !myPending,
                              onSubmit: () => _submitProgress(target),
                            );
                          }),
                        const SizedBox(height: 12),
                        Text(codexText(context, 'طريقة الحساب: لا تُضاف الإنجازات إلى النسبة إلا بعد اعتماد المدير لها.'),
                            style: TextStyle(fontSize: 12, color: Colors.grey)),
                      ],
                    ),
                  ),
      ),
    );
  }

  String _employeeName(String? uid) {
    if (uid == null) return codexText(context, 'موظف');
    for (final employee in _employees) {
      if (employee['firebase_uid'] == uid) return employee['full_name'] as String? ?? codexText(context, 'موظف');
    }
    return codexText(context, 'أنت / موظف');
  }
}

class _CreateTargetDialog extends StatefulWidget {
  const _CreateTargetDialog({required this.employees, required this.templates});
  final List<Map<String, dynamic>> employees;
  final Map<String, Map<String, dynamic>> templates;

  @override
  State<_CreateTargetDialog> createState() => _CreateTargetDialogState();
}

class _CreateTargetDialogState extends State<_CreateTargetDialog> {
  String? _employeeUid;
  String _metricKey = 'marketing_leads_researched';
  final _value = TextEditingController(text: '20');
  final _notes = TextEditingController();

  @override
  void dispose() { _value.dispose(); _notes.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final selected = widget.templates[_metricKey]!;
    return Directionality(
      textDirection: Directionality.of(context),
      child: AlertDialog(
        title: Text(codexText(context, 'إنشاء هدف أسبوعي')),
        content: SizedBox(width: MediaQuery.sizeOf(context).width < 540 ? MediaQuery.sizeOf(context).width * .88 : 460, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          DropdownButtonFormField<String>(
            value: _employeeUid,
            isExpanded: true,
            decoration: InputDecoration(labelText: codexText(context, 'الموظف')),
            items: widget.employees.map((e) => DropdownMenuItem(
              value: e['firebase_uid'] as String,
              child: Text(e['full_name'] as String? ?? codexText(context, 'موظف')),
            )).toList(),
            onChanged: (v) => setState(() => _employeeUid = v),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: _metricKey,
            isExpanded: true,
            decoration: InputDecoration(labelText: codexText(context, 'المؤشر')),
            items: widget.templates.entries.map((e) => DropdownMenuItem(
              value: e.key,
              child: Text(codexText(context, e.value['label'] as String)),
            )).toList(),
            onChanged: (v) {
              if (v == null) return;
              setState(() {
                _metricKey = v;
                _value.text = widget.templates[v]!['target'].toString();
              });
            },
          ),
          const SizedBox(height: 12),
          TextField(controller: _value, keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: codexText(context, 'المطلوب أسبوعيًا'), helperText: codexText(context, 'القسم: ${_EmployeeTargetsPageState._departments[selected['department']]}'))),
          const SizedBox(height: 12),
          TextField(controller: _notes, maxLines: 2, decoration: InputDecoration(labelText: codexText(context, 'ملاحظات (اختياري)'))),
        ]))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(codexText(context, 'إلغاء'))),
          FilledButton(onPressed: () {
            final number = double.tryParse(_value.text.trim());
            if (_employeeUid == null || number == null || number <= 0) return;
            Navigator.pop(context, {
              'employee_uid': _employeeUid,
              'metric_key': _metricKey,
              'metric_label': selected['label'],
              'department_key': selected['department'],
              'target_value': number,
              'notes': _notes.text.trim().isEmpty ? null : _notes.text.trim(),
            });
          }, child: Text(codexText(context, 'حفظ الهدف'))),
        ],
      ),
    );
  }
}

class _ProgressDialog extends StatefulWidget {
  const _ProgressDialog({required this.metricLabel});
  final String metricLabel;
  @override
  State<_ProgressDialog> createState() => _ProgressDialogState();
}

class _ProgressDialogState extends State<_ProgressDialog> {
  final _value = TextEditingController(text: '1');
  final _note = TextEditingController();
  final _evidenceUrl = TextEditingController();
  @override
  void dispose() {
    _value.dispose();
    _note.dispose();
    _evidenceUrl.dispose();
    super.dispose();
  }
  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: Directionality.of(context),
    child: AlertDialog(
      title: Text(codexText(context, 'تسجيل إنجاز: ${widget.metricLabel}')),
      content: SizedBox(width: MediaQuery.sizeOf(context).width < 500 ? MediaQuery.sizeOf(context).width * .88 : 420, child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: _value, keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: codexText(context, 'الكمية المنجزة'))),
        const SizedBox(height: 10),
        TextField(controller: _note, maxLines: 3, decoration: InputDecoration(labelText: codexText(context, 'تفاصيل الإنجاز (اختياري)'))),
        const SizedBox(height: 10),
        TextField(
          controller: _evidenceUrl,
          keyboardType: TextInputType.url,
          decoration: InputDecoration(
            labelText: codexText(context, 'رابط إثبات الإنجاز (اختياري)'),
            hintText: 'https://...',
          ),
        ),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(codexText(context, 'إلغاء'))),
        FilledButton(onPressed: () {
          final value = double.tryParse(_value.text.trim());
          if (value == null || value <= 0) return;
          final evidence = _evidenceUrl.text.trim();
          if (evidence.isNotEmpty) {
            final uri = Uri.tryParse(evidence);
            if (uri == null || !uri.hasAuthority ||
                (uri.scheme != 'https' && uri.scheme != 'http')) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(codexText(context, 'اكتب رابط إثبات صحيحًا يبدأ بـ http أو https.'))),
              );
              return;
            }
          }
          Navigator.pop(context, {
            'progress_value': value,
            'note': _note.text.trim().isEmpty ? null : _note.text.trim(),
            'evidence_url': evidence.isEmpty ? null : evidence,
          });
        }, child: Text(codexText(context, 'إرسال للمراجعة'))),
      ],
    ),
  );
}

class _TargetCard extends StatelessWidget {
  const _TargetCard({required this.target, required this.employeeName, required this.departmentName,
    required this.updates, required this.canManage, required this.canSubmit, required this.onSubmit});
  final Map<String, dynamic> target;
  final String employeeName;
  final String departmentName;
  final List<Map<String, dynamic>> updates;
  final bool canManage;
  final bool canSubmit;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final actual = (target['actual_value'] as num? ?? 0).toDouble();
    final goal = (target['target_value'] as num? ?? 1).toDouble();
    final ratio = goal <= 0 ? 0.0 : (actual / goal).clamp(0.0, 1.0);
    final pending = updates.where((e) => e['status'] == 'pending').length;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(codexText(context, target['metric_label'] as String? ?? 'هدف أسبوعي'),
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15))),
            if (actual >= goal) const Icon(Icons.verified_rounded, color: Colors.green),
          ]),
          const SizedBox(height: 4),
          Text(canManage ? '$employeeName · $departmentName' : departmentName,
              style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 12),
          Row(children: [
            Text(actual.toStringAsFixed(actual % 1 == 0 ? 0 : 1), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
            Text(' / ${goal.toStringAsFixed(goal % 1 == 0 ? 0 : 1)}'),
            const Spacer(),
            Text('${(ratio * 100).round()}%', style: const TextStyle(fontWeight: FontWeight.w800)),
          ]),
          const SizedBox(height: 7),
          ClipRRect(borderRadius: BorderRadius.circular(10),
            child: LinearProgressIndicator(value: ratio, minHeight: 9)),
          const SizedBox(height: 8),
          Row(children: [
            Text(codexText(context, 'إنجازات معلقة: $pending'), style: Theme.of(context).textTheme.bodySmall),
            const Spacer(),
            if (canSubmit)
              TextButton.icon(onPressed: onSubmit, icon: const Icon(Icons.add_circle_outline), label: Text(codexText(context, 'إرسال إنجاز'))),
          ]),
          if ((target['notes'] as String? ?? '').isNotEmpty)
            Text(target['notes'] as String, style: Theme.of(context).textTheme.bodySmall),
        ]),
      ),
    );
  }
}

class _ReviewCard extends StatelessWidget {
  const _ReviewCard({required this.entry, required this.employeeName, required this.canReview, required this.onApprove, required this.onReject});
  final Map<String, dynamic> entry;
  final String employeeName;
  final bool canReview;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 8),
    child: Padding(
      padding: const EdgeInsets.all(13),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(employeeName, style: const TextStyle(fontWeight: FontWeight.w900)),
        const SizedBox(height: 4),
        Text(codexText(context, 'كمية الإنجاز: ${entry['progress_value']}')),
        if ((entry['note'] as String? ?? '').isNotEmpty)
          Padding(padding: const EdgeInsets.only(top: 4), child: Text(entry['note'] as String)),
        if ((entry['evidence_url'] as String? ?? '').isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: SelectableText(
              codexText(context, 'رابط الإثبات: ${entry['evidence_url']}'),
              textDirection: TextDirection.ltr,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        const SizedBox(height: 8),
        if (canReview)
          Row(children: [
            Expanded(child: OutlinedButton.icon(onPressed: onReject, icon: const Icon(Icons.close), label: Text(codexText(context, 'رفض')))),
            const SizedBox(width: 8),
            Expanded(child: FilledButton.icon(onPressed: onApprove, icon: const Icon(Icons.check), label: Text(codexText(context, 'اعتماد')))),
          ])
        else
          Text(codexText(context, 'لا يمكنك مراجعة إنجاز قمت بإرساله بنفسك.'), style: const TextStyle(color: Colors.orange)),
      ]),
    ),
  );
}

class _Metric extends StatelessWidget {
  const _Metric({required this.value, required this.label});
  final String value;
  final String label;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 8),
      child: Column(children: [
        Text(value, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
        const SizedBox(height: 3),
        Text(label, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
      ]),
    ),
  );
}


class _TargetsHero extends StatelessWidget {
  const _TargetsHero({required this.total, required this.completed, required this.pending, required this.period});
  final int total;
  final int completed;
  final int? pending;
  final String period;
  @override
  Widget build(BuildContext context) {
    final progress = total == 0 ? 0.0 : (completed / total).clamp(0.0, 1.0).toDouble();
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: theme.colorScheme.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: theme.dividerColor.withOpacity(.8))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.track_changes_rounded, color: theme.colorScheme.primary, size: 23),
          const SizedBox(width: 9),
          Expanded(child: Text(codexText(context, 'متابعة الأداء الأسبوعي'), style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900))),
          Text('$completed / $total', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w900, color: theme.colorScheme.primary)),
        ]),
        const SizedBox(height: 9),
        Text(period, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        const SizedBox(height: 14),
        ClipRRect(borderRadius: BorderRadius.circular(20), child: LinearProgressIndicator(value: progress, minHeight: 7, backgroundColor: theme.colorScheme.surfaceContainerHighest)),
        const SizedBox(height: 9),
        Row(children: [
          Expanded(child: Text('${(progress * 100).round()}%${codexText(context, ' من الأهداف محقق')}', style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w800))),
          if (pending != null) Text('${pending!}${codexText(context, ' إنجاز للمراجعة')}', style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        ]),
      ]),
    );
  }
}
