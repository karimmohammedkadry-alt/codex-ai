import '../../../core/localization/codex_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import '../../../core/widgets/codex_loading_skeleton.dart';
import 'attendance_cairo_business_date_provider.dart';

final attendanceShiftDataProvider = FutureProvider.autoDispose<_ShiftData>((ref) async {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) throw StateError('تعذر الاتصال بالخدمة.');
  Future<List<dynamic>> loadPagedRows(
    Future<List<dynamic>> Function(int from, int to) fetch,
  ) async {
    const pageSize = 500;
    final output = <dynamic>[];
    var offset = 0;
    while (true) {
      final page = await fetch(offset, offset + pageSize - 1);
      output.addAll(page);
      if (page.length < pageSize) break;
      offset += page.length;
    }
    return output;
  }

  final employeeQuery = client.rpc('get_codex_employee_directory');
  final results = await Future.wait<dynamic>(<Future<dynamic>>[
    loadPagedRows((from, to) async => await client.from('attendance_shifts')
        .select('id,name,description,start_time,end_time,working_days,grace_minutes,is_active')
        .order('name').order('id').range(from, to)),
    loadPagedRows((from, to) async => await client.from('attendance_shift_assignments')
        .select('id,employee_uid,shift_id,effective_from,effective_to')
        .order('effective_from', ascending: false).order('id').range(from, to)),
    employeeQuery,
  ]);
  return _ShiftData(
    (results[0] as List).map((row) => Map<String, dynamic>.from(row)).toList(),
    (results[1] as List).map((row) => Map<String, dynamic>.from(row)).toList(),
    (results[2] as List)
        .where((row) => row['is_active'] == true)
        .map((row) => Map<String, dynamic>.from(row))
        .toList(),
  );
});

final attendanceScheduleDaysProvider = FutureProvider.autoDispose<_ScheduleData>((ref) async {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) throw StateError('تعذر الاتصال بالخدمة.');
  final today = await ref.watch(attendanceCairoBusinessDateProvider.future);
  final from = DateTime(today.year, today.month, today.day).subtract(const Duration(days: 7));
  final to = from.add(const Duration(days: 67));
  String key(DateTime value) =>
      '${value.year}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
  Future<List<dynamic>> loadPagedRows(
    Future<List<dynamic>> Function(int from, int to) fetch,
  ) async {
    const pageSize = 500;
    final output = <dynamic>[];
    var offset = 0;
    while (true) {
      final page = await fetch(offset, offset + pageSize - 1);
      output.addAll(page);
      if (page.length < pageSize) break;
      offset += page.length;
    }
    return output;
  }

  final results = await Future.wait<List<dynamic>>([
    loadPagedRows((fromIndex, toIndex) async => await client.from('attendance_schedule_days')
        .select('id,employee_uid,assignment_id,shift_id,work_date,scheduled_start_at,scheduled_end_at,grace_minutes,status,notes,late_minutes,worked_minutes')
        .gte('work_date', key(from))
        .lte('work_date', key(to))
        .order('work_date').order('id')
        .range(fromIndex, toIndex)),
    loadPagedRows((fromIndex, toIndex) async => await client.from('employee_attendance')
        .select('id,employee_uid,work_date')
        .gte('work_date', key(from))
        .lte('work_date', key(to))
        .order('work_date').order('employee_uid').order('id')
        .range(fromIndex, toIndex)),
  ]);
  final rows = results[0];
  final attendanceRows = results[1];
  final attendanceKeys = attendanceRows
      .map((row) => '${row['employee_uid']}|${row['work_date']}')
      .toSet();
  return _ScheduleData(
    rows.map((row) => Map<String, dynamic>.from(row)).toList(),
    attendanceKeys,
  );
});

class AttendanceShiftsPage extends ConsumerWidget {
  const AttendanceShiftsPage({super.key});

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(attendanceCairoBusinessDateProvider);
    ref.invalidate(attendanceShiftDataProvider);
    ref.invalidate(attendanceScheduleDaysProvider);
    await Future.wait<dynamic>(<Future<dynamic>>[
      ref.read(attendanceShiftDataProvider.future),
      ref.read(attendanceScheduleDaysProvider.future),
    ]);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final policy = ref.watch(accessPolicyProvider).valueOrNull;
    final canManage = policy?.allows(CodexPermission.manageAttendance) ?? false;
    final canSeeAll = policy?.allows(CodexPermission.viewAllAttendance) ?? false;
    final data = ref.watch(attendanceShiftDataProvider);
    final schedule = ref.watch(attendanceScheduleDaysProvider);
    final uid = ref.watch(supabaseClientProvider)?.auth.currentUser?.id;
    final businessDate = ref.watch(attendanceCairoBusinessDateProvider).valueOrNull ?? DateTime.now();

