import '../../../core/localization/codex_localization.dart';
﻿
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'dart:typed_data';
import 'package:excel_plus/excel_plus.dart' hide Border;
import 'package:share_plus/share_plus.dart';
import 'package:cross_file/cross_file.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import '../../../core/widgets/codex_loading_skeleton.dart';
import '../../../core/utils/excel_export_codec.dart';
import 'attendance_cairo_business_date_provider.dart';

final attendanceRecordsProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) throw StateError('تعذر الاتصال بالخدمة.');
  final cairoDate = await ref.watch(attendanceCairoBusinessDateProvider.future);
  final rows = await client.from('employee_attendance')
      .select('id,employee_uid,work_date,check_in_at,check_out_at,status,notes')
      .order('work_date', ascending: false)
      .order('check_in_at', ascending: false)
      .order('id', ascending: true)
      .limit(60);
  final output = rows.map((row) => Map<String, dynamic>.from(row)).toList();

  // Keep the current user's attendance available for check-out even when
  // the 60 most recent team rows do not include their record.
  final uid = client.auth.currentUser?.id;
  if (uid != null) {
    final todayKey =
        '${cairoDate.year}-${cairoDate.month.toString().padLeft(2, '0')}-${cairoDate.day.toString().padLeft(2, '0')}';
    final ownToday = await client
        .from('employee_attendance')
        .select('id,employee_uid,work_date,check_in_at,check_out_at,status,notes')
        .eq('employee_uid', uid)
        .eq('work_date', todayKey)
        .maybeSingle();
    if (ownToday != null &&
        !output.any((row) => row['id'] == ownToday['id'])) {
      output.insert(0, Map<String, dynamic>.from(ownToday));
    }
  }
  return output;
});

final attendanceMonthlyRecordsProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) throw StateError('تعذر الاتصال بالخدمة.');
  final cairoDate = await ref.watch(attendanceCairoBusinessDateProvider.future);

  // Use the server's Africa/Cairo business date, never the device timezone.
  final now = cairoDate;
  final monthStart = DateTime(now.year, now.month, 1);
  final nextMonth = DateTime(now.year, now.month + 1, 1);
  final startKey = '${monthStart.year}-${monthStart.month.toString().padLeft(2, '0')}-01';
  final endKey = '${nextMonth.year}-${nextMonth.month.toString().padLeft(2, '0')}-01';

  final output = <Map<String, dynamic>>[];
  var offset = 0;
  while (true) {
    final rows = await client
        .from('employee_attendance')
        .select('id,employee_uid,work_date,check_in_at,check_out_at,status')
        .gte('work_date', startKey)
        .lt('work_date', endKey)
        .order('work_date', ascending: false)
        .order('check_in_at', ascending: false)
        .order('id', ascending: true)
        .range(offset, offset + 999);
    final page = rows.map((row) => Map<String, dynamic>.from(row)).toList();
    output.addAll(page);
    if (page.length < 1000) break;
    offset += page.length;
  }
  return output;
});

final attendanceUsersProvider = FutureProvider.autoDispose<Map<String, String>>((ref) async {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) throw StateError('تعذر الاتصال بالخدمة.');
  final directory = await client.rpc('get_codex_employee_directory');
  final rows = (directory as List).where((row) => row['is_active'] == true);
  return {
    for (final row in rows)
      row['firebase_uid'] as String: row['full_name'] as String? ?? 'موظف',
  };
});


Future<List<Map<String, dynamic>>> _fetchExcelRows(
  dynamic client,
  String table,
  String columns,
  String orderColumn,
) async {
  final output = <Map<String, dynamic>>[];
  int offset = 0;
  while (true) {
    final response = await client
        .from(table)
        .select(columns)
        .order(orderColumn, ascending: false)
        .order('id', ascending: true)
        .range(offset, offset + 999);
    final page = response.map((row) => Map<String, dynamic>.from(row)).toList();
    output.addAll(page);
    if (page.length < 1000) break;
    offset = (offset + page.length).toInt();
  }
  return output;
}

