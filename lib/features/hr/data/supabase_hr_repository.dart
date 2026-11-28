import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/hr_records.dart';
import 'hr_repository.dart';

/// Supabase-backed HR persistence boundary.
///
/// All writes use narrowly scoped trusted RPCs. Read queries rely on RLS and
/// never widen employee visibility based on a client-supplied role or UID.
class SupabaseHrRepository implements HrRepository {
  SupabaseHrRepository(this._client);

  final SupabaseClient _client;

  Map<String, dynamic> _map(Object? value) {
    if (value is Map) return Map<String, dynamic>.from(value);
    if (value is List && value.length == 1 && value.first is Map) {
      return Map<String, dynamic>.from(value.first as Map);
    }
    throw const FormatException('Unexpected HR response payload.');
  }

  List<Map<String, dynamic>> _rows(Object? value) {
    if (value is! List) {
      throw const FormatException('Expected an HR row list.');
    }
    return value.map(_map).toList(growable: false);
  }

  String _string(Map<String, dynamic> row, String key) {
    final value = row[key];
    if (value == null) throw FormatException('Missing HR field: $key');
    return value.toString();
  }

  int _int(Map<String, dynamic> row, String key) {
    final value = row[key];
    if (value is int) return value;
    if (value is num) return value.toInt();
    throw FormatException('Missing or invalid HR integer field: $key');
  }

  int? _nullableInt(Map<String, dynamic> row, String key) {
    final value = row[key];
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    throw FormatException('Invalid HR integer field: $key');
  }

  CalendarDate _calendarDate(Map<String, dynamic> row, String key) =>
      CalendarDate.parse(_string(row, key).substring(0, 10));

  DateTime _utcDateTime(Map<String, dynamic> row, String key) =>
      DateTime.parse(_string(row, key)).toUtc();

  String _eventTypeValue(AttendanceEventType value) => switch (value) {
        AttendanceEventType.checkIn => 'check_in',
        AttendanceEventType.checkOut => 'check_out',
      };

  AttendanceEventType _eventType(String value) => switch (value) {
        'check_in' => AttendanceEventType.checkIn,
        'check_out' => AttendanceEventType.checkOut,
        _ => throw FormatException('Unknown HR attendance event type: $value'),
      };

  AttendancePeriod _attendancePeriod(Map<String, dynamic> row) =>
      AttendancePeriod(
        checkInEventId: _string(row, 'check_in_event_id'),
        employeeUid: _string(row, 'employee_uid'),
        checkInAtUtc: _utcDateTime(row, 'check_in_at'),
        checkOutEventId: row['check_out_event_id']?.toString(),
        checkOutAtUtc: row['check_out_at'] == null
            ? null
            : _utcDateTime(row, 'check_out_at'),
        workedSeconds: _nullableInt(row, 'worked_seconds'),
        isOpen: row['is_open'] == true,
        needsManagementReview: row['needs_management_review'] == true,
      );

  AttendanceEvent _attendanceEvent(Map<String, dynamic> row) =>
      AttendanceEvent(
        id: _string(row, 'id'),
        employeeUid: _string(row, 'employee_uid'),
        eventType: _eventType(_string(row, 'event_type')),
        occurredAtUtc: _utcDateTime(row, 'occurred_at'),
        cairoDisplayTime: row['cairo_display_time']?.toString(),
      );

  LeaveRequestDecision _leaveDecision(String value) => switch (value) {
        'pending' => LeaveRequestDecision.pending,
        'approved' => LeaveRequestDecision.approved,
        'rejected' => LeaveRequestDecision.rejected,
        _ => throw FormatException('Unknown HR leave decision: $value'),
      };

  Map<String, dynamic>? _maybeMap(Object? value) {
    if (value == null) return null;
    if (value is List && value.isEmpty) return null;
    return _map(value);
  }

  HrEmployee _employee(Map<String, dynamic> row) => HrEmployee(
        uid: _string(row, 'firebase_uid'),
        fullName: _string(row, 'full_name'),
        email: row['email']?.toString(),
        jobTitle: row['job_title']?.toString(),
        department: row['department']?.toString(),
        isActive: row['is_active'] == true,
      );