    return DefaultTabController(
      length: 3,
      child: Directionality(
      textDirection: Directionality.of(context),
      child: Scaffold(
        appBar: AppBar(
          title: Text(codexText(context, 'الشيفتات وجداول الدوام'), style: TextStyle(fontWeight: FontWeight.w900)),
          actions: [
            if (canManage)
              IconButton(
                tooltip: codexText(context, 'إنشاء شيفت'),
                onPressed: () => _editShift(context, ref),
                icon: const Icon(Icons.add_alarm_rounded),
              ),
            IconButton(
              tooltip: codexText(context, 'تحديث'),
              onPressed: () => _refresh(ref),
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
          bottom: TabBar(
            isScrollable: true,
            tabs: [
              Tab(text: codexText(context, 'جدول الدوام'), icon: const Icon(Icons.calendar_month_outlined)),
              Tab(text: codexText(context, 'الشيفتات'), icon: const Icon(Icons.schedule_rounded)),
              Tab(text: codexText(context, 'التعيينات'), icon: const Icon(Icons.assignment_ind_outlined)),
            ],
          ),
        ),
        body: data.when(
          loading: () => const CodexLoadingSkeleton(),
          error: (error, _) => _LoadError(message: 'تعذر تحميل إعدادات الشيفتات. تحقق من اتصالك وصلاحياتك ثم حاول مرة أخرى.', onRetry: () => ref.invalidate(attendanceShiftDataProvider)),
          data: (loaded) => schedule.when(
            loading: () => const CodexLoadingSkeleton(),
            error: (error, _) => _LoadError(message: 'تعذر تحميل جدول الدوام. حاول تحديث الصفحة.', onRetry: () => ref.invalidate(attendanceScheduleDaysProvider)),
            data: (scheduleData) => TabBarView(
              children: [
                _ScheduleTab(
                  days: scheduleData.days,
                  attendanceKeys: scheduleData.attendanceKeys,
                  employees: loaded.employees,
                  shifts: loaded.shifts,
                  uid: uid,
                  canManage: canManage,
                  canSeeAll: canSeeAll,
                  businessDate: businessDate,
                  onRefresh: () => _refresh(ref),
                  onAbsenceAction: (day, status) => _changeAbsenceStatus(context, ref, day, status),
                ),
                _ShiftsTab(
                  shifts: loaded.shifts,
                  canManage: canManage,
                  onEdit: (shift) => _editShift(context, ref, shift: shift),
                  onToggle: (shift, active) => _toggleShift(context, ref, shift, active),
                ),
                _AssignmentsTab(
                  assignments: loaded.assignments,
                  employees: loaded.employees,
                  shifts: loaded.shifts,
                  canManage: canManage,
                  onCreate: () => _createAssignment(context, ref, loaded),
                  onGenerate: (assignment) => _generateDays(context, ref, assignment),
                  onEnd: (assignment) => _endAssignment(context, ref, assignment),
                ),
              ],
            ),
          ),
        ),
        floatingActionButton: canManage
            ? FloatingActionButton.extended(
                onPressed: () => _createAssignment(context, ref, loadedOrNull(data)),
                icon: const Icon(Icons.person_add_alt_1_rounded),
                label: Text(codexText(context, 'تعيين شيفت')),
              )
            : null,
      ),
      ),
    );
  }

  _ShiftData? loadedOrNull(AsyncValue<_ShiftData> data) => data.valueOrNull;

  Future<void> _changeAbsenceStatus(BuildContext context, WidgetRef ref, Map<String, dynamic> day, String nextStatus) async {
    final notes = TextEditingController(text: day['notes']?.toString() ?? '');
    final isPending = nextStatus == 'absence_pending';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(isPending ? codexText(context, 'تسجيل غياب معلّق') : codexText(context, 'اعتماد الغياب نهائيًا')),
        content: isPending
            ? SizedBox(width: MediaQuery.sizeOf(context).width < 500 ? MediaQuery.sizeOf(context).width * .78 : 420, child: TextField(controller: notes, minLines: 2, maxLines: 4, decoration: InputDecoration(labelText: codexText(context, 'سبب أو ملاحظة (مطلوب)'), border: OutlineInputBorder())))
            : Text('${codexText(context, 'سيتم اعتماد غياب الموظف بتاريخ')} ${day['work_date']}. ${codexText(context, 'لا يمكن اعتباره حضورًا تلقائيًا بعد الاعتماد؛ أي تصحيح يحتاج إجراءً إداريًا موثقًا.')}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(codexText(context, 'إلغاء'))),
          FilledButton(onPressed: () {
            if (isPending && notes.text.trim().isEmpty) {
              ScaffoldMessenger.of(dialogContext).showSnackBar(SnackBar(content: Text(codexText(context, 'اكتب سبب الغياب أولًا.'))));
              return;
            }
            Navigator.pop(dialogContext, true);
          }, child: Text(isPending ? codexText(context, 'حفظ كغياب معلّق') : codexText(context, 'اعتماد الغياب'))),
        ],
      ),
    );
    if (confirmed == true) {
      try {
        final client = ref.read(supabaseClientProvider)!;
        final updated = await client.from('attendance_schedule_days').update({
          'status': nextStatus,
          'notes': notes.text.trim().isEmpty ? null : notes.text.trim(),
          'updated_by_uid': client.auth.currentUser!.id,
        }).eq('id', day['id']).select('id').maybeSingle();
        if (updated == null) {
          throw StateError('Attendance schedule status was not updated.');
        }
        ref.invalidate(attendanceScheduleDaysProvider);
        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تم تحديث حالة الغياب وتسجيل الإجراء.'))));
      } catch (error) {
        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر تحديث حالة الغياب. تحقق من البيانات والصلاحيات وحاول مرة أخرى.'))));
      }
    }
    notes.dispose();
  }

  Future<void> _editShift(BuildContext context, WidgetRef ref, {Map<String, dynamic>? shift}) async {
    final name = TextEditingController(text: shift?['name']?.toString() ?? '');
    final description = TextEditingController(text: shift?['description']?.toString() ?? '');
    final grace = TextEditingController(text: (shift?['grace_minutes'] ?? 15).toString());
    TimeOfDay start = _parseTime(shift?['start_time']?.toString()) ?? const TimeOfDay(hour: 9, minute: 0);
    TimeOfDay end = _parseTime(shift?['end_time']?.toString()) ?? const TimeOfDay(hour: 17, minute: 0);
    final rawDays = shift?['working_days'];
    final days = <int>{if (rawDays is List) ...rawDays.map((v) => int.tryParse(v.toString()) ?? 0).where((v) => v >= 1 && v <= 7) else ...[1,2,3,4,5]};
    final formKey = GlobalKey<FormState>();
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(shift == null ? codexText(context, 'إنشاء شيفت جديد') : codexText(context, 'تعديل الشيفت')),
          content: SizedBox(
            width: MediaQuery.sizeOf(context).width < 560 ? MediaQuery.sizeOf(context).width * .78 : 480,
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(controller: name, decoration: InputDecoration(labelText: codexText(context, 'اسم الشيفت')), validator: (v) => v == null || v.trim().length < 2 ? 'اكتب اسمًا من حرفين على الأقل' : null),
                    TextFormField(controller: description, decoration: InputDecoration(labelText: codexText(context, 'الوصف (اختياري)'))),
                    const SizedBox(height: 12),
                    Row(children: [
                      Expanded(child: OutlinedButton.icon(
                        onPressed: () async { final v = await showTimePicker(context: context, initialTime: start); if (v != null) setDialogState(() => start = v); },
                        icon: const Icon(Icons.login_rounded), label: Text('${codexText(context, 'بداية')}: ${start.format(context)}'),
                      )),
                      const SizedBox(width: 8),
                      Expanded(child: OutlinedButton.icon(
                        onPressed: () async { final v = await showTimePicker(context: context, initialTime: end); if (v != null) setDialogState(() => end = v); },
                        icon: const Icon(Icons.logout_rounded), label: Text('${codexText(context, 'نهاية')}: ${end.format(context)}'),
                      )),
                    ]),
                    TextFormField(
                      controller: grace,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(labelText: codexText(context, 'فترة السماح بالدقائق (0–240)')),
                      validator: (v) { final n = int.tryParse(v ?? ''); return n == null || n < 0 || n > 240 ? codexText(context, 'أدخل رقمًا من 0 إلى 240') : null; },
                    ),
                    const SizedBox(height: 12),
                    Align(alignment: Alignment.centerRight, child: Text(codexText(context, 'أيام العمل'))),
                    Wrap(
                      spacing: 6,
                      children: const [
                        (1, 'الاثنين'), (2, 'الثلاثاء'), (3, 'الأربعاء'), (4, 'الخميس'),
                        (5, 'الجمعة'), (6, 'السبت'), (7, 'الأحد'),
                      ].map((entry) => FilterChip(
                        label: Text(codexText(context, entry.$2)),
                        selected: days.contains(entry.$1),
                        onSelected: (selected) => setDialogState(() {
                          if (selected) { days.add(entry.$1); } else { days.remove(entry.$1); }
                        }),
                      )).toList(),
                    ),
                    const SizedBox(height: 8),
                    Text(codexText(context, 'المنطقة الزمنية ثابتة على Africa/Cairo. الشيفتات التي تعبر منتصف الليل غير مدعومة.'), style: TextStyle(fontSize: 12)),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(codexText(context, 'إلغاء'))),
            FilledButton(onPressed: () {
              if (formKey.currentState?.validate() != true) return;
              if (days.isEmpty || _minutes(end) <= _minutes(start)) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'اختَر يوم عمل واحدًا على الأقل واجعل النهاية بعد البداية.'))));
                return;
              }
              Navigator.pop(dialogContext, true);
            }, child: Text(codexText(context, 'حفظ'))),
          ],
        ),
      ),
    );
    if (saved == true) {
      try {
        final client = ref.read(supabaseClientProvider)!;
        final Map<String, dynamic> payload = {
          'name': name.text.trim(),
          'description': description.text.trim().isEmpty ? null : description.text.trim(),
          'start_time': _timeValue(start),
          'end_time': _timeValue(end),
          'working_days': days.toList()..sort(),
          'grace_minutes': int.parse(grace.text),
          'timezone': 'Africa/Cairo',
          'updated_by_uid': client.auth.currentUser!.id,
        };
        if (shift == null) {
          payload.remove('updated_by_uid');
          payload['created_by_uid'] = client.auth.currentUser!.id;
          final inserted = await client.from('attendance_shifts').insert(payload).select('id').maybeSingle();
          if (inserted == null) {
            throw StateError('Attendance shift was not created.');
          }
        } else {
          final updated = await client.from('attendance_shifts')
              .update(payload)
              .eq('id', shift['id'])
              .select('id')
              .maybeSingle();
          if (updated == null) {
            throw StateError('Attendance shift was not updated.');
          }
        }
        ref.invalidate(attendanceShiftDataProvider);
        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تم حفظ الشيفت.'))));
      } catch (error) {
        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر حفظ الشيفت. راجع البيانات والصلاحيات وحاول مرة أخرى.'))));
      }
    }
    name.dispose(); description.dispose(); grace.dispose();
  }

  Future<void> _toggleShift(BuildContext context, WidgetRef ref, Map<String, dynamic> shift, bool active) async {
    try {
      final updated = await ref.read(supabaseClientProvider)!.from('attendance_shifts')
          .update({'is_active': active, 'updated_by_uid': ref.read(supabaseClientProvider)!.auth.currentUser!.id})
          .eq('id', shift['id'])
          .select('id')
          .maybeSingle();
      if (updated == null) {
        throw StateError('Attendance shift state was not updated.');
      }
      ref.invalidate(attendanceShiftDataProvider);
    } catch (error) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر تحديث حالة الشيفت. تحقق من الحالة الحالية والصلاحيات.'))));
    }
  }

  Future<void> _createAssignment(BuildContext context, WidgetRef ref, _ShiftData? data) async {
    if (data == null) return;
    final activeShifts = data.shifts.where((s) => s['is_active'] == true).toList();
    if (activeShifts.isEmpty || data.employees.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'أضف شيفتًا نشطًا وتأكد من وجود موظفين نشطين أولًا.'))));
      return;
    }
    String employeeUid = data.employees.first['firebase_uid'].toString();
    String shiftId = activeShifts.first['id'].toString();
    DateTime from = await ref.read(attendanceCairoBusinessDateProvider.future);
    DateTime until = from.add(const Duration(days: 30));
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(codexText(context, 'تعيين شيفت لموظف')),
          content: SizedBox(
            width: MediaQuery.sizeOf(context).width < 540 ? MediaQuery.sizeOf(context).width * .78 : 460,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: employeeUid,
                  decoration: InputDecoration(labelText: codexText(context, 'الموظف')),
                  items: data.employees.map((e) => DropdownMenuItem(value: e['firebase_uid'].toString(), child: Text(e['full_name']?.toString() ?? codexText(context, 'موظف')))).toList(),
                  onChanged: (v) => setDialogState(() => employeeUid = v ?? employeeUid),
                ),
                DropdownButtonFormField<String>(
                  value: shiftId,
                  decoration: InputDecoration(labelText: codexText(context, 'الشيفت')),
                  items: activeShifts.map((s) => DropdownMenuItem(value: s['id'].toString(), child: Text(s['name'].toString()))).toList(),
                  onChanged: (v) => setDialogState(() => shiftId = v ?? shiftId),
                ),
                const SizedBox(height: 10),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(codexText(context, 'بداية التعيين')),
                  subtitle: Text(_dateLabel(from)),
                  trailing: const Icon(Icons.calendar_today_outlined),
                  onTap: () async { final v = await showDatePicker(context: context, initialDate: from, firstDate: DateTime(2020), lastDate: DateTime(2100)); if (v != null) setDialogState(() { from = v; if (until.isBefore(from) || until.difference(from).inDays > 90) until = from.add(const Duration(days: 30)); }); },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(codexText(context, 'توليد الجدول حتى')),
                  subtitle: Text(_dateLabel(until)),
                  trailing: const Icon(Icons.calendar_month_outlined),
                  onTap: () async { final v = await showDatePicker(context: context, initialDate: until, firstDate: from, lastDate: from.add(const Duration(days: 90))); if (v != null) setDialogState(() => until = v); },
                ),
                Text(codexText(context, 'سيتم حفظ التعيين وإنشاء لقطات يومية للأيام المحددة فقط. يمكن توليد فترة أخرى لاحقًا.'), style: TextStyle(fontSize: 12)),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(codexText(context, 'إلغاء'))),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(codexText(context, 'تعيين وتوليد الجدول'))),
          ],
        ),
      ),
    );
    if (confirmed != true) return;
    try {
      final client = ref.read(supabaseClientProvider)!;
      await client.rpc('create_attendance_shift_assignment', params: {
        'p_employee_uid': employeeUid,
        'p_shift_id': shiftId,
        'p_effective_from': _dateKey(from),
        'p_schedule_to': _dateKey(until),
      });
      ref.invalidate(attendanceShiftDataProvider);
      ref.invalidate(attendanceScheduleDaysProvider);
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تم تعيين الشيفت وتوليد جدول الدوام للفترة المحددة.'))));
    } catch (error) {
      ref.invalidate(attendanceShiftDataProvider);
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر إكمال التعيين أو توليد الجدول. راجع التعيينات قبل إعادة المحاولة.'))));
    }
  }

  Future<void> _endAssignment(BuildContext context, WidgetRef ref, Map<String, dynamic> assignment) async {
    final effectiveFrom = DateTime.tryParse(assignment['effective_from'].toString()) ?? DateTime.now();
    final today = await ref.read(attendanceCairoBusinessDateProvider.future);
    final initial = today.isBefore(effectiveFrom) ? effectiveFrom : today;
    final endDate = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: effectiveFrom,
      lastDate: DateTime(2100),
      helpText: codexText(context, 'آخر يوم عمل على هذا الشيفت'),
    );
    if (endDate == null) return;
    try {
      final removed = await ref.read(supabaseClientProvider)!.rpc(
        'close_attendance_shift_assignment',
        params: {'p_assignment_id': assignment['id'], 'p_effective_to': _dateKey(endDate)},
      );
      ref.invalidate(attendanceShiftDataProvider);
      ref.invalidate(attendanceScheduleDaysProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('${codexText(context, 'تم إنهاء التعيين. تمت إزالة')} ${removed ?? 0} ${codexText(context, 'أيام مستقبلية غير معتمدة من الجدول.')}'),
        ));
      }
    } catch (error) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر إنهاء التعيين. تحقق من وجود جدول مرتبط والصلاحيات.'))));
    }
  }

  Future<void> _generateDays(BuildContext context, WidgetRef ref, Map<String, dynamic> assignment) async {
    final businessDate = await ref.read(attendanceCairoBusinessDateProvider.future);
    final fromDefault = DateTime.tryParse(assignment['effective_from'].toString()) ?? businessDate;
    final from = fromDefault.isAfter(businessDate) ? fromDefault : businessDate;
    final effectiveTo = DateTime.tryParse(assignment['effective_to']?.toString() ?? '');
    final horizon = from.add(const Duration(days: 90));
    final to = effectiveTo != null && effectiveTo.isBefore(horizon) ? effectiveTo : from.add(const Duration(days: 30));
    if (to.isBefore(from)) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'انتهت فترة التعيين؛ لا توجد أيام مستقبلية لتوليدها.'))));
      return;
    }
    try {
      await ref.read(supabaseClientProvider)!.rpc('generate_attendance_schedule_days', params: {
        'p_assignment_id': assignment['id'],
        'p_from': _dateKey(from),
        'p_to': _dateKey(to),
      });
      ref.invalidate(attendanceScheduleDaysProvider);
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تم تحديث لقطات جدول الدوام.'))));
    } catch (error) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر توليد الجدول. تحقق من بيانات التعيين والصلاحيات.'))));
    }
  }
}

