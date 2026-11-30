import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import '../domain/hr_records.dart';
import 'hr_providers.dart';

enum _HrTab { employees, attendance, leave, schedules, assignments, corrections }

class HrModulePage extends ConsumerStatefulWidget {
  const HrModulePage({super.key});
  @override
  ConsumerState<HrModulePage> createState() => _HrModulePageState();
}

class _HrModulePageState extends ConsumerState<HrModulePage> {
  final _enrollUid = TextEditingController();
  final _adminUid = TextEditingController();
  final _assignmentEmployeeUid = TextEditingController();
  final _scheduleEmployeeUid = TextEditingController();
  final _scheduleEffectiveDate = TextEditingController();
  final Map<WorkWeekday, TextEditingController> _weekdayMinutes = {
    for (final day in WorkWeekday.values) day: TextEditingController(),
  };
  EmployeeWorkSchedule? _loadedSchedule;
  bool _busy = false;

  bool get _ar => Localizations.localeOf(context).languageCode == 'ar';
  String _t(String ar, String en) => _ar ? ar : en;

  @override
  void dispose() {
    _enrollUid.dispose();
    _adminUid.dispose();
    _assignmentEmployeeUid.dispose();
    _scheduleEmployeeUid.dispose();
    _scheduleEffectiveDate.dispose();
    for (final controller in _weekdayMinutes.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _notice(String message) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (error) {
      _notice(_t('لم يتم حفظ العملية. ' + error.toString(), 'Operation was not saved. ' + error.toString()));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<_HrTab> _visibleTabs(AccessPolicy policy) => [
    if (policy.allows(CodexPermission.viewHrEmployees)) _HrTab.employees,
    if (policy.allows(CodexPermission.viewHrAttendance)) _HrTab.attendance,
    if (policy.allows(CodexPermission.viewHrLeave)) _HrTab.leave,
    if (policy.allows(CodexPermission.viewHrSchedules)) _HrTab.schedules,
    if (policy.allows(CodexPermission.manageHrAssignments)) _HrTab.assignments,
    if (policy.allows(CodexPermission.reviewAttendanceCorrections) &&
        policy.allows(CodexPermission.viewHrAttendance)) _HrTab.corrections,
  ];

  String _tabTitle(_HrTab tab) => switch (tab) {
    _HrTab.employees => _t('الموظفون', 'Employees'),
    _HrTab.attendance => _t('الحضور والانصراف', 'Attendance'),
    _HrTab.leave => _t('الإجازات', 'Leave'),
    _HrTab.schedules => _t('ساعات العمل', 'Work targets'),
    _HrTab.assignments => _t('توزيع المسؤولين', 'Admin assignments'),
    _HrTab.corrections => _t('تصحيحات الحضور', 'Attendance corrections'),
  };

  Widget _tabBody(_HrTab tab, AccessPolicy policy) => switch (tab) {
    _HrTab.employees => _employeesTab(policy),
    _HrTab.attendance => _attendanceTab(policy),
    _HrTab.leave => _leaveTab(policy),
    _HrTab.schedules => _schedulesTab(policy),
    _HrTab.assignments => _assignmentsTab(),
    _HrTab.corrections => _correctionsTab(),
  };

  @override
  Widget build(BuildContext context) {
    final policyAsync = ref.watch(accessPolicyProvider);
    return policyAsync.when(
      loading: () => Scaffold(appBar: AppBar(title: Text(_t('الموارد البشرية', 'Human Resources'))), body: const Center(child: CircularProgressIndicator())),
      error: (error, _) => Scaffold(
        appBar: AppBar(title: Text(_t('الموارد البشرية', 'Human Resources'))),
        body: Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_t('تعذر تحميل صلاحيات HR: ' + error.toString(), 'Could not load HR access: ' + error.toString())))),
      ),
      data: (policy) {
        final tabs = _visibleTabs(policy);
        if (tabs.isEmpty) {
          return Scaffold(appBar: AppBar(title: Text(_t('الموارد البشرية', 'Human Resources'))), body: Center(child: Text(_t('ليس لديك صلاحية لفتح وحدة HR.', 'You do not have permission to open HR.'))));
        }
        return DefaultTabController(
          length: tabs.length,
          child: Directionality(
            textDirection: _ar ? TextDirection.rtl : TextDirection.ltr,
            child: Scaffold(
              appBar: AppBar(
                title: Text(_t('الموارد البشرية', 'Human Resources')),
                actions: [
                  IconButton(
                    tooltip: _t('تحديث البيانات', 'Refresh data'),
                    onPressed: () {
                      ref.invalidate(hrEmployeesProvider);
                      ref.invalidate(hrAttendanceProvider);
                      ref.invalidate(hrAttendancePeriodsProvider);
                      ref.invalidate(hrAttendanceWorkdaySummariesProvider);
                      ref.invalidate(hrLeaveHistoryProvider);
                      ref.invalidate(hrLeaveTypesProvider);
                      ref.invalidate(hrScheduleProvider);
                      ref.invalidate(hrAdminAssignmentsProvider);
                      ref.invalidate(hrAttendanceCorrectionQueueProvider);
                    },
                    icon: const Icon(Icons.refresh),
                  ),
                ],
                bottom: TabBar(isScrollable: true, tabs: [for (final tab in tabs) Tab(text: _tabTitle(tab))]),
              ),
              body: TabBarView(
                children: [
                  for (final tab in tabs)
                    ListView(padding: const EdgeInsets.all(16), children: [
                      _tabBody(tab, policy),
                      const SizedBox(height: 24),
                    ]),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _sectionTitle(String title, {String? subtitle}) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
      if (subtitle != null) ...[const SizedBox(height: 4), Text(subtitle, style: Theme.of(context).textTheme.bodySmall)],
    ]),
  );

  String _durationLabel(int seconds) {
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    final remaining = seconds % 60;
    return hours.toString().padLeft(2, '0') + ':' +
        minutes.toString().padLeft(2, '0') + ':' +
        remaining.toString().padLeft(2, '0');
  }

  String _employeeLabel(String uid, AsyncValue<List<HrEmployee>> employees) {
    return employees.maybeWhen(
      data: (items) {
        for (final employee in items) {
          if (employee.uid == uid) return employee.fullName;
        }
        return uid;
      },
      orElse: () => uid,
    );
  }

  Widget _errorState(Object error) => Card(child: Padding(
    padding: const EdgeInsets.all(16),
    child: Text(_t('تعذر تحميل البيانات: ' + error.toString(), 'Could not load data: ' + error.toString())),
  ));

  Widget _employeesTab(AccessPolicy policy) {
    final employees = ref.watch(hrEmployeesProvider);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _sectionTitle(
        _t('سجلات الموظفين', 'Employee records'),
        subtitle: _t('الموظف حساب Member موجود بالفعل وتم تسجيله داخل HR. لا يتم إنشاء حساب دخول ثانٍ.', 'An HR employee is an existing Member login enrolled in HR. No duplicate login is created.'),
      ),
      if (policy.allows(CodexPermission.manageHrEmployees))
        Card(child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(_t('إضافة حساب Member إلى HR', 'Enroll an existing Member in HR')),
            const SizedBox(height: 8),
            TextField(controller: _enrollUid, decoration: InputDecoration(labelText: _t('معرّف حساب CODEX (UID)', 'CODEX account UID'), border: const OutlineInputBorder())),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _busy ? null : () => _run(() async {
                if (_enrollUid.text.trim().isEmpty) throw ArgumentError(_t('أدخل UID الحساب أولًا.', 'Enter the account UID first.'));
                await ref.read(hrActionsProvider).enrollEmployee(_enrollUid.text);
                _enrollUid.clear();
                _notice(_t('تم تسجيل الموظف داخل HR.', 'Employee enrolled in HR.'));
              }),
              child: Text(_t('تسجيل الموظف', 'Enroll employee')),
            ),
          ]),
        )),
      employees.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _errorState(error),
        data: (items) => items.isEmpty
            ? Padding(padding: const EdgeInsets.all(20), child: Center(child: Text(_t('لا يوجد موظفون مسجلون في HR بعد.', 'No HR employees enrolled yet.'))))
            : Column(children: [
                for (final employee in items)
                  Card(child: ListTile(
                    leading: CircleAvatar(child: Text(employee.fullName.isEmpty ? '?' : employee.fullName.substring(0, 1))),
                    title: Text(employee.fullName),
                    subtitle: Text([
                      if (employee.jobTitle?.isNotEmpty == true) employee.jobTitle!,
                      if (employee.department?.isNotEmpty == true) employee.department!,
                      employee.uid,
                    ].join(' • ')),
                    trailing: policy.allows(CodexPermission.manageHrEmployees)
                        ? IconButton(
                            tooltip: _t('أرشفة الموظف', 'Archive employee'),
                            onPressed: _busy ? null : () => _archiveEmployee(employee),
                            icon: const Icon(Icons.archive_outlined),
                          )
                        : null,
                  )),
              ]),
      ),
    ]);
  }

  Future<void> _archiveEmployee(HrEmployee employee) async {
    final reason = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_t('أرشفة الموظف', 'Archive employee')),
        content: TextField(controller: reason, minLines: 2, maxLines: 4, decoration: InputDecoration(labelText: _t('سبب الأرشفة (إلزامي)', 'Archive reason (required)'))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(_t('إلغاء', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(context, reason.text.trim()), child: Text(_t('أرشفة', 'Archive'))),
        ],
      ),
    );
    reason.dispose();
    if (value == null || value.isEmpty) return;
    await _run(() async {
      await ref.read(hrActionsProvider).archiveEmployee(employeeUid: employee.uid, reason: value);
      _notice(_t('تمت أرشفة الموظف مع الاحتفاظ بسجلاته.', 'Employee archived; historical records were retained.'));
    });
  }

  Widget _attendanceTab(AccessPolicy policy) {
    final attendance = ref.watch(hrAttendanceProvider);
    final summaries = ref.watch(hrAttendanceWorkdaySummariesProvider);
    final periods = ref.watch(hrAttendancePeriodsProvider);
    final employees = ref.watch(hrEmployeesProvider);
    final employeeStatus = ref.watch(hrMyEmployeeStatusProvider);
    final isMember = policy.role == CodexRole.member;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _sectionTitle(
        _t('سجل الحضور', 'Attendance history'),
        subtitle: _t('التوقيت من قاعدة البيانات ويُعرض بتوقيت القاهرة. لا يتم جمع الموقع ولا حفظ أي حدث أثناء انقطاع الإنترنت.', 'Timestamps come from the database and display in Cairo time. No location is collected and offline events are never queued.'),
      ),
      summaries.when(
        loading: () => const LinearProgressIndicator(),
        error: (error, _) => _errorState(error),
        data: (items) => items.isEmpty
            ? const SizedBox.shrink()
            : Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(_t('ملخص ساعات العمل', 'Workday totals'), style: Theme.of(context).textTheme.titleMedium),
                    for (final item in items)
                      ListTile(
                        dense: true,
                        title: Text(
                          (isMember ? '' : _employeeLabel(item.employeeUid, employees) + ' • ') +
                          item.workDate.isoDate,
                        ),
                        subtitle: Text(item.requiredMinutes == null
                            ? _t('يوم راحة • المسجل: ', 'Rest day • recorded: ') + _durationLabel(item.workedSeconds)
                            : _t('المسجل: ', 'Worked: ') + _durationLabel(item.workedSeconds) +
                                ' / ' + _t('المطلوب: ', 'Target: ') +
                                _durationLabel(item.requiredSeconds)),
                        trailing: item.requiredMinutes == null
                            ? Text(_t('راحة', 'Rest day'))
                            : item.deficitSeconds > 0
                                ? Text(_t('ناقص ', 'Short ') + _durationLabel(item.deficitSeconds))
                                : item.overtimeSeconds > 0
                                    ? Text(_t('زيادة ', 'Extra ') + _durationLabel(item.overtimeSeconds))
                                    : Text(_t('مكتمل', 'Met')),
                      ),
                  ]),
                ),
              ),
      ),
      if (!isMember)
        periods.when(
          loading: () => const LinearProgressIndicator(),
          error: (error, _) => _errorState(error),
          data: (items) {
            final open = items.where((item) => item.isOpen).toList();
            if (open.isEmpty) return const SizedBox.shrink();
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(_t('فترات حضور مفتوحة', 'Open attendance periods'), style: Theme.of(context).textTheme.titleMedium),
                  for (final period in open)
                    ListTile(
                      leading: Icon(period.needsManagementReview ? Icons.warning_amber_rounded : Icons.timelapse),
                      title: Text(_employeeLabel(period.employeeUid, employees)),
                      subtitle: Text(period.employeeUid + ' • ' + (period.checkInCairoDisplayTime ?? period.checkInAtUtc.toIso8601String())),
                      trailing: period.needsManagementReview
                          ? Text(_t('تجاوزت 12 ساعة • مراجعة مطلوبة', '12h elapsed • review required'))
                          : Text(_t('مفتوحة', 'Open')),
                    ),
                ]),
              ),
            );
          },
        ),
      attendance.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _errorState(error),
        data: (events) {
          final last = events.isEmpty ? null : events.last;
          final next = last?.eventType == AttendanceEventType.checkIn ? AttendanceEventType.checkOut : AttendanceEventType.checkIn;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (isMember && policy.allows(CodexPermission.recordOwnHrAttendance))
              employeeStatus.when(
                loading: () => const LinearProgressIndicator(),
                error: (error, _) => _errorState(error),
                data: (eligible) => eligible
                    ? Card(child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Text(next == AttendanceEventType.checkIn ? _t('تسجيل حضور', 'Check in') : _t('تسجيل انصراف', 'Check out'), style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: 8),
                          FilledButton.icon(
                            onPressed: _busy ? null : () => _run(() async {
                              await ref.read(hrActionsProvider).recordAttendance(next);
                              _notice(_t('تم تسجيل الحدث من وقت قاعدة البيانات.', 'Attendance event recorded using database time.'));
                            }),
                            icon: Icon(next == AttendanceEventType.checkIn ? Icons.login : Icons.logout),
                            label: Text(next == AttendanceEventType.checkIn ? _t('أنا وصلت', 'Check in now') : _t('أنا انصرفت', 'Check out now')),
                          ),
                          Text(_t('إذا لم تتصل الخدمة، لن يتم تسجيل الحدث. أعد المحاولة بعد عودة الاتصال.', 'If the service is unreachable, the event is not recorded. Retry after connectivity returns.'), style: Theme.of(context).textTheme.bodySmall),
                        ]),
                      ))
                    : Card(child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(_t('هذا الحساب غير مسجل كموظف HR نشط. تواصل مع Owner إذا كان يجب إضافتك.', 'This account is not enrolled as an active HR employee. Contact the Owner if you should be added.')),
                      )),
              ),
            if (events.isEmpty)
              Padding(padding: const EdgeInsets.all(20), child: Center(child: Text(_t('لا توجد أحداث حضور مسجلة.', 'No attendance events recorded.')))),
            for (final event in events.reversed)
              Card(child: ListTile(
                leading: Icon(event.eventType == AttendanceEventType.checkIn ? Icons.login : Icons.logout),
                title: Text(event.eventType == AttendanceEventType.checkIn ? _t('حضور', 'Check in') : _t('انصراف', 'Check out')),
                subtitle: Text(
                  (event.cairoDisplayTime ?? event.occurredAtUtc.toIso8601String()) +
                  (isMember ? '' : ' • ' + _employeeLabel(event.employeeUid, employees)),
                ),
                trailing: isMember && policy.allows(CodexPermission.requestAttendanceCorrection)
                    ? TextButton(onPressed: () => _requestCorrection(event), child: Text(_t('طلب تصحيح', 'Request correction')))
                    : null,
              )),
          ]);
        },
      ),
    ]);
  }

  Future<void> _requestCorrection(AttendanceEvent event) async {
    final eventType = ValueNotifier<AttendanceEventType>(event.eventType);
    final timestamp = TextEditingController(text: event.occurredAtUtc.toIso8601String());
    final reason = TextEditingController();
    final command = await showDialog<AttendanceCorrectionCommand>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_t('طلب تصحيح الحضور', 'Request attendance correction')),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          ValueListenableBuilder<AttendanceEventType>(
            valueListenable: eventType,
            builder: (context, value, _) => DropdownButtonFormField<AttendanceEventType>(
              value: value,
              items: [
                DropdownMenuItem(value: AttendanceEventType.checkIn, child: Text(_t('حضور', 'Check in'))),
                DropdownMenuItem(value: AttendanceEventType.checkOut, child: Text(_t('انصراف', 'Check out'))),
              ],
              onChanged: (value) { if (value != null) eventType.value = value; },
            ),
          ),
          TextField(controller: timestamp, decoration: InputDecoration(labelText: _t('الوقت الصحيح بصيغة UTC وينتهي بـ Z', 'Correct UTC time ending in Z'), helperText: '2026-11-28T09:30:00Z')),
          TextField(controller: reason, minLines: 2, maxLines: 3, decoration: InputDecoration(labelText: _t('السبب (إلزامي)', 'Reason (required)'))),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(_t('إلغاء', 'Cancel'))),
          FilledButton(
            onPressed: () {
              final parsed = DateTime.tryParse(timestamp.text.trim());
              if (parsed == null || !parsed.isUtc || reason.text.trim().isEmpty) return;
              Navigator.pop(context, AttendanceCorrectionCommand(
                attendanceEventId: event.id,
                requestedEventType: eventType.value,
                requestedOccurredAtUtc: parsed,
                reason: reason.text,
              ));
            },
            child: Text(_t('إرسال الطلب', 'Submit request')),
          ),
        ],
      ),
    );
    eventType.dispose();
    timestamp.dispose();
    reason.dispose();
    if (command == null) return;
    await _run(() async {
      await ref.read(hrActionsProvider).submitAttendanceCorrection(command);
      _notice(_t('تم استلام الطلب. لن يظهر لك وضع الطلب أو تفاصيل مراجعته.', 'Request received. Its status and review details will not be shown to you.'));
    });
  }

  Widget _leaveTab(AccessPolicy policy) {
    final history = ref.watch(hrLeaveHistoryProvider);
    final types = ref.watch(hrLeaveTypesProvider);
    final employees = ref.watch(hrEmployeesProvider);
    final employeeStatus = ref.watch(hrMyEmployeeStatusProvider);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _sectionTitle(
        _t('طلبات وسجل الإجازات', 'Leave requests and history'),
        subtitle: _t('كل الإجازات غير مدفوعة. لا يوجد رصيد سنوي، ولا يمكن للموظف إلغاء طلب بعد إرساله. الموافقة للـ Owner فقط.', 'All leave is unpaid. There is no annual balance, employees cannot cancel submitted requests, and only the Owner can approve.'),
      ),
      if (policy.role == CodexRole.member && policy.allows(CodexPermission.requestHrLeave))
        employeeStatus.when(
          loading: () => const LinearProgressIndicator(),
          error: (error, _) => _errorState(error),
          data: (eligible) => !eligible
              ? Text(_t('هذا الحساب غير مسجل كموظف HR نشط.', 'This account is not enrolled as an active HR employee.'))
              : types.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (error, _) => _errorState(error),
                  data: (items) => FilledButton.icon(
                    onPressed: items.isEmpty || _busy ? null : () => _createLeaveRequest(items),
                    icon: const Icon(Icons.add),
                    label: Text(_t('طلب إجازة', 'Request leave')),
                  ),
                ),
        ),
      if (policy.allows(CodexPermission.manageHrLeaveTypes)) ...[
        OutlinedButton.icon(onPressed: _busy ? null : _createLeaveType, icon: const Icon(Icons.add_circle_outline), label: Text(_t('إضافة نوع إجازة', 'Add leave type'))),
        types.when(
          loading: () => const LinearProgressIndicator(),
          error: (error, _) => _errorState(error),
          data: (items) => Column(children: [
            for (final item in items)
              Card(child: SwitchListTile(
                title: Text(item.name),
                subtitle: Text(item.description ?? _t('بدون وصف', 'No description')),
                value: item.isActive,
                onChanged: _busy ? null : (active) => _run(() async {
                  await ref.read(hrActionsProvider).saveLeaveType(
                    leaveTypeId: item.id,
                    name: item.name,
                    description: item.description,
                    isActive: active,
                  );
                }),
              )),
          ]),
        ),
      ],
      const SizedBox(height: 8),
      history.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _errorState(error),
        data: (items) => items.isEmpty
            ? Padding(padding: const EdgeInsets.all(20), child: Center(child: Text(_t('لا توجد طلبات إجازة.', 'No leave requests.'))))
            : Column(children: [
                for (final request in items)
                  Card(child: ListTile(
                    leading: const Icon(Icons.event_note_outlined),
                    title: Text(request.leaveTypeNameSnapshot + ' • ' + _employeeLabel(request.employeeUid, employees)),
                    subtitle: Text(
                      request.period.startDate.isoDate + ' – ' + request.period.endDate.isoDate + '\n' +
                      request.reason +
                      (request.reviewReason == null ? '' : '\n' + _t('سبب القرار: ', 'Decision reason: ') + request.reviewReason!),
                    ),
                    isThreeLine: true,
                    trailing: policy.allows(CodexPermission.reviewHrLeaveRequests) && request.decision == LeaveRequestDecision.pending
                        ? PopupMenuButton<LeaveRequestDecision>(
                            onSelected: (decision) => _reviewLeave(request, decision),
                            itemBuilder: (context) => [
                              PopupMenuItem(value: LeaveRequestDecision.approved, child: Text(_t('موافقة', 'Approve'))),
                              PopupMenuItem(value: LeaveRequestDecision.rejected, child: Text(_t('رفض', 'Reject'))),
                            ],
                          )
                        : Text(switch (request.decision) {
                            LeaveRequestDecision.pending => _t('قيد المراجعة', 'Pending'),
                            LeaveRequestDecision.approved => _t('موافق عليها', 'Approved'),
                            LeaveRequestDecision.rejected => _t('مرفوضة', 'Rejected'),
                          }),
                  )),
              ]),
      ),
    ]);
  }

  Future<void> _createLeaveRequest(List<LeaveType> types) async {
    final reason = TextEditingController();
    final start = TextEditingController();
    final end = TextEditingController();
    final startMinute = TextEditingController(text: '540');
    final endMinute = TextEditingController(text: '600');
    final typeId = ValueNotifier<String>(types.first.id);
    final kind = ValueNotifier<LeavePeriodKind>(LeavePeriodKind.fullDays);
    final command = await showDialog<LeaveRequestCommand>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_t('طلب إجازة جديد', 'New leave request')),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          ValueListenableBuilder<String>(
            valueListenable: typeId,
            builder: (context, value, _) => DropdownButtonFormField<String>(
              value: value,
              items: [for (final item in types) DropdownMenuItem(value: item.id, child: Text(item.name))],
              onChanged: (value) { if (value != null) typeId.value = value; },
              decoration: InputDecoration(labelText: _t('نوع الإجازة', 'Leave type')),
            ),
          ),
          ValueListenableBuilder<LeavePeriodKind>(
            valueListenable: kind,
            builder: (context, value, _) => DropdownButtonFormField<LeavePeriodKind>(
              value: value,
              items: [
                DropdownMenuItem(value: LeavePeriodKind.fullDays, child: Text(_t('أيام كاملة', 'Full days'))),
                DropdownMenuItem(value: LeavePeriodKind.hourly, child: Text(_t('بالساعات', 'Hourly'))),
              ],
              onChanged: (value) { if (value != null) kind.value = value; },
              decoration: InputDecoration(labelText: _t('نوع المدة', 'Period type')),
            ),
          ),
          TextField(controller: start, decoration: InputDecoration(labelText: _t('تاريخ البداية YYYY-MM-DD', 'Start date YYYY-MM-DD'))),
          TextField(controller: end, decoration: InputDecoration(labelText: _t('تاريخ النهاية YYYY-MM-DD', 'End date YYYY-MM-DD'))),
          ValueListenableBuilder<LeavePeriodKind>(
            valueListenable: kind,
            builder: (context, value, _) => value == LeavePeriodKind.hourly
                ? Row(children: [
                    Expanded(child: TextField(controller: startMinute, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: _t('دقيقة البداية', 'Start minute')))),
                    const SizedBox(width: 8),
                    Expanded(child: TextField(controller: endMinute, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: _t('دقيقة النهاية', 'End minute')))),
                  ])
                : const SizedBox.shrink(),
          ),
          TextField(controller: reason, minLines: 2, maxLines: 3, decoration: InputDecoration(labelText: _t('السبب (إلزامي)', 'Reason (required)'))),
          Text(_t('540 تعني 09:00، و1440 تعني منتصف الليل في نهاية اليوم.', '540 means 09:00 and 1440 means midnight at the end of the date.'), style: Theme.of(context).textTheme.bodySmall),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(_t('إلغاء', 'Cancel'))),
          FilledButton(
            onPressed: () {
              try {
                final startDate = CalendarDate.parse(start.text.trim());
                final endDate = CalendarDate.parse(end.text.trim());
                if (kind.value == LeavePeriodKind.hourly && startDate != endDate) {
                  throw ArgumentError('Hourly leave must stay within one Cairo calendar date.');
                }
                final period = kind.value == LeavePeriodKind.fullDays
                    ? LeaveRequestPeriod.fullDays(dateRange: LeaveDateRange(start: startDate, end: endDate))
                    : LeaveRequestPeriod.hourly(date: startDate, startMinuteOfDay: int.parse(startMinute.text.trim()), endMinuteOfDay: int.parse(endMinute.text.trim()));
                Navigator.pop(context, LeaveRequestCommand(leaveTypeId: typeId.value, period: period, reason: reason.text));
              } catch (_) {
                _notice(_t('راجع التواريخ والأوقات والسبب.', 'Check dates, times, and reason.'));
              }
            },
            child: Text(_t('إرسال الطلب', 'Submit request')),
          ),
        ],
      ),
    );
    reason.dispose();
    start.dispose();
    end.dispose();
    startMinute.dispose();
    endMinute.dispose();
    typeId.dispose();
    kind.dispose();
    if (command == null) return;
    await _run(() async {
      await ref.read(hrActionsProvider).submitLeaveRequest(command);
      _notice(_t('تم إرسال طلب الإجازة.', 'Leave request submitted.'));
    });
  }

  Future<void> _createLeaveType() async {
    final name = TextEditingController();
    final description = TextEditingController();
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_t('إضافة نوع إجازة', 'Add leave type')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, decoration: InputDecoration(labelText: _t('اسم النوع', 'Leave type name'))),
          TextField(controller: description, decoration: InputDecoration(labelText: _t('الوصف (اختياري)', 'Description (optional)'))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(_t('إلغاء', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(_t('حفظ', 'Save'))),
        ],
      ),
    );
    if (result == true) {
      await _run(() async {
        await ref.read(hrActionsProvider).saveLeaveType(name: name.text, description: description.text, isActive: true);
        _notice(_t('تم حفظ نوع الإجازة.', 'Leave type saved.'));
      });
    }
    name.dispose();
    description.dispose();
  }

  Future<void> _reviewLeave(LeaveRequestRecord request, LeaveRequestDecision decision) async {
    final reason = TextEditingController();
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(decision == LeaveRequestDecision.approved ? _t('الموافقة على الإجازة', 'Approve leave') : _t('رفض الإجازة', 'Reject leave')),
        content: TextField(controller: reason, minLines: 2, maxLines: 4, decoration: InputDecoration(labelText: _t('سبب القرار (إلزامي)', 'Decision reason (required)'))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(_t('إلغاء', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(_t('تأكيد', 'Confirm'))),
        ],
      ),
    );
    if (accepted == true && reason.text.trim().isNotEmpty) {
      await _run(() async {
        await ref.read(hrActionsProvider).reviewLeaveRequest(LeaveRequestReview(requestId: request.id, decision: decision, reason: reason.text));
        _notice(_t('تم تسجيل قرار الإجازة.', 'Leave decision recorded.'));
      });
    }
    reason.dispose();
  }

  Widget _schedulesTab(AccessPolicy policy) {
    if (policy.role == CodexRole.member) {
      final schedule = ref.watch(hrScheduleProvider);
      final employeeStatus = ref.watch(hrMyEmployeeStatusProvider);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _sectionTitle(_t('هدف ساعات العمل الأسبوعي', 'Weekly work targets')),
        employeeStatus.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => _errorState(error),
          data: (eligible) => !eligible
              ? Text(_t('هذا الحساب غير مسجل كموظف HR نشط.', 'This account is not enrolled as an active HR employee.'))
              : schedule.when(
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (error, _) => _errorState(error),
                  data: (value) => value == null
                      ? Text(_t('لم يحدد Owner جدول ساعات العمل لحسابك بعد.', 'The Owner has not configured your work targets yet.'))
                      : _scheduleCard(value),
                ),
        ),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _sectionTitle(_t('جدول ساعات العمل', 'Work target schedule'), subtitle: _t('أدخل UID الموظف لعرض الجدول. التعديل للـ Owner فقط، ويسمح بتغيير هدف اليوم نفسه.', 'Enter the employee UID to view the schedule. Only the Owner can edit, including same-day changes.')),
      TextField(controller: _scheduleEmployeeUid, decoration: InputDecoration(labelText: _t('UID الموظف', 'Employee UID'))),
      const SizedBox(height: 8),
      OutlinedButton(
        onPressed: _busy ? null : () => _run(() async {
          final schedule = await ref.read(hrRepositoryProvider).getWorkSchedule(employeeUid: _scheduleEmployeeUid.text.trim());
          _loadedSchedule = schedule;
          if (schedule == null) {
            _scheduleEffectiveDate.clear();
            for (final controller in _weekdayMinutes.values) { controller.clear(); }
            _notice(_t('لا يوجد جدول حالي لهذا الموظف.', 'No current schedule for this employee.'));
          } else {
            _scheduleEffectiveDate.text = schedule.effectiveFrom.isoDate;
            for (final day in WorkWeekday.values) {
              _weekdayMinutes[day]!.text = schedule.requiredMinutesByWeekday[day]?.toString() ?? '';
            }
          }
          if (mounted) setState(() {});
        }),
        child: Text(_t('تحميل الجدول', 'Load schedule')),
      ),
      if (_loadedSchedule != null || policy.allows(CodexPermission.manageHrSchedules)) ...[
        const SizedBox(height: 12),
        TextField(controller: _scheduleEffectiveDate, readOnly: !policy.allows(CodexPermission.manageHrSchedules), decoration: InputDecoration(labelText: _t('تاريخ السريان YYYY-MM-DD', 'Effective date YYYY-MM-DD'))),
        for (final day in WorkWeekday.values)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: TextField(
              controller: _weekdayMinutes[day],
              readOnly: !policy.allows(CodexPermission.manageHrSchedules),
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: _weekdayName(day) + ' • ' + _t('الدقائق المطلوبة (فارغ = راحة)', 'Required minutes (blank = rest day)'),
                border: const OutlineInputBorder(),
              ),
            ),
          ),
        if (policy.allows(CodexPermission.manageHrSchedules))
          FilledButton(
            onPressed: _busy ? null : () => _run(() async {
              final minutes = <WorkWeekday, int?>{};
              for (final day in WorkWeekday.values) {
                final raw = _weekdayMinutes[day]!.text.trim();
                final value = raw.isEmpty ? null : int.parse(raw);
                if (value != null && (value < 1 || value > 1440)) {
                  throw ArgumentError(_t('القيمة يجب أن تكون من 1 إلى 1440 دقيقة.', 'Each target must be between 1 and 1440 minutes.'));
                }
                minutes[day] = value;
              }
              await ref.read(hrActionsProvider).saveWorkSchedule(
                employeeUid: _scheduleEmployeeUid.text.trim(),
                effectiveFrom: CalendarDate.parse(_scheduleEffectiveDate.text.trim()),
                requiredMinutesByWeekday: minutes,
              );
              _notice(_t('تم حفظ نسخة جدول العمل.', 'Work schedule version saved.'));
            }),
            child: Text(_t('حفظ نسخة الجدول', 'Save schedule version')),
          ),
      ],
    ]);
  }

  Widget _scheduleCard(EmployeeWorkSchedule schedule) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(_t('ساري من: ', 'Effective from: ') + schedule.effectiveFrom.isoDate),
        for (final day in WorkWeekday.values)
          ListTile(
            dense: true,
            title: Text(_weekdayName(day)),
            trailing: Text(schedule.requiredMinutesByWeekday[day] == null
                ? _t('راحة', 'Rest day')
                : schedule.requiredMinutesByWeekday[day].toString() + ' ' + _t('دقيقة', 'minutes')),
          ),
      ]),
    ),
  );

  String _weekdayName(WorkWeekday day) => switch (day) {
    WorkWeekday.monday => _t('الاثنين', 'Monday'),
    WorkWeekday.tuesday => _t('الثلاثاء', 'Tuesday'),
    WorkWeekday.wednesday => _t('الأربعاء', 'Wednesday'),
    WorkWeekday.thursday => _t('الخميس', 'Thursday'),
    WorkWeekday.friday => _t('الجمعة', 'Friday'),
    WorkWeekday.saturday => _t('السبت', 'Saturday'),
    WorkWeekday.sunday => _t('الأحد', 'Sunday'),
  };

  Widget _assignmentsTab() {
    final assignments = ref.watch(hrAdminAssignmentsProvider);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _sectionTitle(_t('تعيينات Admin', 'Admin assignments'), subtitle: _t('يمكن إسناد الموظف لأكثر من Admin. كل Admin يرى الموظفين المسندين إليه فقط.', 'An employee may be assigned to multiple Admins. Each Admin sees only their assigned employees.')),
      Card(child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(children: [
          TextField(controller: _adminUid, decoration: InputDecoration(labelText: _t('UID حساب Admin', 'Admin account UID'))),
          TextField(controller: _assignmentEmployeeUid, decoration: InputDecoration(labelText: _t('UID الموظف', 'Employee UID'))),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _busy ? null : () => _run(() async {
              await ref.read(hrActionsProvider).assignEmployeeToAdmin(adminUid: _adminUid.text, employeeUid: _assignmentEmployeeUid.text);
              _notice(_t('تم حفظ التعيين.', 'Assignment saved.'));
            }),
            child: Text(_t('تعيين الموظف', 'Assign employee')),
          ),
        ]),
      )),
      assignments.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _errorState(error),
        data: (items) => Column(children: [
          for (final item in items)
            Card(child: ListTile(
              title: Text(item.employeeUid),
              subtitle: Text(_t('المسؤول: ', 'Admin: ') + item.adminUid + ' • ' + item.assignedAtUtc.toIso8601String()),
              trailing: item.isActive
                  ? IconButton(
                      tooltip: _t('إلغاء التعيين', 'Revoke assignment'),
                      onPressed: _busy ? null : () => _run(() async {
                        await ref.read(hrActionsProvider).revokeAdminEmployeeAssignment(item.id);
                      }),
                      icon: const Icon(Icons.link_off),
                    )
                  : Text(_t('منتهي', 'Revoked')),
            )),
        ]),
      ),
    ]);
  }

  Widget _correctionsTab() {
    final queue = ref.watch(hrAttendanceCorrectionQueueProvider);
    final employees = ref.watch(hrEmployeesProvider);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _sectionTitle(_t('طلبات تصحيح الحضور', 'Attendance correction requests'),
        subtitle: _t('إذا كان التصحيح سيكسر ترتيب الحضور والانصراف، اختر «طلب تصحيح جديد». سيُغلق الطلب الحالي دون تغيير الحدث الأصلي، ويمكن للموظف إرسال طلب منفصل.', 'If a correction breaks event order, choose “Request a corrected submission”. The current request closes without changing the original event, and the employee can submit a separate request.')),
      queue.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _errorState(error),
        data: (items) => items.isEmpty
            ? Padding(padding: const EdgeInsets.all(20), child: Center(child: Text(_t('لا توجد طلبات معلقة.', 'No pending requests.'))))
            : Column(children: [
                for (final request in items)
                  Card(child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Text(_employeeLabel(request.employeeUid, employees), style: Theme.of(context).textTheme.titleMedium),
                      Text(request.employeeUid, style: Theme.of(context).textTheme.bodySmall),
                      Text(request.requestedEventType.name + ' • ' + (request.requestedCairoDisplayTime ?? request.requestedOccurredAtUtc.toIso8601String())),
                      Text(request.reason),
                      const SizedBox(height: 8),
                      Wrap(spacing: 8, children: [
                        OutlinedButton(onPressed: _busy ? null : () => _reviewCorrection(request, AttendanceCorrectionDecision.rejected), child: Text(_t('رفض', 'Reject'))),
                        OutlinedButton(onPressed: _busy ? null : () => _reviewCorrection(request, AttendanceCorrectionDecision.revisionRequested), child: Text(_t('طلب تصحيح جديد', 'Request a corrected submission'))),
                        FilledButton(onPressed: _busy ? null : () => _reviewCorrection(request, AttendanceCorrectionDecision.approved), child: Text(_t('اعتماد التصحيح', 'Approve correction'))),
                      ]),
                    ]),
                  )),
              ]),
      ),
    ]);
  }

  Future<void> _reviewCorrection(AttendanceCorrectionRequest request, AttendanceCorrectionDecision decision) async {
    final reason = TextEditingController();
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(switch (decision) {
          AttendanceCorrectionDecision.approved => _t('اعتماد التصحيح', 'Approve correction'),
          AttendanceCorrectionDecision.rejected => _t('رفض الطلب', 'Reject request'),
          AttendanceCorrectionDecision.revisionRequested => _t('طلب تصحيح جديد', 'Request a corrected submission'),
          AttendanceCorrectionDecision.pending => _t('مراجعة التصحيح', 'Review correction'),
        }),
        content: TextField(controller: reason, minLines: 2, maxLines: 4, decoration: InputDecoration(labelText: _t('سبب القرار (إلزامي)', 'Decision reason (required)'))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(_t('إلغاء', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(_t('تأكيد', 'Confirm'))),
        ],
      ),
    );
    if (accepted == true && reason.text.trim().isNotEmpty) {
      await _run(() async {
        await ref.read(hrActionsProvider).reviewAttendanceCorrection(AttendanceCorrectionReview(requestId: request.id, decision: decision, reason: reason.text));
        _notice(_t('تم تسجيل قرار التصحيح.', 'Correction decision recorded.'));
      });
    }
    reason.dispose();
  }
}
