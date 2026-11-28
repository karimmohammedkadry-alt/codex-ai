/// Phase 60 HR domain contracts.
///
/// These are client/domain contracts only. Supabase RLS and trusted database
/// operations remain authoritative for identity, visibility, timestamps,
/// approval authority, and lifecycle validation.
enum AttendanceEventType { checkIn, checkOut }

enum AttendanceCorrectionDecision { pending, approved, rejected, revisionRequested }

enum LeaveRequestDecision { pending, approved, rejected }

enum LeavePeriodKind { fullDays, hourly }

enum WorkWeekday { monday, tuesday, wednesday, thursday, friday, saturday, sunday }

/// A date on the business calendar, without a time or timezone.
class CalendarDate implements Comparable<CalendarDate> {
  CalendarDate(int year, int month, int day)
      : year = year,
        month = month,
        day = day {
    final normalized = DateTime.utc(year, month, day);
    if (normalized.year != year ||
        normalized.month != month ||
        normalized.day != day) {
      throw ArgumentError.value('${_format(year, month, day)}', 'date',
          'Expected a valid calendar date.');
    }
  }

  factory CalendarDate.parse(String value) {
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value);
    if (match == null) {
      throw FormatException('Expected date in YYYY-MM-DD format.', value);
    }
    return CalendarDate(
      int.parse(match.group(1)!),
      int.parse(match.group(2)!),
      int.parse(match.group(3)!),
    );
  }

  final int year;
  final int month;
  final int day;

  static String _format(int year, int month, int day) =>
      '${year.toString().padLeft(4, '0')}-'
      '${month.toString().padLeft(2, '0')}-'
      '${day.toString().padLeft(2, '0')}';

  String get isoDate => _format(year, month, day);

  DateTime get utcArithmeticValue => DateTime.utc(year, month, day);

  int get _epochDay =>
      utcArithmeticValue.difference(DateTime.utc(1970, 1, 1)).inDays;

  @override
  int compareTo(CalendarDate other) =>
      utcArithmeticValue.compareTo(other.utcArithmeticValue);

  @override
  bool operator ==(Object other) =>
      other is CalendarDate &&
      year == other.year &&
      month == other.month &&
      day == other.day;

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() => isoDate;
}

/// Inclusive calendar-date interval used by full-day leave requests.
class LeaveDateRange {
  LeaveDateRange({required this.start, required this.end}) {
    if (end.compareTo(start) < 0) {
      throw ArgumentError('Leave end date must not be before start date.');
    }
  }

  final CalendarDate start;
  final CalendarDate end;

  bool overlaps(LeaveDateRange other) =>
      start.compareTo(other.end) <= 0 &&
      other.start.compareTo(end) <= 0;
}

/// Owner-managed weekly target. A null value means a rest day; a positive
/// value is the required number of minutes for that weekday.
///
/// Each saved schedule is effective from its effectiveFrom date. A version
/// saved for the current Cairo date applies on that same date. Historical
/// completed work dates retain the target snapshot used for that work date.
class EmployeeWorkSchedule {
  EmployeeWorkSchedule({
    required String employeeUid,
    required this.effectiveFrom,
    required Map<WorkWeekday, int?> requiredMinutesByWeekday,
  })  : employeeUid = employeeUid.trim(),
        requiredMinutesByWeekday =
            Map<WorkWeekday, int?>.unmodifiable(requiredMinutesByWeekday) {
    if (employeeUid.trim().isEmpty) {
      throw ArgumentError('Employee UID is required.');
    }
    if (requiredMinutesByWeekday.length != WorkWeekday.values.length ||
        !WorkWeekday.values.every(requiredMinutesByWeekday.containsKey)) {
      throw ArgumentError('A work schedule must define all seven weekdays.');
    }
    for (final minutes in requiredMinutesByWeekday.values) {
      if (minutes != null && (minutes <= 0 || minutes > 1440)) {
        throw ArgumentError('A workday target must be between 1 and 1440 minutes.');
      }
    }
  }