Future<void> _exportEmployeeExcel(BuildContext context, WidgetRef ref) async {
  try {
    final client = ref.read(supabaseClientProvider);
    if (client == null) throw StateError('تعذر الاتصال بالخدمة.');
    final policy = ref.read(accessPolicyProvider).valueOrNull;
    final canSeeTeam = policy?.allows(CodexPermission.viewTeam) ?? false;
    final canSeeAttendance = policy?.allows(CodexPermission.viewAllAttendance) ?? false;
    final canSeeReports = policy?.allows(CodexPermission.viewReports) ?? false;
    if (!canSeeTeam && !canSeeAttendance && !canSeeReports) {
      throw StateError('لا تملك صلاحية تصدير بيانات الموظفين.');
    }

    final book = Excel.createExcel();
    var firstSheet = true;
    var totalRows = 0;
    void addSheet(String name, Map<String, String> columns, List<Map<String, dynamic>> rows) {
      if (firstSheet) {
        book.rename('Sheet1', name);
        firstSheet = false;
      }
      final sheet = book[name];
      sheet.appendRow(excelExportHeaderValues(columns).map((header) => TextCellValue(header)).toList());
      for (final row in rows) {
        sheet.appendRow(excelExportRowValues(columns, row).map((value) => TextCellValue(value)).toList());
      }
      totalRows += rows.length;
    }

    if (canSeeTeam) {
      final directory = await client.rpc('get_codex_employee_directory');
      final employees = (directory as List)
          .where((row) => row['is_active'] == true)
          .map((row) => Map<String, dynamic>.from(row as Map))
          .toList();
      addSheet('Employees', employeeExcelColumns, employees);
    }

    if (canSeeAttendance) {
      final attendance = await _fetchExcelRows(
        client, 'employee_attendance',
        'id,employee_uid,work_date,check_in_at,check_out_at,status,source,notes,created_at',
        'work_date',
      );
      addSheet('Attendance', attendanceExcelColumns, attendance);
    }

    if (canSeeReports) {
      final targets = await _fetchExcelRows(
        client, 'employee_targets',
        'id,employee_uid,metric_key,metric_label,period_type,period_start,period_end,target_value,actual_value,unit,department_key,notes,created_at',
        'period_start',
      );
      addSheet('Employee Targets', employeeTargetExcelColumns, targets);
    }

    final bytes = book.encode();
    if (bytes == null || bytes.isEmpty) throw StateError('تعذر إنشاء ملف Excel.');
    await client.rpc('log_client_export', params: {
      'p_export_type': 'report',
      'p_row_count': totalRows,
      'p_filters': {
        'module': 'employees',
        'employees': canSeeTeam,
        'attendance': canSeeAttendance,
        'targets': canSeeReports,
        'scope': 'rows_visible_under_rls',
        'pagination': 1000,
      },
    });
    await SharePlus.instance.share(ShareParams(
      files: [
        XFile.fromData(
          Uint8List.fromList(bytes),
          name: 'CODEX_Employee_Reports.xlsx',
          mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        ),
      ],
      text: 'تقارير الموظفين والحضور — $totalRows سجل',
    ));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${codexText(context, 'تم تجهيز ملف الموظفين بعدد')} $totalRows ${codexText(context, 'سجل')}.')),
    );
  } catch (error) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(codexText(context, 'تعذر تصدير بيانات الموظفين. تحقق من الصلاحيات والاتصال وحاول مرة أخرى.'))),
    );
  }
}

class AttendanceApprovalsPanel extends ConsumerStatefulWidget {
  const AttendanceApprovalsPanel({required this.canSubmit, required this.canReview, super.key});

  final bool canSubmit;
  final bool canReview;

  @override
  ConsumerState<AttendanceApprovalsPanel> createState() => _AttendanceApprovalsPanelState();
}

class _AttendanceApprovalsPanelState extends ConsumerState<AttendanceApprovalsPanel> {
  late Future<_AttendanceApprovalData> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_AttendanceApprovalData> _load() async {
    final db = ref.read(supabaseClientProvider);
    if (db == null) throw StateError('تعذر الاتصال بالخدمة.');
    const pageSize = 200;
    final approvals = <Map<String, dynamic>>[];
    var offset = 0;
    while (true) {
      final rows = await db.from('attendance_period_approvals')
          .select('id,employee_uid,period_start,period_end,present_days,late_days,absent_days,excused_days,worked_minutes,status,submitted_by_uid,submitted_at,reviewed_at,review_comment')
          .order('submitted_at', ascending: false)
          .order('id', ascending: true)
          .range(offset, offset + pageSize - 1);
      approvals.addAll(rows.map((row) => Map<String, dynamic>.from(row)));
      if (rows.length < pageSize) break;
      offset += rows.length;
    }
    final employeeIds = approvals.map((row) => row['employee_uid'] as String).toSet().toList();
    var names = <String, String>{};
    if (employeeIds.isNotEmpty) {
      final directory = await db.rpc('get_codex_employee_directory');
      final people = (directory as List).where(
        (person) => employeeIds.contains(person['firebase_uid'] as String),
      );
      names = {
        for (final person in people)
          person['firebase_uid'] as String:
              person['full_name'] as String? ?? 'موظف',
      };
    }
    return _AttendanceApprovalData(approvals, names);
  }

