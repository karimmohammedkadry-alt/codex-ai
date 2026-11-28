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

  test('Finance transaction kind values remain backend-compatible', () {
    expect(financeTransactionKindValue(FinanceTransactionKind.income), 'income');
    expect(financeTransactionKindValue(FinanceTransactionKind.expense), 'expense');
    expect(financeTransactionKindValue(FinanceTransactionKind.transfer), 'transfer');
  });
}
