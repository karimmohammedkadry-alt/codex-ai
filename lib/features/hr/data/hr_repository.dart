import '../domain/hr_records.dart';

/// Persistence boundary for Phase 60 HR.
///
/// Implementations must rely on Supabase RLS for scoped reads and trusted
/// server/database operations for writes. The Flutter client must not supply
/// authoritative actor IDs, role claims, attendance timestamps, or approval scope.
abstract interface class HrRepository {
  /// Records a check-in/out online. The backend chooses the event timestamp
  /// and rejects invalid alternating check-in/check-out sequences.
  Future<AttendanceEvent> recordAttendanceEvent(AttendanceEventType eventType);

  /// Returns the current effective schedule, or null before Owner configures it.
  /// RLS restricts Members to themselves and Admins to assigned employees.
  Future<EmployeeWorkSchedule?> getWorkSchedule({String? employeeUid});

  /// Returns explicitly enrolled Member employee identities within caller scope.
  Future<List<HrEmployee>> getEmployees();

  /// Owner enrolls an existing Member login as an HR employee; no new login is created.
  Future<void> enrollEmployee(String employeeUid);
  Future<void> archiveEmployee({required String employeeUid, required String reason});

  /// Owner-only assignment management. An employee may have multiple Admins.
  Future<List<HrAdminEmployeeAssignment>> getAdminAssignments({String? adminUid});
  Future<HrAdminEmployeeAssignment> assignEmployeeToAdmin({
    required String adminUid,
    required String employeeUid,
  });
  Future<void> revokeAdminEmployeeAssignment(String assignmentId);

  /// Owner-only schedule mutation. A new effective date must not rewrite
  /// historical workday summaries or their saved requirement snapshots.
  Future<EmployeeWorkSchedule> saveWorkSchedule({
    required String employeeUid,
    required CalendarDate effectiveFrom,
    required Map<WorkWeekday, int?> requiredMinutesByWeekday,
  });

  /// Returns server-computed workday totals. Work dates are Cairo calendar
  /// dates; completed pairs are grouped by their check-in date.
  Future<List<AttendanceWorkdaySummary>> getAttendanceWorkdaySummaries({
    String? employeeUid,
    CalendarDate? from,
    CalendarDate? through,
  });

  /// Member submission returns an acknowledgement only. It must not expose
  /// the correction record, decision, reviewer notes, or later status.
  Future<String> submitAttendanceCorrection(
    AttendanceCorrectionCommand command,
  );

  /// Authorized Owner/Admin management read, scoped by RLS and assignments.
  Future<List<AttendanceEvent>> getAttendance({String? employeeUid});

  /// Derived periods; open periods remain open and become review-flagged at 12 hours.
  Future<List<AttendancePeriod>> getAttendancePeriods({String? employeeUid});

  /// Management-only queue. Member callers must receive no request records.
  Future<List<AttendanceCorrectionRequest>> getAttendanceCorrectionRequests();

  /// Owner/Admin review is limited by the approved HR visibility matrix.
  Future<void> reviewAttendanceCorrection(
    AttendanceCorrectionReview review,
  );

  /// Leave type catalogue. Members receive active types only; Owner management
  /// screens may request inactive types as well. RLS and backend role checks
  /// remain authoritative regardless of this presentation flag.
  Future<List<LeaveType>> getLeaveTypes({bool includeInactive = false});
  Future<LeaveType> saveLeaveType({
    String? leaveTypeId,
    required String name,
    String? description,
    required bool isActive,
  });

  /// Member submission returns only a receipt, never a status/details object.
  Future<LeaveSubmissionReceipt> submitLeaveRequest(
    LeaveRequestCommand command,
  );

  /// Owner can review company-wide; Admin can read only assigned employees'
  /// requests under the visibility matrix. Only Owner may decide leave requests.
  Future<void> reviewLeaveRequest(LeaveRequestReview review);

  /// Returns only rows visible to the caller under database RLS.
  /// No leave-balance, payroll, or employee cancellation API is defined.
  Future<List<LeaveRequestRecord>> getLeaveHistory({String? employeeUid});
}