  void _refresh() => setState(() => _future = _load());

  void _message(String value) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  Future<void> _submitCurrentMonth() async {
    if (!widget.canSubmit ||
        ref.read(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageAttendance) != true) {
      _message('تجهيز ملخصات الحضور يتطلب صلاحية إدارة الحضور.');
      return;
    }
    final db = ref.read(supabaseClientProvider);
    if (db == null) return;
    try {
      final businessDate = await ref.read(attendanceCairoBusinessDateProvider.future);
      // Close the last complete month; never submit a partial current month.
      final end = DateTime(businessDate.year, businessDate.month, 0);
      final start = DateTime(end.year, end.month, 1);
      final startKey = '${start.year}-${start.month.toString().padLeft(2, '0')}-01';
      final endKey = '${end.year}-${end.month.toString().padLeft(2, '0')}-${end.day.toString().padLeft(2, '0')}';
      final directory = await db.rpc('get_codex_employee_directory');
      final employees = (directory as List)
          .where((employee) => employee['is_active'] == true);
      var submitted = 0;
      for (final employee in employees) {
        final result = await db.rpc('submit_attendance_period', params: {
          'p_employee_uid': employee['firebase_uid'],
          'p_period_start': startKey,
          'p_period_end': endKey,
        });
        if (result != null) submitted++;
      }
      _refresh();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${codexText(context, 'تم تجهيز')} $submitted ${codexText(context, 'ملخص حضور للمراجعة')}.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(codexText(context, 'تعذر تجهيز ملخصات الحضور. تحقق من الصلاحيات والاتصال وحاول مرة أخرى.'))),
        );
      }
    }
  }

  Future<void> _review(Map<String, dynamic> row, String decision) async {
    final policy = ref.read(accessPolicyProvider).valueOrNull;
    final uid = ref.read(supabaseClientProvider)?.auth.currentUser?.id;
    if (!widget.canReview || policy == null ||
        (!policy.allows(CodexPermission.reviewAttendance) &&
            !policy.allows(CodexPermission.manageAttendance)) ||
        row['submitted_by_uid']?.toString() == uid) {
      _message('لا تملك صلاحية مراجعة هذا الملخص أو لا يمكنك مراجعة طلب أرسلته بنفسك.');
      return;
    }
    final db = ref.read(supabaseClientProvider);
    if (db == null) return;
    String? comment;
    if (decision == 'rejected') {
      comment = await showDialog<String>(
        context: context,
        builder: (dialogContext) {
          final controller = TextEditingController();
          return AlertDialog(
            title: Text(codexText(context, 'سبب رفض ملخص الحضور')),
            content: TextField(
              controller: controller,
              autofocus: true,
              minLines: 2,
              maxLines: 4,
              decoration: InputDecoration(
                labelText: codexText(context, 'سبب الرفض'),
                border: OutlineInputBorder(),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(codexText(context, 'إلغاء')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
                child: Text(codexText(context, 'تأكيد الرفض')),
              ),
            ],
          );
        },
      );
      if (comment == null || comment.trim().isEmpty) return;
    }
    try {
      await db.rpc('review_attendance_period', params: {
        'p_approval_id': row['id'],
        'p_decision': decision,
        'p_comment': comment,
      });
      _refresh();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(codexText(context, 'تعذر مراجعة ملخص الحضور. تحقق من حالة الطلب والصلاحيات.'))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_AttendanceApprovalData>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: LinearProgressIndicator(),
            ),
          );
        }
        if (snapshot.hasError) {
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(codexText(context, 'مراجعة الحضور الشهري'), style: TextStyle(fontWeight: FontWeight.w900)),
                  const SizedBox(height: 6),
                  Text(codexText(context, 'ميزة اعتماد الملخصات غير متاحة حاليًا.')),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton(onPressed: _refresh, child: Text(codexText(context, 'إعادة المحاولة'))),
                  ),
                ],
              ),
            ),
          );
        }
        final data = snapshot.data!;
        final pending = data.rows.where((row) => row['status'] == 'pending').length;
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(codexText(context, 'مراجعة الحضور الشهري'), style: TextStyle(fontWeight: FontWeight.w900)),
                    ),
                    IconButton(
                      tooltip: codexText(context, 'تحديث'),
                      onPressed: _refresh,
                      icon: const Icon(Icons.refresh),
                    ),
                  ],
                ),
                Text('${codexText(context, 'ملخصات معلّقة للمراجعة')}: $pending'),
                const SizedBox(height: 8),
                if (widget.canSubmit)
                  OutlinedButton.icon(
                    onPressed: _submitCurrentMonth,
                    icon: const Icon(Icons.fact_check_outlined),
                    label: Text(codexText(context, 'تجهيز ملخصات الشهر السابق')),
                  ),
                if (data.rows.isEmpty)
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text(codexText(context, 'لا توجد ملخصات حضور مرسلة للمراجعة.')),
                  ),
                for (final row in data.rows)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      row['status'] == 'approved'
                          ? Icons.verified_outlined
                          : row['status'] == 'rejected'
                              ? Icons.report_gmailerrorred_outlined
                              : Icons.pending_actions_outlined,
                    ),
                    title: Text(data.names[row['employee_uid']] ?? codexText(context, 'موظف')),
                    subtitle: Text(
                      '${row['period_start']} • حضور: ${row['present_days']} • تأخير: ${row['late_days']} • غياب: ${row['absent_days']} • معذور: ${row['excused_days']} • ساعات: ${((row['worked_minutes'] as num?)?.toInt() ?? 0) ~/ 60}',
                    ),
                    trailing: row['status'] == 'pending' &&
                            widget.canReview &&
                            row['submitted_by_uid']?.toString() != ref.read(supabaseClientProvider)?.auth.currentUser?.id
                        ? Wrap(
                            spacing: 0,
                            children: [
                              IconButton(
                                tooltip: codexText(context, 'اعتماد'),
                                onPressed: () => _review(row, 'approved'),
                                icon: const Icon(Icons.check_circle_outline, color: Colors.green),
                              ),
                              IconButton(
                                tooltip: codexText(context, 'رفض'),
                                onPressed: () => _review(row, 'rejected'),
                                icon: const Icon(Icons.cancel_outlined, color: Colors.red),
                              ),
                            ],
                          )
                        : Chip(
                            label: Text(row['status'] == 'approved'
                                ? 'معتمد'
                                : row['status'] == 'rejected'
                                    ? 'مرفوض'
                                    : 'معلّق'),
                          ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _AttendanceApprovalData {
  const _AttendanceApprovalData(this.rows, this.names);
  final List<Map<String, dynamic>> rows;
  final Map<String, String> names;
}

class _AttendanceHero extends StatelessWidget {
  const _AttendanceHero({required this.dateLabel});
  final String dateLabel;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      padding: const EdgeInsets.fromLTRB(20, 19, 18, 18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF2563EB), Color(0xFF174080), Color(0xFF080A0F)],
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF2563EB).withOpacity(.16),
            blurRadius: 26,
            offset: const Offset(0, 11),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            left: -34,
            top: -48,
            child: Container(
              width: 150,
              height: 150,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white.withOpacity(.10), width: 19),
              ),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.schedule_rounded, color: Color(0xFFBBD7FF), size: 15),
                      SizedBox(width: 7),
                      Text('CODEX TEAM OPERATIONS', style: TextStyle(
                        color: Color(0xFFBBD7FF), fontSize: 9,
                        letterSpacing: 1.25, fontWeight: FontWeight.w900,
                      )),
                    ]),
                    const SizedBox(height: 10),
                    Text(codexText(context, 'الحضور والانصراف'), style: TextStyle(
                      color: Colors.white, fontSize: 22,
                      fontWeight: FontWeight.w900, height: 1.2,
                    )),
                    const SizedBox(height: 7),
                    Text('${codexText(context, 'متابعة الدوام وسجل الفريق')} • $dateLabel',
                      style: const TextStyle(color: Color(0xFFDCE8FF), fontSize: 11, height: 1.6)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF9ACBFF), Color(0xFF2563EB), Color(0xFF102B65)],
                  ),
                  border: Border.all(color: Colors.white.withOpacity(.62), width: 1.3),
                  boxShadow: [BoxShadow(
                    color: Colors.black.withOpacity(.22),
                    blurRadius: 18, offset: const Offset(0, 8),
                  )],
                ),
                child: const Icon(Icons.fingerprint_rounded, color: Colors.white, size: 31),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class AttendancePage extends ConsumerWidget {
  const AttendancePage({super.key});

  String _date(DateTime value) => '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year}';
  String _time(dynamic value) {
    if (value == null) return '—';
    final date = DateTime.tryParse(value.toString())?.toLocal();
    if (date == null) return '—';
    return '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final records = ref.watch(attendanceRecordsProvider);
    final attendanceMonthlyRecords = ref.watch(attendanceMonthlyRecordsProvider);
    final users = ref.watch(attendanceUsersProvider);
    final policy = ref.watch(accessPolicyProvider).valueOrNull;
    final uid = ref.watch(supabaseClientProvider)?.auth.currentUser?.id;
    final today = ref.watch(attendanceCairoBusinessDateProvider).valueOrNull ?? DateTime.now();
    final todayKey = '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    final todayMatches = records.valueOrNull?.where((r) => r['employee_uid'] == uid && r['work_date'] == todayKey).toList() ?? <Map<String, dynamic>>[];
    final ownToday = todayMatches.isEmpty ? null : todayMatches.first;
    final canManage = policy?.allows(CodexPermission.manageAttendance) ?? false;
    final canReviewAttendance = policy?.allows(CodexPermission.reviewAttendance) ?? false;
    final canSeeAll = policy?.allows(CodexPermission.viewAllAttendance) ?? false;
    final canSeeTeam = policy?.allows(CodexPermission.viewTeam) ?? false;
    final canSeeReports = policy?.allows(CodexPermission.viewReports) ?? false;

    return Directionality(
      textDirection: Directionality.of(context),
      child: Scaffold(
        appBar: AppBar(
          title: Text(codexText(context, 'الحضور والانصراف'), style: TextStyle(fontWeight: FontWeight.w900)),
          actions: [
            if (canManage)
              IconButton(tooltip: codexText(context, 'إدارة الشيفتات وجداول الدوام'), onPressed: () => context.push('/attendance/shifts'), icon: const Icon(Icons.calendar_month_outlined)),
            if (canSeeAll || canSeeTeam || canSeeReports)
              IconButton(tooltip: codexText(context, 'تصدير Excel للموظفين'), onPressed: () => _exportEmployeeExcel(context, ref), icon: const Icon(Icons.file_download_outlined)),
            IconButton(tooltip: codexText(context, 'تحديث'), onPressed: () { ref.invalidate(attendanceCairoBusinessDateProvider); ref.invalidate(attendanceRecordsProvider); ref.invalidate(attendanceMonthlyRecordsProvider); }, icon: const Icon(Icons.refresh)),
          ],
        ),
        body: records.when(
          loading: () => const CodexLoadingSkeleton(),
          error: (error, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(codexText(context, 'تعذر تحميل سجل الحضور. تحقق من اتصالك وصلاحياتك ثم حاول مرة أخرى.'), textAlign: TextAlign.center),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () {
                    ref.invalidate(attendanceCairoBusinessDateProvider);
                    ref.invalidate(attendanceRecordsProvider);
                    ref.invalidate(attendanceMonthlyRecordsProvider);
                  },
                  icon: const Icon(Icons.refresh),
                  label: Text(codexText(context, 'إعادة المحاولة')),
                ),
              ]),
            ),
          ),
          data: (items) {
            final presentToday = items.where((r) => r['work_date'] == todayKey && (r['status'] == 'present' || r['status'] == 'late')).length;
            final excusedToday = items.where((r) => r['work_date'] == todayKey && r['status'] == 'excused').length;
            final completedToday = items.where((r) => r['work_date'] == todayKey && r['check_out_at'] != null).length;
            return RefreshIndicator(
              onRefresh: () async { ref.invalidate(attendanceRecordsProvider); ref.invalidate(attendanceMonthlyRecordsProvider); await Future.wait([ref.read(attendanceRecordsProvider.future), ref.read(attendanceMonthlyRecordsProvider.future)]); },
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                children: [
                  _AttendanceHero(dateLabel: _date(today)),
                  if (canManage || canReviewAttendance) ...[
                    const SizedBox(height: 12),
                    AttendanceApprovalsPanel(
                      canSubmit: canManage,
                      canReview: canManage || canReviewAttendance,
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(child: _AttendanceMetric(value: '$presentToday', label: codexText(context, 'حضور اليوم*'))),
                    const SizedBox(width: 8),
                    Expanded(child: _AttendanceMetric(value: '$completedToday', label: codexText(context, 'انصراف اليوم*'))),
                    const SizedBox(width: 8),
                    Expanded(child: _AttendanceMetric(value: '${items.length}', label: codexText(context, 'السجلات المعروضة'))),
                  ]),
                  Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: Text('${codexText(context, 'إذن اليوم*')}: $excusedToday', style: TextStyle(fontSize: 11, color: Colors.grey)),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: Text('* ${codexText(context, 'الأرقام محسوبة من آخر 60 سجلًا، مع إضافة سجل حضورك اليوم إذا لم يكن ضمنها؛ وليست إجماليًا يوميًا شاملًا.')}', style: TextStyle(fontSize: 10, color: Colors.grey)),
                  ),
                  if (canSeeAll || canManage) ...[
                    const SizedBox(height: 12),
                    attendanceMonthlyRecords.when(
                      loading: () => const Card(child: Padding(
                        padding: EdgeInsets.all(16),
                        child: LinearProgressIndicator(),
                      )),
                      error: (error, _) => Card(child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(children: [
                          Expanded(child: Text(codexText(context, 'تعذر تحميل ملخص الشهر. حاول تحديث الصفحة.'))),
                          IconButton(
                            tooltip: codexText(context, 'إعادة المحاولة'),
                            onPressed: () => ref.invalidate(attendanceMonthlyRecordsProvider),
                            icon: const Icon(Icons.refresh),
                          ),
                        ]),
                      )),
                      data: (monthRows) {
                        final lateCount = monthRows.where((row) => row['status'] == 'late').length;
                        final excusedCount = monthRows.where((row) => row['status'] == 'excused').length;
                        final absentCount = monthRows.where((row) => row['status'] == 'absent').length;
                        final completed = monthRows.where((row) => row['check_out_at'] != null);
                        var workedMinutes = 0;
                        for (final row in completed) {
                          final checkIn = DateTime.tryParse(row['check_in_at']?.toString() ?? '');
                          final checkOut = DateTime.tryParse(row['check_out_at']?.toString() ?? '');
                          if (checkIn != null && checkOut != null && checkOut.isAfter(checkIn)) {
                            workedMinutes += checkOut.difference(checkIn).inMinutes;
                          }
                        }
                        final hours = (workedMinutes / 60).toStringAsFixed(1);
                        return Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(codexText(context, 'ملخص الشهر الحالي'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
                                const SizedBox(height: 4),
                                Text(codexText(context, 'السجلات الظاهرة حسب صلاحيات حسابك. الغياب غير المسجل لا يُحسب، والمدة لا تخصم الاستراحات.'), style: TextStyle(fontSize: 11, color: Colors.grey)),
                                const SizedBox(height: 12),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    _AttendanceMetric(value: '${monthRows.length}', label: 'سجلات الشهر'),
                                    _AttendanceMetric(value: '$lateCount', label: 'مرات التأخير المسجلة'),
                                    _AttendanceMetric(value: '$excusedCount', label: 'مرات الإذن المسجلة'),
                                    _AttendanceMetric(value: '$absentCount', label: 'حالات الغياب المسجلة'),
                                    _AttendanceMetric(value: '$hours', label: 'مدة الحضور والانصراف'),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                  const SizedBox(height: 14),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Text(codexText(context, 'تسجيل حضورك'), style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                        const SizedBox(height: 6),
                        Text(
                          ownToday == null ? 'لم يتم تسجيل حضورك اليوم بعد.' : ownToday['check_out_at'] == null ? 'تم تسجيل حضورك الساعة ${_time(ownToday['check_in_at'])}.' : 'تم تسجيل حضورك وانصرافك لهذا اليوم.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(height: 12),
                        if (ownToday == null)
                          FilledButton.icon(
                            onPressed: uid == null ? null : () => _checkIn(context, ref, uid, todayKey),
                            icon: const Icon(Icons.login_rounded),
                            label: Text(codexText(context, 'تسجيل الحضور')),
                          )
                        else if (ownToday['check_out_at'] == null)
                          FilledButton.icon(
                            onPressed: uid == null ? null : () => _checkOut(context, ref, ownToday['id'] as String),
                            icon: const Icon(Icons.logout_rounded),
                            label: Text(codexText(context, 'تسجيل الانصراف')),
                          )
                        else
                          Chip(avatar: const Icon(Icons.check_circle, color: Colors.green), label: Text(codexText(context, 'تم تسجيل اليوم'))),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(children: [
                    Expanded(child: Text(canSeeAll ? codexText(context, 'سجل الفريق') : codexText(context, 'سجلك'), style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900))),
                    Text('${items.length} ${codexText(context, 'سجل')}', style: Theme.of(context).textTheme.bodySmall),
                  ]),
                  const SizedBox(height: 8),
                  if (items.isEmpty)
                    Padding(padding: EdgeInsets.all(32), child: Center(child: Text(codexText(context, 'لا توجد سجلات حضور حتى الآن.'))))
                  else
                    ...items.map((row) {
                      final name = users.valueOrNull?[row['employee_uid']] ?? (row['employee_uid'] == uid ? 'أنت' : 'موظف');
                      final checkedOut = row['check_out_at'] != null;
                      final status = row['status'] == 'late' ? 'متأخر' : row['status'] == 'absent' ? 'غائب' : row['status'] == 'excused' ? 'إذن' : 'حاضر';
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: CircleAvatar(child: Icon(checkedOut ? Icons.check_circle_outline : Icons.access_time)),
                          title: Text(name, style: const TextStyle(fontWeight: FontWeight.w800)),
                          subtitle: Text(
                            '${row['work_date']} • حضور ${_time(row['check_in_at'])} • انصراف ${_time(row['check_out_at'])} • الحالة: $status',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: canManage
                              ? IconButton(
                                  tooltip: codexText(context, 'تصحيح سجل الحضور'),
                                  onPressed: () => _editRecord(context, ref, row),
                                  icon: const Icon(Icons.edit_outlined),
                                )
                              : null,
                        ),
                      );
                    }),
                  if (!canManage && !canSeeAll)
                    Padding(padding: EdgeInsets.only(top: 8), child: Text(codexText(context, 'يمكنك تسجيل حضورك وانصرافك، ولا يمكنك الاطلاع على سجلات باقي الفريق.'), style: TextStyle(fontSize: 11, color: Colors.grey))),
                ],
              ),
            );
          },
        ),
      ),
    );
  }


  Future<void> _editRecord(BuildContext context, WidgetRef ref, Map<String,dynamic> row) async {
    final values = await showDialog<Map<String,dynamic>>(
      context: context,
      builder: (_) => _AttendanceCorrectionDialog(record: row),
    );
    if (values == null || !context.mounted) return;
    try {
      await ref.read(supabaseClientProvider)!.from('employee_attendance')
          .update({
            ...values,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', row['id']);
      ref.invalidate(attendanceRecordsProvider);
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(codexText(context, 'تم تصحيح سجل الحضور.'))),
      );
    } catch (error) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(codexText(context, 'تعذر تصحيح سجل الحضور. تحقق من البيانات والصلاحيات وحاول مرة أخرى.'))),
      );
    }
  }

  Future<void> _checkIn(BuildContext context, WidgetRef ref, String uid, String workDate) async {
    try {
      final client = ref.read(supabaseClientProvider)!;
      await client.from('employee_attendance').insert({
        'employee_uid': uid,
        'work_date': workDate,
        // The database trigger stamps check-in using PostgreSQL server time.
        'status': 'present',
        'source': 'self',
        'created_by_uid': uid,
      });
      ref.invalidate(attendanceRecordsProvider);
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تم تسجيل حضورك بنجاح.'))));
    } catch (error) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر تسجيل الحضور. تحقق من اتصالك وحالة الدوام ثم حاول مرة أخرى.'))));
    }
  }

  Future<void> _checkOut(BuildContext context, WidgetRef ref, String id) async {
    try {
      final client = ref.read(supabaseClientProvider)!;
      await client.from('employee_attendance').update({'check_out_at': DateTime.now().toUtc().toIso8601String()}).eq('id', id);
      ref.invalidate(attendanceRecordsProvider);
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تم تسجيل الانصراف بنجاح.'))));
    } catch (error) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر تسجيل الانصراف. تحقق من حالة الدوام والاتصال ثم حاول مرة أخرى.'))));
    }
  }
}