class _ScheduleTab extends StatelessWidget {
  const _ScheduleTab({required this.days, required this.attendanceKeys, required this.employees, required this.shifts, required this.uid, required this.canManage, required this.canSeeAll, required this.businessDate, required this.onRefresh, required this.onAbsenceAction});
  final List<Map<String, dynamic>> days;
  final Set<String> attendanceKeys;
  final List<Map<String, dynamic>> employees;
  final List<Map<String, dynamic>> shifts;
  final String? uid;
  final bool canManage;
  final bool canSeeAll;
  final DateTime businessDate;
  final Future<void> Function() onRefresh;
  final void Function(Map<String, dynamic>, String) onAbsenceAction;

  @override
  Widget build(BuildContext context) {
    final employeeNames = {for (final e in employees) e['firebase_uid'].toString(): e['full_name']?.toString() ?? 'موظف'};
    final shiftNames = {for (final s in shifts) s['id'].toString(): s['name']?.toString() ?? 'شيفت'};
    final visible = (canManage || canSeeAll) ? days : days.where((d) => d['employee_uid'] == uid).toList();
    if (visible.isEmpty) return const _Empty(message: 'لا توجد أيام دوام مجدولة في الفترة الحالية.');
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _ShiftSectionHero(icon: Icons.calendar_month_rounded, eyebrow: 'ATTENDANCE SCHEDULE', title: codexText(context, 'جدول الدوام اليومي'), subtitle: codexText(context, 'لقطات الدوام المحفوظة حسب توقيت القاهرة.')),
          const SizedBox(height: 12),
          for (final day in visible)
            Card(
              child: ListTile(
                leading: const Icon(Icons.event_available_outlined),
                title: Text('${employeeNames[day['employee_uid']] ?? codexText(context, 'موظف')} · ${shiftNames[day['shift_id']] ?? codexText(context, 'شيفت')}'),
                subtitle: Text('${day['work_date']}  •  ${_clock(day['scheduled_start_at'])}–${_clock(day['scheduled_end_at'])}  •  ${codexText(context, 'سماح')} ${day['grace_minutes']}m  •  ${codexText(context, 'تأخير')} ${day['late_minutes'] ?? 0}m  •  ${codexText(context, 'عمل')} ${_duration(day['worked_minutes'])}'),
                trailing: Wrap(
                  spacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _StatusPill(status: day['status']?.toString() ?? 'scheduled'),
                    if (canManage &&
                        !attendanceKeys.contains('${day['employee_uid']}|${day['work_date']}') &&
                        DateTime.tryParse(day['work_date'].toString())?.isBefore(DateTime(businessDate.year, businessDate.month, businessDate.day)) == true &&
                        (day['status'] == 'scheduled' || day['status'] == 'absence_pending'))
                      IconButton(
                        tooltip: day['status'] == 'absence_pending' ? codexText(context, 'اعتماد الغياب') : codexText(context, 'تسجيل غياب معلّق'),
                        onPressed: () => onAbsenceAction(day, day['status'] == 'absence_pending' ? 'absent_finalized' : 'absence_pending'),
                        icon: Icon(day['status'] == 'absence_pending' ? Icons.verified_outlined : Icons.pending_actions_outlined),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ShiftsTab extends StatelessWidget {
  const _ShiftsTab({required this.shifts, required this.canManage, required this.onEdit, required this.onToggle});
  final List<Map<String, dynamic>> shifts;
  final bool canManage;
  final ValueChanged<Map<String, dynamic>> onEdit;
  final void Function(Map<String, dynamic>, bool) onToggle;

  @override
  Widget build(BuildContext context) {
    if (shifts.isEmpty) return const _Empty(message: 'لم يتم إنشاء أي شيفت حتى الآن.');
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _ShiftSectionHero(icon: Icons.schedule_rounded, eyebrow: 'SHIFT MANAGEMENT', title: codexText(context, 'تعريف الشيفتات'), subtitle: codexText(context, 'إعداد ساعات العمل وأيام الدوام وفترة السماح.')),
        const SizedBox(height: 12),
        for (final shift in shifts)
          Card(
            child: ListTile(
              isThreeLine: true,
              leading: const Icon(Icons.access_time_filled_rounded),
              title: Text(shift['name']?.toString() ?? codexText(context, 'شيفت')),
              subtitle: Text('${_clock(shift['start_time'])}–${_clock(shift['end_time'])}  •  ${codexText(context, 'سماح')} ${shift['grace_minutes']} ${codexText(context, 'دقيقة')}\n${codexText(context, 'أيام العمل')}: ${codexText(context, _workingDays(shift['working_days']))}\n${shift['description'] ?? ''}'),
              trailing: canManage ? PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'edit') onEdit(shift);
                  if (value == 'toggle') onToggle(shift, shift['is_active'] != true);
                },
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'edit', child: Text(codexText(context, 'تعديل'))),
                  PopupMenuItem(value: 'toggle', child: Text(shift['is_active'] == true ? codexText(context, 'إيقاف الشيفت') : codexText(context, 'تفعيل الشيفت'))),
                ],
              ) : _StatusPill(status: shift['is_active'] == true ? 'active' : 'inactive'),
            ),
          ),
      ],
    );
  }
}

