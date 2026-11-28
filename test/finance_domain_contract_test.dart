import 'package:flutter_test/flutter_test.dart';
import 'package:codex_system/features/finance/domain/finance_record.dart';

void main() {
  group('Finance decimal and currency contracts', () {
    test('accepts positive decimal strings without binary floating point', () {
      expect(isPositiveFinanceDecimal('1250'), isTrue);
      expect(isPositiveFinanceDecimal('1250.00'), isTrue);
      expect(isPositiveFinanceDecimal('0.01'), isTrue);
    });

    test('rejects zero, negative, exponent and malformed amounts', () {
      expect(isPositiveFinanceDecimal('0'), isFalse);
      expect(isPositiveFinanceDecimal('0.00'), isFalse);
      expect(isPositiveFinanceDecimal('-1.25'), isFalse);
      expect(isPositiveFinanceDecimal('1e3'), isFalse);
      expect(isPositiveFinanceDecimal('12.3.4'), isFalse);
      expect(isPositiveFinanceDecimal(''), isFalse);
    });

    test('requires uppercase ISO-style three-letter currency code', () {
      expect(isFinanceCurrencyCode('EGP'), isTrue);
      expect(isFinanceCurrencyCode('USD'), isTrue);
      expect(isFinanceCurrencyCode('egp'), isFalse);
      expect(isFinanceCurrencyCode('EG'), isFalse);
      expect(isFinanceCurrencyCode('EGPX'), isFalse);
    });
  });

  group('Finance enum database values', () {
    test('maps transaction kinds', () {
      expect(financeTransactionKindValue(FinanceTransactionKind.income), 'income');
      expect(financeTransactionKindValue(FinanceTransactionKind.expense), 'expense');
      expect(financeTransactionKindValue(FinanceTransactionKind.transfer), 'transfer');
    });

    test('maps invoice lifecycle values', () {
      expect(financeInvoiceStatusValue(FinanceInvoiceStatus.draft), 'draft');
      expect(financeInvoiceStatusValue(FinanceInvoiceStatus.partiallyPaid), 'partially_paid');
      expect(financeInvoiceStatusValue(FinanceInvoiceStatus.cancelled), 'cancelled');
    });
  });
}