  final String employeeUid;
  final CalendarDate effectiveFrom;
  final Map<WorkWeekday, int?> requiredMinutesByWeekday;

  int? requiredMinutesFor(CalendarDate date) {
    final weekday = WorkWeekday.values[date.utcArithmeticValue.weekday - 1];
    return requiredMinutesByWeekday[weekday];
  }
}

/// Server-computed workday total. The backend groups a completed attendance
/// pair by the Cairo calendar date of its check-in, even if checkout is after
/// midnight. Open periods are not counted as completed duration.
class AttendanceWorkdaySummary {
  AttendanceWorkdaySummary({
    required String employeeUid,
    required this.workDate,
    required this.requiredMinutes,
    required this.workedSeconds,
  }) : employeeUid = employeeUid.trim() {
    if (this.employeeUid.isEmpty) {
      throw ArgumentError('Employee UID is required.');
    }
    if (workedSeconds < 0 ||
        (requiredMinutes != null && requiredMinutes! <= 0)) {
      throw ArgumentError('Attendance duration totals are invalid.');
    }
  }

  final String employeeUid;
  final CalendarDate workDate;
  final int? requiredMinutes;
  final int workedSeconds;

  bool get isRestDay => requiredMinutes == null;
  int get requiredSeconds => (requiredMinutes ?? 0) * 60;
  int get deficitSeconds => requiredMinutes == null
      ? 0
      : (requiredSeconds - workedSeconds).clamp(0, requiredSeconds).toInt();
  int get overtimeSeconds => requiredMinutes == null
      ? workedSeconds
      : (workedSeconds - requiredSeconds).clamp(0, workedSeconds).toInt();
  bool get isComplete =>
      requiredMinutes != null && workedSeconds >= requiredSeconds;
}



/// Existing CODEX Member account surfaced as an HR employee. This is a read
/// model over app_users, not a second employee/login identity.
class HrEmployee {
  HrEmployee({
    required String uid,
    required String fullName,
    required this.isActive,
    this.email,
    this.jobTitle,
    this.department,
  })  : uid = uid.trim(),
        fullName = fullName.trim() {
    if (this.uid.isEmpty || this.fullName.isEmpty) {
      throw ArgumentError('Employee UID and full name are required.');
    }
  }

  final String uid;
  final String fullName;
  final String? email;
  final String? jobTitle;
  final String? department;
  final bool isActive;
}

/// Auditable many-to-many relationship. One employee may have multiple
/// simultaneously active Admin assignments.
class HrAdminEmployeeAssignment {
  HrAdminEmployeeAssignment({
    required String id,
    required String adminUid,
    required String employeeUid,
    required this.assignedAtUtc,
    this.revokedAtUtc,
  })  : id = id.trim(),
        adminUid = adminUid.trim(),
        employeeUid = employeeUid.trim() {
    if (this.id.isEmpty || this.adminUid.isEmpty || this.employeeUid.isEmpty) {
      throw ArgumentError('Assignment identifiers are required.');
    }
    if (!assignedAtUtc.isUtc ||
        (revokedAtUtc != null && !revokedAtUtc!.isUtc)) {
      throw ArgumentError('Assignment timestamps must be UTC.');
    }
  }

  final String id;
  final String adminUid;
  final String employeeUid;
  final DateTime assignedAtUtc;
  final DateTime? revokedAtUtc;

  bool get isActive => revokedAtUtc == null;
}

/// Management-only correction queue item. Member clients never receive this
/// record; submission returns only an acknowledgement.
class AttendanceCorrectionRequest {
  AttendanceCorrectionRequest({
    required String id,
    required String employeeUid,
    required String attendanceEventId,
    required this.requestedEventType,
    required this.requestedOccurredAtUtc,
    this.requestedCairoDisplayTime,
    required String reason,
    required this.submittedAtUtc,
  })  : id = id.trim(),
        employeeUid = employeeUid.trim(),
        attendanceEventId = attendanceEventId.trim(),
        reason = reason.trim() {
    if (this.id.isEmpty ||
        this.employeeUid.isEmpty ||
        this.attendanceEventId.isEmpty ||
        this.reason.isEmpty) {
      throw ArgumentError('Correction request fields are required.');
    }
    if (!requestedOccurredAtUtc.isUtc || !submittedAtUtc.isUtc) {
      throw ArgumentError('Correction request timestamps must be UTC.');
    }
  }