class _AssignmentsTab extends StatelessWidget {
  const _AssignmentsTab({required this.assignments, required this.employees, required this.shifts, required this.canManage, required this.onCreate, required this.onGenerate, required this.onEnd});
  final List<Map<String, dynamic>> assignments;
  final List<Map<String, dynamic>> employees;
  final List<Map<String, dynamic>> shifts;
  final bool canManage;
  final VoidCallback onCreate;
  final ValueChanged<Map<String, dynamic>> onGenerate;
  final ValueChanged<Map<String, dynamic>> onEnd;

  @override
  Widget build(BuildContext context) {
    final employeeNames = {for (final e in employees) e['firebase_uid'].toString(): e['full_name']?.toString() ?? 'موظف'};
    final shiftNames = {for (final s in shifts) s['id'].toString(): s['name']?.toString() ?? 'شيفت'};
    if (assignments.isEmpty) return _Empty(message: 'لا توجد تعيينات شيفتات.', action: canManage ? TextButton.icon(onPressed: onCreate, icon: const Icon(Icons.add), label: Text(codexText(context, 'تعيين شيفت'))) : null);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _ShiftSectionHero(icon: Icons.assignment_ind_outlined, eyebrow: 'TEAM ASSIGNMENTS', title: codexText(context, 'تعيينات الموظفين'), subtitle: codexText(context, 'كل موظف له تعيين فعال واحد فقط في أي فترة زمنية.')),
        const SizedBox(height: 12),
        for (final assignment in assignments)
          Card(
            child: ListTile(
              title: Text(employeeNames[assignment['employee_uid']] ?? codexText(context, 'موظف')),
              subtitle: Text('${shiftNames[assignment['shift_id']] ?? codexText(context, 'شيفت')}  •  ${codexText(context, 'من')} ${assignment['effective_from']}  •  ${codexText(context, 'حتى')} ${assignment['effective_to'] ?? codexText(context, 'مفتوح')}'),
              trailing: canManage ? PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'generate') onGenerate(assignment);
                  if (value == 'end') onEnd(assignment);
                },
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'generate', child: Text(codexText(context, 'توليد أيام الجدول'))),
                  if (assignment['effective_to'] == null)
                    PopupMenuItem(value: 'end', child: Text(codexText(context, 'إنهاء التعيين'))),
                ],
              ) : const Icon(Icons.chevron_left_rounded),
            ),
          ),
      ],
    );
  }
}

