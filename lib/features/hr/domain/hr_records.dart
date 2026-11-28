/// Phase 60 HR domain contracts.
///
/// These are client/domain contracts only. Supabase RLS and trusted database
/// operations remain authoritative for identity, visibility, timestamps,
/// approval authority, and lifecycle validation.
enum AttendanceEventType { checkIn, checkOut }

enum AttendanceCorrectionDecision { pending, approved, rejected }

enum LeaveRequestDecision { pending, approved, rejected }

/// A date on the business calendar, without a time or timezone.
///
/// Leave intervals are calendar-date intervals, not instants. UTC is used
/// internally only as a stable arithmetic representation; it does not mean
/// that the leave starts at midnight UTC.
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

/// Inclusive calendar-date interval used by leave requests.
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

class AttendanceEvent {
  const AttendanceEvent({
    required this.id,
    required this.employeeUid,
    required this.eventType,
    required this.occurredAtUtc,
  });

  final String id;
  final String employeeUid;
  final AttendanceEventType eventType;

  /// Trusted server/database timestamp represented as a UTC instant.
  final DateTime occurredAtUtc;
}

class AttendanceCorrectionCommand {
  const AttendanceCorrectionCommand({
    required this.attendanceEventId,
    required this.requestedEventType,
    required this.requestedOccurredAtUtc,
    required this.reason,
  });

  final String attendanceEventId;
  final AttendanceEventType requestedEventType;

  /// Employee-requested value, not an authoritative event timestamp.
  final DateTime requestedOccurredAtUtc;
  final String reason;
}

class AttendanceCorrectionReview {
  const AttendanceCorrectionReview({
    required this.requestId,
    required this.decision,
    required this.reason,
  });

  final String requestId;
  final AttendanceCorrectionDecision decision;
  final String reason;
}

class LeaveType {
  const LeaveType({
    required this.id,
    required this.name,
    required this.isActive,
    required this.createdByUid,
    this.description,
  });

  final String id;
  final String name;
  final String? description;
  final bool isActive;
  final String createdByUid;

  /// All leave types are unpaid under the approved policy.
  /// Per-type weekly-rest/official-holiday counting is approved as configurable,
  /// but its concrete options are not yet defined.
}

class LeaveRequestCommand {
  const LeaveRequestCommand({
    required this.leaveTypeId,
    required this.dateRange,
    this.reason,
  });

  final String leaveTypeId;
  final LeaveDateRange dateRange;

  /// Required/optional status is still a product decision.
  final String? reason;
}

class LeaveSubmissionReceipt {
  const LeaveSubmissionReceipt({required this.reference});
  final String reference;
}

class LeaveRequestReview {
  const LeaveRequestReview({
    required this.requestId,
    required this.decision,
    required this.reason,
  });

  final String requestId;
  final LeaveRequestDecision decision;

  /// Owner decision rationale; backend validates authorization and content.
  final String reason;
}

class LeaveRequestRecord {
  const LeaveRequestRecord({
    required this.id,
    required this.leaveTypeId,
    required this.dateRange,
    required this.decision,
    required this.submittedAtUtc,
    this.reason,
  });

  final String id;
  final String leaveTypeId;
  final LeaveDateRange dateRange;
  final String? reason;
  final LeaveRequestDecision decision;
  final DateTime submittedAtUtc;
}

/// Inclusive overlap check. Which request lifecycle states block a new
/// request remains a separate policy decision and must be enforced server-side.
bool leaveDateRangesOverlap({
  required LeaveDateRange first,
  required LeaveDateRange second,
}) =>
    first.overlaps(second);