  final String id;
  final String employeeUid;
  final String attendanceEventId;
  final AttendanceEventType requestedEventType;
  final DateTime requestedOccurredAtUtc;
  final String? requestedCairoDisplayTime;
  final String reason;
  final DateTime submittedAtUtc;
}



/// A derived attendance period. Open periods are never auto-closed; after
/// twelve elapsed hours the backend sets needsManagementReview.
class AttendancePeriod {
  AttendancePeriod({
    required String checkInEventId,
    required String employeeUid,
    required this.checkInAtUtc,
    this.checkInCairoDisplayTime,
    String? checkOutEventId,
    this.checkOutAtUtc,
    this.workedSeconds,
    required this.isOpen,
    required this.needsManagementReview,
  })  : checkInEventId = checkInEventId.trim(),
        employeeUid = employeeUid.trim(),
        checkOutEventId = checkOutEventId?.trim() {
    if (this.checkInEventId.isEmpty || this.employeeUid.isEmpty ||
        (this.checkOutEventId != null && this.checkOutEventId!.isEmpty)) {
      throw ArgumentError('Attendance period identifiers are required.');
    }
    if (!checkInAtUtc.isUtc ||
        (checkOutAtUtc != null && !checkOutAtUtc!.isUtc) ||
        (workedSeconds != null && workedSeconds! < 0)) {
      throw ArgumentError('Attendance period timestamps/duration are invalid.');
    }
    if (isOpen != (checkOutAtUtc == null) ||
        isOpen != (this.checkOutEventId == null) ||
        (isOpen && workedSeconds != null) ||
        (!isOpen && workedSeconds == null) ||
        (needsManagementReview && !isOpen)) {
      throw ArgumentError('Open attendance period fields are inconsistent.');
    }
  }

  final String checkInEventId;
  final String employeeUid;
  final DateTime checkInAtUtc;
  final String? checkInCairoDisplayTime;
  final String? checkOutEventId;
  final DateTime? checkOutAtUtc;
  final int? workedSeconds;
  final bool isOpen;
  final bool needsManagementReview;
}

class AttendanceEvent {
  AttendanceEvent({
    required String id,
    required String employeeUid,
    required this.eventType,
    required this.occurredAtUtc,
    this.cairoDisplayTime,
  })  : id = id.trim(),
        employeeUid = employeeUid.trim() {
    if (this.id.isEmpty || this.employeeUid.isEmpty) {
      throw ArgumentError('Attendance event and employee IDs are required.');
    }
    if (!occurredAtUtc.isUtc) {
      throw ArgumentError('Attendance event timestamp must be UTC.');
    }
  }

  final String id;
  final String employeeUid;
  final AttendanceEventType eventType;

  /// Trusted server/database timestamp represented as a UTC instant.
  final DateTime occurredAtUtc;

  /// Server-formatted Africa/Cairo wall-clock label from the timezone database.
  final String? cairoDisplayTime;
}

class AttendanceCorrectionCommand {
  AttendanceCorrectionCommand({
    required String attendanceEventId,
    required this.requestedEventType,
    required this.requestedOccurredAtUtc,
    required String reason,
  })  : attendanceEventId = attendanceEventId.trim(),
        reason = reason.trim() {
    if (this.attendanceEventId.isEmpty) {
      throw ArgumentError('Attendance event ID is required.');
    }
    if (this.reason.isEmpty) {
      throw ArgumentError('A correction reason is required.');
    }
    if (!requestedOccurredAtUtc.isUtc) {
      throw ArgumentError('Requested correction timestamp must be UTC.');
    }
  }

  final String attendanceEventId;
  final AttendanceEventType requestedEventType;
  final DateTime requestedOccurredAtUtc;
  final String reason;
}

