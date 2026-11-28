/// Phase 60 HR domain contracts.
///
/// These are client-side data contracts only. Supabase RLS and trusted
/// database operations remain authoritative for identity, visibility,
/// timestamps, approval authority, and lifecycle validation.
enum AttendanceEventType { checkIn, checkOut }

enum AttendanceCorrectionDecision { pending, approved, rejected }

enum LeaveRequestDecision { pending, approved, rejected }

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

  /// Mandatory reviewer rationale; the trusted backend validates non-empty.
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

  /// Leave types are unpaid under the currently approved company policy.
  /// No paid/unpaid toggle is exposed in this contract.
}

class LeaveRequestCommand {
  const LeaveRequestCommand({
    required this.leaveTypeId,
    required this.startDate,
    required this.endDate,
    required this.reason,
  });

  final String leaveTypeId;

  /// Calendar dates; no partial-day or hour-based behavior is implied.
  final DateTime startDate;
  final DateTime endDate;
  final String reason;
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

  /// Reviewer rationale. Only authorized management can read this record.
  final String reason;
}

/// Inclusive calendar-date interval overlap check.
///
/// This helper intentionally does not decide which request lifecycle states
/// block a new request; that policy is still awaiting explicit approval.
bool leaveDateRangesOverlap({
  required DateTime firstStart,
  required DateTime firstEnd,
  required DateTime secondStart,
  required DateTime secondEnd,
}) {
  final aStart = DateTime(firstStart.year, firstStart.month, firstStart.day);
  final aEnd = DateTime(firstEnd.year, firstEnd.month, firstEnd.day);
  final bStart = DateTime(secondStart.year, secondStart.month, secondStart.day);
  final bEnd = DateTime(secondEnd.year, secondEnd.month, secondEnd.day);
  return !aStart.isAfter(bEnd) && !bStart.isAfter(aEnd);
}


class LeaveRequestRecord {
  const LeaveRequestRecord({
    required this.id,
    required this.leaveTypeId,
    required this.startDate,
    required this.endDate,
    required this.reason,
    required this.decision,
    required this.submittedAtUtc,
  });

  final String id;
  final String leaveTypeId;
  final DateTime startDate;
  final DateTime endDate;
  final String reason;
  final LeaveRequestDecision decision;
  final DateTime submittedAtUtc;
}
