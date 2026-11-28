import 'package:flutter_test/flutter_test.dart';
import 'package:codex_system/features/finance/domain/finance_record.dart';

void main() {
  group('Finance decimal validation', () {
    test('accepts positive decimal strings without floating-point parsing', () {
      expect(isPositiveFinanceDecimal('0.01'), isTrue);
      expect(isPositiveFinanceDecimal('1250.00'), isTrue);
      expect(isPositiveFinanceDecimal('999999999999999999.1234'), isTrue);
    });

    test('rejects zero, negative, malformed and scientific notation values', () {
      for (final value in ['0', '0.00', '-1', '+1', '01', '1,000', '1e3', '.5', '5.', 'abc']) {
        expect(isPositiveFinanceDecimal(value), isFalse, reason: value);
      }
    });

    test('trims surrounding whitespace', () {
      expect(isPositiveFinanceDecimal(' 25.50 '), isTrue);
    });
  });

  group('Finance currency validation', () {
    test('accepts uppercase three-letter ISO-like codes', () {
      for (final value in ['EGP', 'USD', 'EUR', 'SAR']) {
        expect(isFinanceCurrencyCode(value), isTrue, reason: value);
      }
    });

    test('rejects malformed currency codes', () {
      for (final value in ['egp', 'US', 'USDD', '1GP', 'E G']) {
        expect(isFinanceCurrencyCode(value), isFalse, reason: value);
      }
    });
  });

  group('Exact Finance decimal aggregation', () {
    test('adds values with different scales exactly', () {
      expect(sumFinanceDecimalStrings(['12.10', '0.2', '3.005']), '15.305');
    });

    test('handles signed values and normalizes trailing zeros', () {
      expect(sumFinanceDecimalStrings(['10.00', '-2.50', '-1.5']), '6');
      expect(sumFinanceDecimalStrings(['-0.25', '0.10']), '-0.15');
      expect(sumFinanceDecimalStrings(['1.2000']), '1.2');
    });

    test('supports large values without floating-point precision loss', () {
      expect(sumFinanceDecimalStrings(['999999999999999999.99', '0.01']), '1000000000000000000');
    });

    test('returns zero for empty and cancelling values', () {
      expect(sumFinanceDecimalStrings([]), '0');
      expect(sumFinanceDecimalStrings(['1.25', '-1.250']), '0');
    });

    test('rejects malformed decimal strings', () {
      expect(() => sumFinanceDecimalStrings(['1.2', '1e3']), throwsFormatException);
    });
  });

  test('Finance transaction kind values remain backend-compatible', () {
    expect(financeTransactionKindValue(FinanceTransactionKind.income), 'income');
    expect(financeTransactionKindValue(FinanceTransactionKind.expense), 'expense');
    expect(financeTransactionKindValue(FinanceTransactionKind.transfer), 'transfer');
  });
}
