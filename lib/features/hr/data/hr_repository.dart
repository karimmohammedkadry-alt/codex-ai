import '../domain/hr_records.dart';

/// Persistence boundary for Phase 60 HR.
///
/// Implementations must rely on Supabase RLS for scoped reads and trusted
/// server/database operations for writes. The Flutter client must not supply
/// authoritative actor IDs, event timestamps, role claims, or approval scope.
abstract interface class HrRepository {
  /// Records a check-in/out online. The backend chooses the event timestamp
  /// and rejects invalid alternating event sequences.
  Future<AttendanceEvent> recordAttendanceEvent(AttendanceEventType eventType);

  /// Member submission returns an acknowledgement only. It must not expose
  /// the correction record, decision, reviewer notes, or later status.
  Future<String> submitAttendanceCorrection(
    AttendanceCorrectionCommand command,
  );

  /// Authorized Owner/Admin management read, scoped by RLS and assignments.
  Future<List<AttendanceEvent>> getAttendance({String? employeeUid});

  /// Owner/Admin review is limited by the approved HR visibility matrix.
  Future<void> reviewAttendanceCorrection(
    AttendanceCorrectionReview review,
  );

  /// Shared leave type catalogue. Mutations are Owner-only on the backend.
  Future<List<LeaveType>> getActiveLeaveTypes();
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
  /// No leave-balance API is defined for Members.
  Future<List<Map<String, Object?>>> getLeaveHistory({String? employeeUid});
}
