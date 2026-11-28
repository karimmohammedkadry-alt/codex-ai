import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import '../data/hr_repository.dart';
import '../data/supabase_hr_repository.dart';
import '../domain/hr_records.dart';

final hrRepositoryProvider = Provider<HrRepository>((ref) {
  if (AppConfig.useDemoData) {
    throw StateError(
      'HR backend is not connected. Sample HR records are intentionally disabled.',
    );
  }
  final client = ref.watch(supabaseClientProvider);
  if (client == null) throw StateError('Supabase is not configured.');
  return SupabaseHrRepository(client);
});

final hrEmployeesProvider = FutureProvider<List<HrEmployee>>(
  (ref) => ref.watch(hrRepositoryProvider).getEmployees(),
);

/// For Member self-service gating: only explicitly enrolled, non-archived HR profiles qualify.
final hrMyEmployeeStatusProvider = FutureProvider<bool>((ref) async {
  final policy = await ref.watch(accessPolicyProvider.future);
  if (policy.role != CodexRole.member) return true;
  final employees = await ref.watch(hrEmployeesProvider.future);
  return employees.isNotEmpty;
});

final hrAdminAssignmentsProvider = FutureProvider<List<HrAdminEmployeeAssignment>>(
  (ref) => ref.watch(hrRepositoryProvider).getAdminAssignments(),
);

final hrAttendancePeriodsProvider = FutureProvider<List<AttendancePeriod>>(
  (ref) => ref.watch(hrRepositoryProvider).getAttendancePeriods(),
);

final hrAttendanceCorrectionQueueProvider =
    FutureProvider<List<AttendanceCorrectionRequest>>(
  (ref) => ref.watch(hrRepositoryProvider).getAttendanceCorrectionRequests(),
);

final hrAttendanceProvider = FutureProvider<List<AttendanceEvent>>(
  (ref) => ref.watch(hrRepositoryProvider).getAttendance(),
);

final hrAttendanceWorkdaySummariesProvider = FutureProvider<List<AttendanceWorkdaySummary>>(
  (ref) => ref.watch(hrRepositoryProvider).getAttendanceWorkdaySummaries(),
);

final hrLeaveTypesProvider = FutureProvider<List<LeaveType>>(
  (ref) => ref.watch(hrRepositoryProvider).getLeaveTypes(includeInactive: true),
);

final hrLeaveHistoryProvider = FutureProvider<List<LeaveRequestRecord>>(
  (ref) => ref.watch(hrRepositoryProvider).getLeaveHistory(),
);

final hrScheduleProvider = FutureProvider<EmployeeWorkSchedule?>(
  (ref) => ref.watch(hrRepositoryProvider).getWorkSchedule(),
);

final hrActionsProvider = Provider<HrActions>((ref) => HrActions(ref));

class HrActions {
  HrActions(this._ref);

  final Ref _ref;

  HrRepository get _repository => _ref.read(hrRepositoryProvider);

  Future<void> enrollEmployee(String employeeUid) async {
    await _repository.enrollEmployee(employeeUid);
    _ref.invalidate(hrEmployeesProvider);
    _ref.invalidate(hrMyEmployeeStatusProvider);
  }

  Future<void> archiveEmployee({
    required String employeeUid,
    required String reason,
  }) async {
    await _repository.archiveEmployee(employeeUid: employeeUid, reason: reason);
    _ref.invalidate(hrEmployeesProvider);
    _ref.invalidate(hrMyEmployeeStatusProvider);
    _ref.invalidate(hrAdminAssignmentsProvider);
  }

  Future<HrAdminEmployeeAssignment> assignEmployeeToAdmin({
    required String adminUid,
    required String employeeUid,
  }) async {
    final result = await _repository.assignEmployeeToAdmin(
      adminUid: adminUid,
      employeeUid: employeeUid,
    );
    _ref.invalidate(hrAdminAssignmentsProvider);
    return result;
  }

  Future<void> revokeAdminEmployeeAssignment(String assignmentId) async {
    await _repository.revokeAdminEmployeeAssignment(assignmentId);
    _ref.invalidate(hrAdminAssignmentsProvider);
  }

  Future<AttendanceEvent> recordAttendance(AttendanceEventType eventType) async {
    final result = await _repository.recordAttendanceEvent(eventType);
    _ref.invalidate(hrAttendanceProvider);
    _ref.invalidate(hrAttendancePeriodsProvider);
    _ref.invalidate(hrAttendanceWorkdaySummariesProvider);
    return result;
  }

  Future<String> submitAttendanceCorrection(
    AttendanceCorrectionCommand command,
  ) =>
      _repository.submitAttendanceCorrection(command);

  Future<void> reviewAttendanceCorrection(
    AttendanceCorrectionReview review,
  ) async {
    await _repository.reviewAttendanceCorrection(review);
    _ref.invalidate(hrAttendanceProvider);
    _ref.invalidate(hrAttendancePeriodsProvider);
    _ref.invalidate(hrAttendanceWorkdaySummariesProvider);
    _ref.invalidate(hrAttendanceCorrectionQueueProvider);
  }

  Future<LeaveSubmissionReceipt> submitLeaveRequest(
    LeaveRequestCommand command,
  ) async {
    final result = await _repository.submitLeaveRequest(command);
    _ref.invalidate(hrLeaveHistoryProvider);
    return result;
  }

  Future<void> reviewLeaveRequest(LeaveRequestReview review) async {
    await _repository.reviewLeaveRequest(review);
    _ref.invalidate(hrLeaveHistoryProvider);
  }

  Future<LeaveType> saveLeaveType({
    String? leaveTypeId,
    required String name,
    String? description,
    required bool isActive,
  }) async {
    final result = await _repository.saveLeaveType(
      leaveTypeId: leaveTypeId,
      name: name,
      description: description,
      isActive: isActive,
    );
    _ref.invalidate(hrLeaveTypesProvider);
    return result;
  }

  Future<EmployeeWorkSchedule> saveWorkSchedule({
    required String employeeUid,
    required CalendarDate effectiveFrom,
    required Map<WorkWeekday, int?> requiredMinutesByWeekday,
  }) async {
    final result = await _repository.saveWorkSchedule(
      employeeUid: employeeUid,
      effectiveFrom: effectiveFrom,
      requiredMinutesByWeekday: requiredMinutesByWeekday,
    );
    _ref.invalidate(hrScheduleProvider);
    _ref.invalidate(hrAttendanceWorkdaySummariesProvider);
    return result;
  }
}
