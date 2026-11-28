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
