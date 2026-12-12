import 'package:flutter_test/flutter_test.dart';
import 'package:codex_system/core/utils/excel_export_codec.dart';

void main() {
  group('Excel export column mapping', () {
    test('maps employee display labels to actual database keys', () {
      expect(excelExportHeaderValues(employeeExcelColumns).first, 'Employee UID');
      expect(
        excelExportRowValues(employeeExcelColumns, {
          'firebase_uid': 'uid-1',
          'full_name': 'أحمد',
          'username': 'ahmed',
          'role': 'member',
          'job_title': 'Sales',
          'department': 'Sales',
          'is_active': true,
          'created_at': '2026-12-12T10:00:00Z',
          'email': 'private@example.com',
        }),
        ['uid-1', 'أحمد', 'ahmed', 'member', 'Sales', 'Sales', 'true', '2026-12-12T10:00:00Z'],
      );
      expect(employeeExcelColumns.keys, isNot(contains('Email')));
    });

    test('maps finance display labels to real ledger columns', () {
      expect(
        excelExportRowValues(financePaymentExcelColumns, {
          'id': 'payment-1',
          'client_id': 'client-1',
          'amount': 1250.5,
          'currency': 'EGP',
          'payment_type': 'deposit',
          'milestone_name': 'Initial',
          'status': 'paid',
          'created_at': '2026-12-12',
        }),
        ['payment-1', 'client-1', '', '1250.5', 'EGP', 'deposit', 'Initial', 'paid', '', '', '', '', '', '', '2026-12-12', ''],
      );
    });

    test('serializes nested values and converts nulls to empty cells', () {
      expect(
        excelExportRowValues(
          const {'Custom Fields':'custom_fields', 'Notes':'notes'},
          {'custom_fields': {'sector':'restaurant'}, 'notes': null},
        ),
        ['{"sector":"restaurant"}', ''],
      );
    });

    test('maps employee attendance and target columns', () {
      expect(
        excelExportRowValues(attendanceExcelColumns, {
          'id':'attendance-1',
          'employee_uid':'uid-1',
          'work_date':'2026-12-12',
          'check_in_at':'2026-12-12T09:00:00Z',
          'status':'present',
        }).take(5).toList(),
        ['attendance-1','uid-1','2026-12-12','2026-12-12T09:00:00Z',''],
      );
      expect(
        excelExportRowValues(employeeTargetExcelColumns, {
          'id':'target-1',
          'employee_uid':'uid-1',
          'metric_key':'calls',
          'target_value':50,
          'actual_value':42,
        }).take(5).toList(),
        ['target-1','uid-1','calls','',''],
      );
      expect(financeExpenseExcelColumns['Expense Date'], 'expense_date');
      expect(projectFinancialExcelColumns['Contract Amount'], 'contract_amount');
    });
  });
}