class AttendanceCorrectionReview {
  AttendanceCorrectionReview({
    required String requestId,
    required this.decision,
    required String reason,
  })  : requestId = requestId.trim(),
        reason = reason.trim() {
    if (this.requestId.isEmpty) {
      throw ArgumentError('Correction request ID is required.');
    }
    if (decision == AttendanceCorrectionDecision.pending) {
      throw ArgumentError('A review decision must be approved, rejected, or revision requested.');
    }
    if (this.reason.isEmpty) {
      throw ArgumentError('A review reason is required.');
    }
  }

  final String requestId;
  final AttendanceCorrectionDecision decision;
  final String reason;
}

class LeaveType {
  LeaveType({
    required String id,
    required String name,
    required this.isActive,
    required String createdByUid,
    String? description,
  })  : id = id.trim(),
        name = name.trim(),
        description = description?.trim().isEmpty ?? true
            ? null
            : description!.trim(),
        createdByUid = createdByUid.trim() {
    if (this.id.isEmpty || this.name.isEmpty || this.createdByUid.isEmpty) {
      throw ArgumentError('Leave type ID, name, and creator are required.');
    }
  }

  final String id;
  final String name;
  final String? description;
  final bool isActive;
  final String createdByUid;

  /// All leave types are unpaid. Rest days and official holidays count as
  /// ordinary calendar days in every leave type.
}

/// A leave interval is either inclusive full calendar days or a time interval
/// on one calendar date. Hourly intervals use local wall-clock minutes and
/// are half-open [start, end) so adjacent requests do not overlap.
class LeaveRequestPeriod {
  LeaveRequestPeriod._({
    required this.kind,
    required this.startDate,
    required this.endDate,
    this.startMinuteOfDay,
    this.endMinuteOfDay,
  });

  factory LeaveRequestPeriod.fullDays({
    required LeaveDateRange dateRange,
  }) =>
      LeaveRequestPeriod._(
        kind: LeavePeriodKind.fullDays,
        startDate: dateRange.start,
        endDate: dateRange.end,
      );

  factory LeaveRequestPeriod.hourly({
    required CalendarDate date,
    required int startMinuteOfDay,
    required int endMinuteOfDay,
  }) {
    if (startMinuteOfDay < 0 ||
        startMinuteOfDay >= 1440 ||
        endMinuteOfDay <= 0 ||
        endMinuteOfDay > 1440 ||
        startMinuteOfDay >= endMinuteOfDay) {
      throw ArgumentError('Hourly leave must have a valid same-day time range.');
    }
    return LeaveRequestPeriod._(
      kind: LeavePeriodKind.hourly,
      startDate: date,
      endDate: date,
      startMinuteOfDay: startMinuteOfDay,
      endMinuteOfDay: endMinuteOfDay,
    );
  }

  final LeavePeriodKind kind;
  final CalendarDate startDate;
  final CalendarDate endDate;
  final int? startMinuteOfDay;
  final int? endMinuteOfDay;

  int get _startMinute =>
      startDate._epochDay * 1440 +
      (kind == LeavePeriodKind.hourly ? startMinuteOfDay! : 0);

  int get _endMinute => kind == LeavePeriodKind.hourly
      ? endDate._epochDay * 1440 + endMinuteOfDay!
      : (endDate._epochDay + 1) * 1440;

  bool overlaps(LeaveRequestPeriod other) =>
      _startMinute < other._endMinute &&
      other._startMinute < _endMinute;
}

class LeaveRequestCommand {
  LeaveRequestCommand({
    required String leaveTypeId,
    required this.period,
    required String reason,
  })  : leaveTypeId = leaveTypeId.trim(),
        reason = reason.trim() {
    if (this.leaveTypeId.isEmpty) {
      throw ArgumentError('Leave type ID is required.');
    }
    if (this.reason.isEmpty) {
      throw ArgumentError('A leave request reason is required.');
    }
  }