class _ScheduleData {
  const _ScheduleData(this.days, this.attendanceKeys);
  final List<Map<String, dynamic>> days;
  final Set<String> attendanceKeys;
}

class _ShiftData {
  const _ShiftData(this.shifts, this.assignments, this.employees);
  final List<Map<String, dynamic>> shifts;
  final List<Map<String, dynamic>> assignments;
  final List<Map<String, dynamic>> employees;
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [Text(codexText(context, message), textAlign: TextAlign.center), const SizedBox(height: 12), FilledButton.icon(onPressed: onRetry, icon: const Icon(Icons.refresh), label: Text(codexText(context, 'إعادة المحاولة')))])));
}

class _Empty extends StatelessWidget {
  const _Empty({required this.message, this.action});
  final String message;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.event_busy_outlined, size: 42), const SizedBox(height: 12), Text(message, textAlign: TextAlign.center), if (action != null) action!])));
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});
  final String status;
  @override
  Widget build(BuildContext context) {
    final label = switch (status) {
      'scheduled' => 'مجدول',
      'present' => 'حاضر',
      'late' => 'متأخر',
      'absence_pending' => 'غياب معلّق',
      'absent_finalized' => 'غياب معتمد',
      'non_working_day' => 'إجازة أسبوعية',
      'excused' => 'بعذر',
      'active' => 'نشط',
      'inactive' => 'متوقف',
      _ => status,
    };
    return Chip(label: Text(label, style: const TextStyle(fontSize: 11)));
  }
}