class _AttendanceMetric extends StatelessWidget {
  const _AttendanceMetric({required this.value, required this.label});
  final String value;
  final String label;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
      child: Column(children: [
        Text(value, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
        const SizedBox(height: 3),
        Text(label, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
      ]),
    ),
  );
}

class _AttendanceCorrectionDialog extends StatefulWidget {
  const _AttendanceCorrectionDialog({required this.record});
  final Map<String,dynamic> record;
  @override
  State<_AttendanceCorrectionDialog> createState() => _AttendanceCorrectionDialogState();
}

class _AttendanceCorrectionDialogState extends State<_AttendanceCorrectionDialog> {
  late String _status;
  late DateTime _checkIn;
  DateTime? _checkOut;
  late final TextEditingController _notes;
  @override
  void initState() {
    super.initState();
    _status = widget.record['status'] as String? ?? 'present';
    _checkIn = DateTime.tryParse(widget.record['check_in_at']?.toString() ?? '')?.toLocal() ?? DateTime.now();
    _checkOut = DateTime.tryParse(widget.record['check_out_at']?.toString() ?? '')?.toLocal();
    _notes = TextEditingController(text: widget.record['notes'] as String? ?? '');
  }

  String _dateTimeLabel(DateTime value) =>
      '${value.day}/${value.month}/${value.year} • ${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';

