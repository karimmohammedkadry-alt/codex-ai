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
    final weeklyTargets = <WorkWeekday, int?>{
      WorkWeekday.monday: 300,
      WorkWeekday.tuesday: 420,
      WorkWeekday.wednesday: 240,
      WorkWeekday.thursday: 360,
      WorkWeekday.friday: null,
      WorkWeekday.saturday: 300,
      WorkWeekday.sunday: null,
    };

    test('supports different daily targets and explicit rest days', () {
      final schedule = EmployeeWorkSchedule(
        employeeUid: 'employee-1',
        effectiveFrom: CalendarDate(2026, 11, 1),
        requiredMinutesByWeekday: weeklyTargets,
      );

      expect(schedule.requiredMinutesFor(CalendarDate(2026, 11, 30)), 300);
      expect(schedule.requiredMinutesFor(CalendarDate(2026, 11, 29)), isNull);
    });

    test('requires all seven weekdays and positive workday targets', () {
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
          requiredMinutesByWeekday: {
            ...weeklyTargets,
            WorkWeekday.monday: 0,
          },
        ),
        throwsArgumentError,
      );
    });
  });

  group('AttendanceWorkdaySummary', () {
    test('calculates deficit and overtime independently', () {
      final shortDay = AttendanceWorkdaySummary(
        employeeUid: 'employee-1',
        workDate: CalendarDate(2026, 11, 28),
        requiredMinutes: 300,
        workedMinutes: 240,
      );
      final longDay = AttendanceWorkdaySummary(
        employeeUid: 'employee-1',
        workDate: CalendarDate(2026, 11, 29),
        requiredMinutes: 300,
        workedMinutes: 360,
      );

      expect(shortDay.deficitMinutes, 60);
      expect(shortDay.overtimeMinutes, 0);
      expect(shortDay.isComplete, isFalse);
      expect(longDay.deficitMinutes, 0);
      expect(longDay.overtimeMinutes, 60);
      expect(longDay.isComplete, isTrue);
    });

    test('does not flag a rest day as a deficit and records work as extra', () {
      final summary = AttendanceWorkdaySummary(
        employeeUid: 'employee-1',
        workDate: CalendarDate(2026, 11, 29),
        requiredMinutes: null,
        workedMinutes: 120,
      );

      expect(summary.isRestDay, isTrue);
      expect(summary.deficitMinutes, 0);
      expect(summary.overtimeMinutes, 120);
    });
  });

  group('LeaveRequestPeriod', () {
    final date = CalendarDate(2026, 12, 10);

    test('rejects invalid hourly ranges', () {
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

    test('detects overlap between full-day and hourly leave', () {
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

    test('allows adjacent hourly intervals without overlap', () {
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

    test('detects overlap between hourly intervals on the same day', () {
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
  });

  group('Leave overlap lifecycle', () {
    test('pending and approved block while rejected does not', () {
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

  test('leave type model has no paid/unpaid configuration switch', () {
    const type = LeaveType(
      id: 'leave-type-1',
      name: 'Personal',
      isActive: true,
      createdByUid: 'owner-uid',
    );

    expect(type.name, 'Personal');
    expect(type.isActive, isTrue);
  });
}