TimeOfDay? _parseTime(String? value) {
  if (value == null) return null;
  final parts = value.split(':');
  if (parts.length < 2) return null;
  final hour = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  if (hour == null || minute == null || hour > 23 || minute > 59) return null;
  return TimeOfDay(hour: hour, minute: minute);
}

int _minutes(TimeOfDay value) => value.hour * 60 + value.minute;
String _timeValue(TimeOfDay value) => '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}:00';
String _dateKey(DateTime value) => '${value.year}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
String _dateLabel(DateTime value) => '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year}';
String _clock(dynamic value) {
  if (value == null) return '—';
  final raw = value.toString();
  final parsed = DateTime.tryParse(raw) ?? DateTime.tryParse('2000-01-01T$raw');
  if (parsed == null) return raw;
  final local = parsed.toLocal();
  return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
}
String _duration(dynamic value) {
  if (value == null) return 'غير محدد';
  final minutes = int.tryParse(value.toString());
  if (minutes == null) return '—';
  return '${minutes ~/ 60} س ${minutes % 60} د';
}
String _workingDays(dynamic value) {
  if (value is! List) return '—';
  const names = {1:'الاثنين',2:'الثلاثاء',3:'الأربعاء',4:'الخميس',5:'الجمعة',6:'السبت',7:'الأحد'};
  return value.map((v) => names[int.tryParse(v.toString())] ?? '').where((v) => v.isNotEmpty).join('، ');
}


