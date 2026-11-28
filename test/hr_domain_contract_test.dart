import 'package:flutter_test/flutter_test.dart';
import 'package:codex_system/features/hr/domain/hr_records.dart';

void main() {
  group('CalendarDate', () {
    test('parses and serializes strict YYYY-MM-DD values', () {
      final date = CalendarDate.parse('2026-11-28');
      expect(date.isoDate, '2026-11-28');
      expect(date.toString(), '2026-11-28');
    });

    test('rejects invalid and non-canonical calendar dates', () {
      expect(() => CalendarDate.parse('2026-02-30'), throwsArgumentError);
      expect(() => CalendarDate.parse('2026-2-03'), throwsFormatException);
      expect(() => CalendarDate.parse('2026-11-28T00:00:00'), throwsFormatException);
    });

    test('compares dates independently of device timezone', () {
      final first = CalendarDate(2026, 11, 28);
      final next = CalendarDate(2026, 11, 29);
      expect(first.compareTo(next), lessThan(0));
      expect(first.utcArithmeticValue.isUtc, isTrue);
    });
  });

  group('LeaveDateRange', () {
    test('detects inclusive overlap including a shared boundary date', () {
      final first = LeaveDateRange(
        start: CalendarDate(2026, 11, 1),
        end: CalendarDate(2026, 11, 5),
      );
      final second = LeaveDateRange(
        start: CalendarDate(2026, 11, 5),
        end: CalendarDate(2026, 11, 8),
      );
      expect(leaveDateRangesOverlap(first: first, second: second), isTrue);
    });

    test('allows adjacent non-overlapping ranges', () {
      final first = LeaveDateRange(
        start: CalendarDate(2026, 11, 1),
        end: CalendarDate(2026, 11, 5),
      );
      final second = LeaveDateRange(
        start: CalendarDate(2026, 11, 6),
        end: CalendarDate(2026, 11, 8),
      );
      expect(leaveDateRangesOverlap(first: first, second: second), isFalse);
    });

    test('rejects an end date before the start date', () {
      expect(
        () => LeaveDateRange(
          start: CalendarDate(2026, 11, 8),
          end: CalendarDate(2026, 11, 7),
        ),
        throwsArgumentError,
      );
    });
  });

  group('EmployeeWorkSchedule', () {
    final targets = <WorkWeekday, int?>{
      WorkWeekday.monday: 300,
      WorkWeekday.tuesday: 420,
      WorkWeekday.wednesday: 240,
      WorkWeekday.thursday: 360,
      WorkWeekday.friday: null,
      WorkWeekday.saturday: 300,
      WorkWeekday.sunday: null,
    };

    test('supports weekday-specific targets and rest days', () {
      final schedule = EmployeeWorkSchedule(
        employeeUid: 'employee-1',
        effectiveFrom: CalendarDate(2026, 11, 1),
        requiredMinutesByWeekday: targets,
      );
      expect(schedule.requiredMinutesFor(CalendarDate(2026, 11, 30)), 300);
      expect(schedule.requiredMinutesFor(CalendarDate(2026, 11, 29)), isNull);
    });

    test('normalizes employee UID and keeps an immutable target snapshot', () {
      final sourceTargets = Map<WorkWeekday, int?>.of(targets);
      final schedule = EmployeeWorkSchedule(
        employeeUid: '  employee-1  ',
        effectiveFrom: CalendarDate(2026, 11, 1),
        requiredMinutesByWeekday: sourceTargets,
      );

      sourceTargets[WorkWeekday.monday] = 999;
      expect(schedule.employeeUid, 'employee-1');
      expect(schedule.requiredMinutesFor(CalendarDate(2026, 11, 30)), 300);
      expect(
        () => schedule.requiredMinutesByWeekday[WorkWeekday.monday] = 120,
        throwsUnsupportedError,
      );
    });

    test('requires all weekdays and positive workday targets', () {
      expect(
        () => EmployeeWorkSchedule(
          employeeUid: 'employee-1',
          effectiveFrom: CalendarDate(2026, 11, 1),
          requiredMinutesByWeekday: {WorkWeekday.monday: 300},
        ),
        throwsArgumentError,
      );
      expect(
        () => EmployeeWorkSchedule(
          employeeUid: 'employee-1',
          effectiveFrom: CalendarDate(2026, 11, 1),
          requiredMinutesByWeekday: {...targets, WorkWeekday.monday: 0},
        ),
        throwsArgumentError,
      );
    });
  });

  group('AttendanceEvent validation', () {
    test('normalizes identifiers and rejects non-UTC timestamps', () {
      final event = AttendanceEvent(
        id: '  event-1 ',
        employeeUid: ' employee-1  ',
        eventType: AttendanceEventType.checkIn,
        occurredAtUtc: DateTime.utc(2026, 11, 28, 9),
      );
      expect(event.id, 'event-1');
      expect(event.employeeUid, 'employee-1');
      expect(
        () => AttendanceEvent(
          id: 'event-2',
          employeeUid: 'employee-1',
          eventType: AttendanceEventType.checkOut,
          occurredAtUtc: DateTime(2026, 11, 28, 9),
        ),
        throwsArgumentError,
      );
    });

    test('rejects missing event or employee identifiers', () {
      expect(
        () => AttendanceEvent(
          id: ' ',
          employeeUid: 'employee-1',
          eventType: AttendanceEventType.checkIn,
          occurredAtUtc: DateTime.utc(2026, 11, 28, 9),
        ),
        throwsArgumentError,
      );
    });
  });

  group('AttendanceWorkdaySummary', () {
    test('calculates deficit and overtime', () {
      final shortDay = AttendanceWorkdaySummary(
        employeeUid: 'employee-1',
        workDate: CalendarDate(2026, 11, 28),
        requiredMinutes: 300,
        workedSeconds: 14400,
      );
      final longDay = AttendanceWorkdaySummary(
        employeeUid: 'employee-1',
        workDate: CalendarDate(2026, 11, 29),
        requiredMinutes: 300,
        workedSeconds: 21600,
      );
      expect(shortDay.deficitSeconds, 3600);
      expect(shortDay.overtimeSeconds, 0);
      expect(shortDay.isComplete, isFalse);
      expect(longDay.deficitSeconds, 0);
      expect(longDay.overtimeSeconds, 3600);
      expect(longDay.isComplete, isTrue);
    });

    test('rest day has no deficit and work is additional time', () {
      final summary = AttendanceWorkdaySummary(
        employeeUid: 'employee-1',
        workDate: CalendarDate(2026, 11, 29),
        requiredMinutes: null,
        workedSeconds: 7200,
      );
      expect(summary.isRestDay, isTrue);
      expect(summary.deficitSeconds, 0);
      expect(summary.overtimeSeconds, 7200);
    });
  });

  group('LeaveRequestPeriod', () {
    final date = CalendarDate(2026, 12, 10);

    test('rejects invalid hourly intervals', () {
      expect(
        () => LeaveRequestPeriod.hourly(
          date: date,
          startMinuteOfDay: 600,
          endMinuteOfDay: 600,
        ),
        throwsArgumentError,
      );
      expect(
        () => LeaveRequestPeriod.hourly(
          date: date,
          startMinuteOfDay: -1,
          endMinuteOfDay: 600,
        ),
        throwsArgumentError,
      );
    });

    test('full-day leave overlaps hourly leave on that date', () {
      final fullDay = LeaveRequestPeriod.fullDays(
        dateRange: LeaveDateRange(start: date, end: date),
      );
      final hourly = LeaveRequestPeriod.hourly(
        date: date,
        startMinuteOfDay: 600,
        endMinuteOfDay: 660,
      );
      expect(fullDay.overlaps(hourly), isTrue);
    });

    test('adjacent hourly intervals do not overlap', () {
      final first = LeaveRequestPeriod.hourly(
        date: date,
        startMinuteOfDay: 540,
        endMinuteOfDay: 600,
      );
      final second = LeaveRequestPeriod.hourly(
        date: date,
        startMinuteOfDay: 600,
        endMinuteOfDay: 660,
      );
      expect(first.overlaps(second), isFalse);
    });

    test('overlapping hourly intervals are detected', () {
      final first = LeaveRequestPeriod.hourly(
        date: date,
        startMinuteOfDay: 540,
        endMinuteOfDay: 630,
      );
      final second = LeaveRequestPeriod.hourly(
        date: date,
        startMinuteOfDay: 600,
        endMinuteOfDay: 660,
      );
      expect(first.overlaps(second), isTrue);
    });

    test('allows an hourly interval to end at midnight', () {
      final lastHour = LeaveRequestPeriod.hourly(
        date: date,
        startMinuteOfDay: 1380,
        endMinuteOfDay: 1440,
      );
      final nextDay = LeaveRequestPeriod.hourly(
        date: CalendarDate(2026, 12, 11),
        startMinuteOfDay: 0,
        endMinuteOfDay: 30,
      );
      expect(lastHour.overlaps(nextDay), isFalse);
    });

    test('full-day intervals include their entire final calendar date', () {
      final fullDays = LeaveRequestPeriod.fullDays(
        dateRange: LeaveDateRange(
          start: date,
          end: CalendarDate(2026, 12, 11),
        ),
      );
      final nextDate = LeaveRequestPeriod.hourly(
        date: CalendarDate(2026, 12, 12),
        startMinuteOfDay: 0,
        endMinuteOfDay: 30,
      );
      final finalDate = LeaveRequestPeriod.hourly(
        date: CalendarDate(2026, 12, 11),
        startMinuteOfDay: 1439,
        endMinuteOfDay: 1440,
      );
      expect(fullDays.overlaps(finalDate), isTrue);
      expect(fullDays.overlaps(nextDate), isFalse);
    });
  });

  group('Leave overlap lifecycle', () {

    test('blocking overlap considers lifecycle and mixed period comparison', () {
      final date = CalendarDate(2026, 12, 10);
      final candidate = LeaveRequestPeriod.hourly(
        date: date,
        startMinuteOfDay: 600,
        endMinuteOfDay: 660,
      );
      LeaveRequestRecord record(LeaveRequestDecision decision) =>
          LeaveRequestRecord(
            id: 'request-${decision.name}',
            employeeUid: 'employee-1',
            leaveTypeId: 'type-1',
            leaveTypeNameSnapshot: 'Personal',
            period: LeaveRequestPeriod.fullDays(
              dateRange: LeaveDateRange(start: date, end: date),
            ),
            decision: decision,
            submittedAtUtc: DateTime.utc(2026, 11, 28),
            reviewedAtUtc: decision == LeaveRequestDecision.pending ? null : DateTime.utc(2026, 11, 29),
            reviewedByUid: decision == LeaveRequestDecision.pending ? null : 'owner-1',
            reviewReason: decision == LeaveRequestDecision.pending ? null : 'Reviewed reason',
            reason: 'Personal reason',
          );

      expect(
        hasBlockingLeaveOverlap(
          candidate: candidate,
          existingRequests: [record(LeaveRequestDecision.pending)],
        ),
        isTrue,
      );
      expect(
        hasBlockingLeaveOverlap(
          candidate: candidate,
          existingRequests: [record(LeaveRequestDecision.approved)],
        ),
        isTrue,
      );
      expect(
        hasBlockingLeaveOverlap(
          candidate: candidate,
          existingRequests: [record(LeaveRequestDecision.rejected)],
        ),
        isFalse,
      );
    });
    test('pending and approved block; rejected does not', () {
      expect(leaveRequestBlocksOverlap(LeaveRequestDecision.pending), isTrue);
      expect(leaveRequestBlocksOverlap(LeaveRequestDecision.approved), isTrue);
      expect(leaveRequestBlocksOverlap(LeaveRequestDecision.rejected), isFalse);
    });

    test('requires a non-empty leave reason', () {
      final period = LeaveRequestPeriod.fullDays(
        dateRange: LeaveDateRange(
          start: CalendarDate(2026, 12, 10),
          end: CalendarDate(2026, 12, 10),
        ),
      );
      expect(
        () => LeaveRequestCommand(
          leaveTypeId: 'type-1',
          period: period,
          reason: '   ',
        ),
        throwsArgumentError,
      );
    });
  });

  group('LeaveType validation', () {
    test('normalizes required fields and has no paid/unpaid switch', () {
      final type = LeaveType(
        id: ' leave-type-1 ',
        name: ' Personal ',
        isActive: true,
        createdByUid: ' owner-uid ',
        description: '  Optional details  ',
      );
      expect(type.id, 'leave-type-1');
      expect(type.name, 'Personal');
      expect(type.createdByUid, 'owner-uid');
      expect(type.description, 'Optional details');
      expect(type.isActive, isTrue);
    });

    test('rejects blank required fields', () {
      expect(
        () => LeaveType(
          id: 'type-1',
          name: ' ',
          isActive: true,
          createdByUid: 'owner-uid',
        ),
        throwsArgumentError,
      );
    });
  });

  group('LeaveRequestRecord validation', () {
    final period = LeaveRequestPeriod.fullDays(
      dateRange: LeaveDateRange(
        start: CalendarDate(2026, 12, 10),
        end: CalendarDate(2026, 12, 10),
      ),
    );

    test('requires a reason and UTC submission timestamp', () {
      expect(
        () => LeaveRequestRecord(
          id: 'request-1',
          employeeUid: 'employee-1',
          leaveTypeId: 'type-1',
          leaveTypeNameSnapshot: 'Personal',
          period: period,
          decision: LeaveRequestDecision.pending,
          submittedAtUtc: DateTime.utc(2026, 11, 28),
          reason: '  ',
        ),
        throwsArgumentError,
      );
      expect(
        () => LeaveRequestRecord(
          id: 'request-1',
          employeeUid: 'employee-1',
          leaveTypeId: 'type-1',
          leaveTypeNameSnapshot: 'Personal',
          period: period,
          decision: LeaveRequestDecision.pending,
          submittedAtUtc: DateTime(2026, 11, 28),
          reason: 'Personal reason',
        ),
        throwsArgumentError,
      );
    });
  });

  group('Attendance correction validation', () {
    test('requires an event ID, a non-empty reason, and a UTC requested time', () {
      expect(
        () => AttendanceCorrectionCommand(
          attendanceEventId: 'event-1',
          requestedEventType: AttendanceEventType.checkIn,
          requestedOccurredAtUtc: DateTime.utc(2026, 11, 28, 9),
          reason: '   ',
        ),
        throwsArgumentError,
      );
      expect(
        () => AttendanceCorrectionCommand(
          attendanceEventId: 'event-1',
          requestedEventType: AttendanceEventType.checkIn,
          requestedOccurredAtUtc: DateTime(2026, 11, 28, 9),
          reason: 'Forgot to check in',
        ),
        throwsArgumentError,
      );
      final command = AttendanceCorrectionCommand(
        attendanceEventId: ' event-1 ',
        requestedEventType: AttendanceEventType.checkIn,
        requestedOccurredAtUtc: DateTime.utc(2026, 11, 28, 9),
        reason: '  Forgot to check in  ',
      );
      expect(command.attendanceEventId, 'event-1');
      expect(command.reason, 'Forgot to check in');
    });

    test('does not accept pending as a management decision', () {
      expect(
        () => AttendanceCorrectionReview(
          requestId: 'request-1',
          decision: AttendanceCorrectionDecision.pending,
          reason: 'Still reviewing',
        ),
        throwsArgumentError,
      );
    });
    test('requires a non-empty management decision reason', () {
      expect(
        () => AttendanceCorrectionReview(
          requestId: 'request-1',
          decision: AttendanceCorrectionDecision.rejected,
          reason: ' ',
        ),
        throwsArgumentError,
      );
    });
  });

  group('Leave request validation', () {
    test('trims the mandatory reason and rejects whitespace-only input', () {
      final period = LeaveRequestPeriod.fullDays(
        dateRange: LeaveDateRange(
          start: CalendarDate(2026, 12, 10),
          end: CalendarDate(2026, 12, 10),
        ),
      );
      final command = LeaveRequestCommand(
        leaveTypeId: 'type-1',
        period: period,
        reason: '  Personal reason  ',
      );
      expect(command.leaveTypeId, 'type-1');
      expect(command.reason, 'Personal reason');
      expect(
        () => LeaveRequestCommand(
          leaveTypeId: 'type-1',
          period: period,
          reason: '   ',
        ),
        throwsArgumentError,
      );
    });

    test('does not accept pending as an Owner leave decision', () {
      expect(
        () => LeaveRequestReview(
          requestId: 'leave-1',
          decision: LeaveRequestDecision.pending,
          reason: 'Still reviewing',
        ),
        throwsArgumentError,
      );
    });
    test('requires a non-empty Owner review reason', () {
      expect(
        () => LeaveRequestReview(
          requestId: 'leave-1',
          decision: LeaveRequestDecision.approved,
          reason: ' ',
        ),
        throwsArgumentError,
      );
    });
  });

  test('attendance duration keeps sub-minute precision', () {
    final summary = AttendanceWorkdaySummary(
      employeeUid: 'employee-1',
      workDate: CalendarDate(2026, 11, 28),
      requiredMinutes: 300,
      workedSeconds: 18030,
    );
    expect(summary.overtimeSeconds, 30);
    expect(summary.deficitSeconds, 0);
  });


  test('attendance periods preserve open state and 12-hour management flag', () {
    final open = AttendancePeriod(
      checkInEventId: 'event-in',
      employeeUid: 'employee-1',
      checkInAtUtc: DateTime.utc(2026, 11, 27, 20),
      isOpen: true,
      needsManagementReview: true,
    );
    expect(open.isOpen, isTrue);
    expect(open.needsManagementReview, isTrue);
    expect(open.checkOutAtUtc, isNull);
    expect(open.workedSeconds, isNull);

    expect(
      () => AttendancePeriod(
        checkInEventId: 'event-in',
        employeeUid: 'employee-1',
        checkInAtUtc: DateTime.utc(2026, 11, 27, 20),
        checkOutAtUtc: DateTime.utc(2026, 11, 28, 1),
        isOpen: true,
        needsManagementReview: false,
      ),
      throwsArgumentError,
    );
  });

  test('HR employee identity requires a nonblank existing CODEX UID', () {
    expect(
      () => HrEmployee(uid: ' ', fullName: 'Member', isActive: true),
      throwsArgumentError,
    );
    final employee = HrEmployee(
      uid: ' member-uid ',
      fullName: '  Member One ',
      isActive: true,
    );
    expect(employee.uid, 'member-uid');
    expect(employee.fullName, 'Member One');
  });

  test('weekly schedule targets cannot exceed a full day', () {
    expect(
      () => EmployeeWorkSchedule(
        employeeUid: 'employee-1',
        effectiveFrom: CalendarDate(2026, 11, 28),
        requiredMinutesByWeekday: {
          for (final day in WorkWeekday.values) day: 1441,
        },
      ),
      throwsArgumentError,
    );
  });


  test('reviewed leave records require an audited decision reason', () {
    expect(
      () => LeaveRequestRecord(
        id: 'request-reviewed',
        employeeUid: 'employee-1',
        leaveTypeId: 'type-1',
        leaveTypeNameSnapshot: 'Personal',
        period: LeaveRequestPeriod.fullDays(
          dateRange: LeaveDateRange(
            start: CalendarDate(2026, 11, 28),
            end: CalendarDate(2026, 11, 28),
          ),
        ),
        reason: 'Personal request',
        decision: LeaveRequestDecision.approved,
        submittedAtUtc: DateTime.utc(2026, 11, 28),
      ),
      throwsArgumentError,
    );
  });


  test('attendance correction can be returned for a revised submission', () {
    final review = AttendanceCorrectionReview(
      requestId: ' request-2 ',
      decision: AttendanceCorrectionDecision.revisionRequested,
      reason: 'Please correct the event time.',
    );
    expect(review.requestId, 'request-2');
    expect(review.decision, AttendanceCorrectionDecision.revisionRequested);
    expect(review.reason, 'Please correct the event time.');
  });

}
