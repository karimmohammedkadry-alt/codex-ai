import 'package:flutter_test/flutter_test.dart';
import 'package:codex_system/features/hr/domain/hr_records.dart';

void main() {
  group('leaveDateRangesOverlap', () {
    test('detects overlapping inclusive date ranges', () {
      expect(
        leaveDateRangesOverlap(
          firstStart: DateTime(2026, 11, 1),
          firstEnd: DateTime(2026, 11, 5),
          secondStart: DateTime(2026, 11, 5),
          secondEnd: DateTime(2026, 11, 8),
        ),
        isTrue,
      );
    });

    test('allows adjacent non-overlapping date ranges', () {
      expect(
        leaveDateRangesOverlap(
          firstStart: DateTime(2026, 11, 1),
          firstEnd: DateTime(2026, 11, 5),
          secondStart: DateTime(2026, 11, 6),
          secondEnd: DateTime(2026, 11, 8),
        ),
        isFalse,
      );
    });

    test('ignores time components when comparing calendar dates', () {
      expect(
        leaveDateRangesOverlap(
          firstStart: DateTime(2026, 11, 1, 9),
          firstEnd: DateTime(2026, 11, 2, 17),
          secondStart: DateTime(2026, 11, 2, 0, 1),
          secondEnd: DateTime(2026, 11, 3, 12),
        ),
        isTrue,
      );
    });
  });

  test('leave types expose no paid/unpaid switch', () {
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