class _ShiftSectionHero extends StatelessWidget {
  const _ShiftSectionHero({required this.icon, required this.eyebrow, required this.title, required this.subtitle});
  final IconData icon;
  final String eyebrow;
  final String title;
  final String subtitle;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(22),
      gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF2563EB), Color(0xFF173B86), Color(0xFF1C2A3D)]),
      boxShadow: [BoxShadow(color: const Color(0xFF2563EB).withOpacity(.13), blurRadius: 20, offset: const Offset(0, 8))],
    ),
    child: Row(children: [
      Container(width: 44, height: 44, decoration: BoxDecoration(color: Colors.white.withOpacity(.14), borderRadius: BorderRadius.circular(14)), child: Icon(icon, color: Colors.white, size: 23)),
      const SizedBox(width: 12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(eyebrow, style: const TextStyle(color: Color(0xFFDCE8FF), fontSize: 9, letterSpacing: 1.3, fontWeight: FontWeight.w900)),
        const SizedBox(height: 4),
        Text(title, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w900)),
        const SizedBox(height: 3),
        Text(subtitle, style: const TextStyle(color: Color(0xFFDCE8FF), fontSize: 10, height: 1.35)),
      ])),
      const SizedBox(width: 6),
      const Icon(Icons.auto_awesome_rounded, color: Color(0xFFBBD0FF), size: 20),
    ]),
  );
}