  HrAdminEmployeeAssignment _assignment(Map<String, dynamic> row) =>
      HrAdminEmployeeAssignment(
        id: _string(row, 'id'),
        adminUid: _string(row, 'admin_uid'),
        employeeUid: _string(row, 'employee_uid'),
        assignedAtUtc: _utcDateTime(row, 'assigned_at'),
        revokedAtUtc: row['revoked_at'] == null
            ? null
            : _utcDateTime(row, 'revoked_at'),
      );

  AttendanceCorrectionRequest _correctionRequest(
    Map<String, dynamic> row,
  ) =>
      AttendanceCorrectionRequest(
        id: _string(row, 'id'),
        employeeUid: _string(row, 'employee_uid'),
        attendanceEventId: _string(row, 'attendance_event_id'),
        requestedEventType: _eventType(_string(row, 'requested_event_type')),
        requestedOccurredAtUtc: _utcDateTime(row, 'requested_occurred_at'),
        reason: _string(row, 'reason'),
        submittedAtUtc: _utcDateTime(row, 'submitted_at'),
      );

  EmployeeWorkSchedule _schedule(Map<String, dynamic> row) {
    final raw = row['required_minutes_by_weekday'];
    if (raw is! Map) {
      throw const FormatException('Missing HR weekday schedule map.');
    }
    final values = <WorkWeekday, int?>{};
    for (final weekday in WorkWeekday.values) {
      final value = raw[weekday.name];
      if (value == null) {
        values[weekday] = null;
      } else if (value is int) {
        values[weekday] = value;
      } else if (value is num) {
        values[weekday] = value.toInt();
      } else {
        throw FormatException('Invalid HR schedule value for ${weekday.name}.');
      }
    }
    return EmployeeWorkSchedule(
      employeeUid: _string(row, 'employee_uid'),
      effectiveFrom: _calendarDate(row, 'effective_from'),
      requiredMinutesByWeekday: values,
    );
  }

  AttendanceWorkdaySummary _summary(Map<String, dynamic> row) =>
      AttendanceWorkdaySummary(
        employeeUid: _string(row, 'employee_uid'),
        workDate: _calendarDate(row, 'work_date'),
        requiredMinutes: _nullableInt(row, 'required_minutes'),
        workedSeconds: _int(row, 'worked_seconds'),
      );

  LeaveType _leaveType(Map<String, dynamic> row) => LeaveType(
        id: _string(row, 'id'),
        name: _string(row, 'name'),
        description: row['description']?.toString(),
        isActive: row['is_active'] == true,
        createdByUid: _string(row, 'created_by_uid'),
      );

  LeaveRequestPeriod _leavePeriod(Map<String, dynamic> row) {
    final start = _calendarDate(row, 'start_date');
    final end = _calendarDate(row, 'end_date');
    if (_string(row, 'period_kind') == 'full_days') {
      return LeaveRequestPeriod.fullDays(
        dateRange: LeaveDateRange(start: start, end: end),
      );
    }
    if (_string(row, 'period_kind') == 'hourly') {
      return LeaveRequestPeriod.hourly(
        date: start,
        startMinuteOfDay: _int(row, 'start_minute_of_day'),
        endMinuteOfDay: _int(row, 'end_minute_of_day'),
      );
    }
    throw const FormatException('Unknown HR leave period kind.');
  }

  LeaveRequestRecord _leaveRequest(Map<String, dynamic> row) =>
      LeaveRequestRecord(
        id: _string(row, 'id'),
        employeeUid: _string(row, 'employee_uid'),
        leaveTypeId: _string(row, 'leave_type_id'),
        leaveTypeNameSnapshot: _string(row, 'leave_type_name_snapshot'),
        period: _leavePeriod(row),
        reason: _string(row, 'reason'),
        decision: _leaveDecision(_string(row, 'decision')),
        submittedAtUtc: _utcDateTime(row, 'submitted_at'),
      );

  @override
  Future<AttendanceEvent> recordAttendanceEvent(
    AttendanceEventType eventType,
  ) async {
    final result = await _client.rpc(
      'hr_record_attendance_event',
      params: {'p_event_type': _eventTypeValue(eventType)},
    );
    return _attendanceEvent(_map(result));
  }