  String _dateOnly(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

  Future<DateTime?> _pickDateTime(DateTime current) async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 3),
    );
    if (date == null || !mounted) return null;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(current),
    );
    if (time == null || !mounted) return null;
    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }
  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }
  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: Directionality.of(context),
    child: AlertDialog(
      title: Text(codexText(context, 'تصحيح سجل الحضور')),
      content: SizedBox(
        width: MediaQuery.sizeOf(context).width < 540 ? MediaQuery.sizeOf(context).width * .78 : 460,
        child: SingleChildScrollView(
          child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('${codexText(context, 'الموظف')}: ${widget.record['employee_uid']}'),
            const SizedBox(height: 8),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(codexText(context, 'وقت الحضور')),
              subtitle: Text(_dateTimeLabel(_checkIn)),
              trailing: IconButton(
                tooltip: codexText(context, 'تعديل وقت الحضور'),
                icon: const Icon(Icons.edit_calendar_outlined),
                onPressed: () async {
                  final value = await _pickDateTime(_checkIn);
                  if (value != null) setState(() => _checkIn = value);
                },
              ),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(codexText(context, 'وقت الانصراف')),
              subtitle: Text(_checkOut == null ? codexText(context, 'لم يتم تسجيل الانصراف') : _dateTimeLabel(_checkOut!)),
              trailing: Wrap(
                spacing: 0,
                children: [
                  IconButton(
                    tooltip: codexText(context, 'تعديل وقت الانصراف'),
                    icon: const Icon(Icons.edit_calendar_outlined),
                    onPressed: () async {
                      final value = await _pickDateTime(_checkOut ?? _checkIn);
                      if (value != null) setState(() => _checkOut = value);
                    },
                  ),
                  if (_checkOut != null)
                    IconButton(
                      tooltip: codexText(context, 'مسح وقت الانصراف'),
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => setState(() => _checkOut = null),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _status,
              decoration: InputDecoration(labelText: codexText(context, 'الحالة')),
              items: [
                DropdownMenuItem(value: 'present', child: Text(codexText(context, 'حاضر'))),
                DropdownMenuItem(value: 'late', child: Text(codexText(context, 'متأخر'))),
                DropdownMenuItem(value: 'absent', child: Text(codexText(context, 'غائب'))),
                DropdownMenuItem(value: 'excused', child: Text(codexText(context, 'إذن'))),
              ],
              onChanged: (value) => setState(() => _status = value ?? _status),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _notes,
              minLines: 2,
              maxLines: 4,
              decoration: InputDecoration(
                labelText: codexText(context, 'سبب التصحيح / ملاحظات'),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'أي تعديل على الحالة أو الأوقات أو الملاحظات يُسجل في سجل المراجعة.',
              style: TextStyle(fontSize: 11, color: Colors.grey),
            ),
          ],
        ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(codexText(context, 'إلغاء'))),
        FilledButton(
          onPressed: () {
            if (_checkOut != null && _checkOut!.isBefore(_checkIn)) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(codexText(context, 'وقت الانصراف يجب أن يكون بعد وقت الحضور.'))),
              );
              return;
            }
            Navigator.pop(context, {
              'work_date': _dateOnly(_checkIn),
              'check_in_at': _checkIn.toUtc().toIso8601String(),
              'check_out_at': _checkOut?.toUtc().toIso8601String(),
              'status': _status,
              'notes': _notes.text.trim().isEmpty ? null : _notes.text.trim(),
            });
          },
          child: Text(codexText(context, 'حفظ التصحيح')),
        ),
      ],
    ),
  );
}