  final String leaveTypeId;
  final LeaveRequestPeriod period;
  final String reason;
}

class LeaveSubmissionReceipt {
  const LeaveSubmissionReceipt({required this.reference});
  final String reference;
}

class LeaveRequestReview {
  LeaveRequestReview({
    required String requestId,
    required this.decision,
    required String reason,
  })  : requestId = requestId.trim(),
        reason = reason.trim() {
    if (this.requestId.isEmpty) {
      throw ArgumentError('Leave request ID is required.');
    }
    if (decision == LeaveRequestDecision.pending) {
      throw ArgumentError('A leave review decision must be approved or rejected.');
    }
    if (this.reason.isEmpty) {
      throw ArgumentError('A leave review reason is required.');
    }
  }

  final String requestId;
  final LeaveRequestDecision decision;
  final String reason;
}

class LeaveRequestRecord {
  LeaveRequestRecord({
    required String id,
    required String employeeUid,
    required String leaveTypeId,
    required String leaveTypeNameSnapshot,
    required this.period,
    required this.decision,
    required this.submittedAtUtc,
    this.reviewedAtUtc,
    String? reviewedByUid,
    String? reviewReason,
    required String reason,
  })  : reviewedByUid = reviewedByUid?.trim(),
        reviewReason = reviewReason?.trim(),
        id = id.trim(),
        employeeUid = employeeUid.trim(),
        leaveTypeId = leaveTypeId.trim(),
        leaveTypeNameSnapshot = leaveTypeNameSnapshot.trim(),
        reason = reason.trim() {
    if (this.id.isEmpty || this.employeeUid.isEmpty || this.leaveTypeId.isEmpty ||
        this.leaveTypeNameSnapshot.isEmpty) {
      throw ArgumentError('Leave request, employee, and leave type fields are required.');
    }
    if (this.reason.isEmpty) {
      throw ArgumentError('A leave request reason is required.');
    }
    if (!submittedAtUtc.isUtc || (reviewedAtUtc != null && !reviewedAtUtc!.isUtc)) {
      throw ArgumentError('Leave timestamps must be UTC.');
    }
    if (reviewedAtUtc != null && reviewedAtUtc!.isBefore(submittedAtUtc)) {
      throw ArgumentError('Leave review cannot precede submission.');
    }
    if (decision == LeaveRequestDecision.pending &&
        (reviewedAtUtc != null || this.reviewedByUid != null || this.reviewReason != null)) {
      throw ArgumentError('Pending leave requests cannot contain review details.');
    }
    if (decision != LeaveRequestDecision.pending &&
        (reviewedAtUtc == null || (this.reviewedByUid?.isEmpty ?? true) ||
         (this.reviewReason?.isEmpty ?? true))) {
      throw ArgumentError('Reviewed leave requests require reviewer, timestamp, and reason.');
    }
  }

  final String id;
  final String employeeUid;
  final String leaveTypeId;
  final String leaveTypeNameSnapshot;
  final LeaveRequestPeriod period;
  final String reason;
  final LeaveRequestDecision decision;
  final DateTime submittedAtUtc;
  final DateTime? reviewedAtUtc;
  final String? reviewedByUid;
  final String? reviewReason;
}

/// Pending and approved requests block an overlapping submission. Rejected
/// requests remain in history but do not block a new request.
bool leaveRequestBlocksOverlap(LeaveRequestDecision decision) =>
    decision == LeaveRequestDecision.pending ||
    decision == LeaveRequestDecision.approved;

bool hasBlockingLeaveOverlap({
  required LeaveRequestPeriod candidate,
  required Iterable<LeaveRequestRecord> existingRequests,
}) =>
    existingRequests.any((request) =>
        leaveRequestBlocksOverlap(request.decision) &&
        candidate.overlaps(request.period));

/// Inclusive overlap check retained for callers that work with full-day
/// calendar ranges rather than mixed full-day/hourly leave periods.
bool leaveDateRangesOverlap({
  required LeaveDateRange first,
  required LeaveDateRange second,
}) =>
    first.overlaps(second);