  @override
  Future<EmployeeWorkSchedule?> getWorkSchedule({String? employeeUid}) async {
    final result = await _client.rpc(
      'hr_get_work_schedule',
      params: {'p_employee_uid': employeeUid},
    );
    final row = _maybeMap(result);
    return row == null ? null : _schedule(row);
  }

  @override
  Future<void> enrollEmployee(String employeeUid) async {
    await _client.rpc(
      'hr_enroll_employee',
      params: {'p_employee_uid': employeeUid.trim()},
    );
  }

  @override
  Future<void> archiveEmployee({
    required String employeeUid,
    required String reason,
  }) async {
    await _client.rpc(
      'hr_archive_employee',
      params: {
        'p_employee_uid': employeeUid.trim(),
        'p_reason': reason.trim(),
      },
    );
  }

  @override
  Future<List<HrEmployee>> getEmployees() async {
    final result = await _client.rpc('hr_get_employees');
    return _rows(result).map(_employee).toList(growable: false);
  }

  @override
  Future<List<HrAdminEmployeeAssignment>> getAdminAssignments({
    String? adminUid,
  }) async {
    dynamic query = _client
        .from('hr_admin_employee_assignments')
        .select('id,admin_uid,employee_uid,assigned_at,revoked_at')
        .order('assigned_at', ascending: false);
    if (adminUid != null) query = query.eq('admin_uid', adminUid.trim());
    final result = await query;
    return _rows(result).map(_assignment).toList(growable: false);
  }

  @override
  Future<HrAdminEmployeeAssignment> assignEmployeeToAdmin({
    required String adminUid,
    required String employeeUid,
  }) async {
    final result = await _client.rpc(
      'hr_assign_employee_to_admin',
      params: {
        'p_admin_uid': adminUid.trim(),
        'p_employee_uid': employeeUid.trim(),
      },
    );
    return _assignment(_map(result));
  }

  @override
  Future<void> revokeAdminEmployeeAssignment(String assignmentId) async {
    await _client.rpc(
      'hr_revoke_admin_employee_assignment',
      params: {'p_assignment_id': assignmentId.trim()},
    );
  }

  @override
  Future<EmployeeWorkSchedule> saveWorkSchedule({
    required String employeeUid,
    required CalendarDate effectiveFrom,
    required Map<WorkWeekday, int?> requiredMinutesByWeekday,
  }) async {
    final payload = <String, int?>{
      for (final weekday in WorkWeekday.values)
        weekday.name: requiredMinutesByWeekday[weekday],
    };
    final result = await _client.rpc(
      'hr_save_work_schedule',
      params: {
        'p_employee_uid': employeeUid.trim(),
        'p_effective_from': effectiveFrom.isoDate,
        'p_required_minutes_by_weekday': payload,
      },
    );
    return _schedule(_map(result));
  }

  @override
  Future<List<AttendanceWorkdaySummary>> getAttendanceWorkdaySummaries({
    String? employeeUid,
    CalendarDate? from,
    CalendarDate? through,
  }) async {
    final result = await _client.rpc(
      'hr_get_attendance_workday_summaries',
      params: {
        'p_employee_uid': employeeUid,
        'p_from': from?.isoDate,
        'p_through': through?.isoDate,
      },
    );
    return _rows(result).map(_summary).toList(growable: false);
  }

  @override
  Future<String> submitAttendanceCorrection(
    AttendanceCorrectionCommand command,
  ) async {
    final result = await _client.rpc(
      'hr_submit_attendance_correction',
      params: {
        'p_attendance_event_id': command.attendanceEventId,
        'p_requested_event_type': _eventTypeValue(command.requestedEventType),
        'p_requested_occurred_at': command.requestedOccurredAtUtc.toIso8601String(),
        'p_reason': command.reason,
      },
    );
    return result.toString();
  }

  @override
  Future<List<AttendanceEvent>> getAttendance({String? employeeUid}) async {
    dynamic query = _client
        .from('hr_attendance_effective_events')
        .select('id,event_order,employee_uid,event_type,occurred_at,cairo_display_time')
        .order('occurred_at')
        .order('event_order');
    if (employeeUid != null) {
      query = query.eq('employee_uid', employeeUid.trim());
    }
    final result = await query;
    return _rows(result).map(_attendanceEvent).toList(growable: false);
  }

  @override
  Future<List<AttendancePeriod>> getAttendancePeriods({
    String? employeeUid,
  }) async {
    dynamic query = _client
        .from('hr_attendance_periods')
        .select(
          'check_in_event_id,employee_uid,check_in_at,check_out_event_id,'
          'check_out_at,worked_seconds,is_open,needs_management_review',
        )
        .order('check_in_at', ascending: false);
    if (employeeUid != null) {
      query = query.eq('employee_uid', employeeUid.trim());
    }
    final result = await query;
    return _rows(result).map(_attendancePeriod).toList(growable: false);
  }

  @override
  Future<List<AttendanceCorrectionRequest>>
      getAttendanceCorrectionRequests() async {
    final result = await _client
        .from('hr_attendance_correction_requests')
        .select(
          'id,employee_uid,attendance_event_id,requested_event_type,'
          'requested_occurred_at,reason,submitted_at',
        )
        .eq('decision', 'pending')
        .order('submitted_at');
    return _rows(result)
        .map(_correctionRequest)
        .toList(growable: false);
  }

  @override
  Future<void> reviewAttendanceCorrection(
    AttendanceCorrectionReview review,
  ) async {
    await _client.rpc(
      'hr_review_attendance_correction',
      params: {
        'p_request_id': review.requestId,
        'p_decision': review.decision.name,
        'p_reason': review.reason,
      },
    );
  }

  @override
  Future<List<LeaveType>> getLeaveTypes({
    bool includeInactive = false,
  }) async {
    dynamic query = _client
        .from('hr_leave_types')
        .select('id,name,description,is_active,created_by_uid')
        .order('name');
    if (!includeInactive) query = query.eq('is_active', true);
    final result = await query;
    return _rows(result).map(_leaveType).toList(growable: false);
  }

  @override
  Future<LeaveType> saveLeaveType({
    String? leaveTypeId,
    required String name,
    String? description,
    required bool isActive,
  }) async {
    final result = await _client.rpc(
      'hr_save_leave_type',
      params: {
        'p_leave_type_id': leaveTypeId,
        'p_name': name.trim(),
        'p_description': description?.trim(),
        'p_is_active': isActive,
      },
    );
    return _leaveType(_map(result));
  }

  @override
  Future<LeaveSubmissionReceipt> submitLeaveRequest(
    LeaveRequestCommand command,
  ) async {
    final period = command.period;
    final result = await _client.rpc(
      'hr_submit_leave_request',
      params: {
        'p_leave_type_id': command.leaveTypeId,
        'p_period_kind': period.kind == LeavePeriodKind.fullDays
            ? 'full_days'
            : 'hourly',
        'p_start_date': period.startDate.isoDate,
        'p_end_date': period.endDate.isoDate,
        'p_start_minute_of_day': period.startMinuteOfDay,
        'p_end_minute_of_day': period.endMinuteOfDay,
        'p_reason': command.reason,
      },
    );
    return LeaveSubmissionReceipt(reference: result.toString());
  }

  @override
  Future<void> reviewLeaveRequest(LeaveRequestReview review) async {
    await _client.rpc(
      'hr_review_leave_request',
      params: {
        'p_request_id': review.requestId,
        'p_decision': review.decision.name,
        'p_reason': review.reason,
      },
    );
  }

  @override
  Future<List<LeaveRequestRecord>> getLeaveHistory({
    String? employeeUid,
  }) async {
    dynamic query = _client
        .from('hr_leave_requests')
        .select(
          'id,employee_uid,leave_type_id,leave_type_name_snapshot,period_kind,start_date,end_date,'
          'start_minute_of_day,end_minute_of_day,reason,decision,submitted_at',
        )
        .order('submitted_at', ascending: false);
    if (employeeUid != null) {
      query = query.eq('employee_uid', employeeUid.trim());
    }
    final result = await query;
    return _rows(result).map(_leaveRequest).toList(growable: false);
  }
}
