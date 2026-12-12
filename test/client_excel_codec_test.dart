import 'package:flutter_test/flutter_test.dart';
import 'package:excel/excel.dart';
import 'package:codex_system/features/clients/data/client_excel_codec.dart';
import 'package:codex_system/features/clients/domain/client.dart';

void main() {
  group('Excel import normalization', () {
    test('normalizes Arabic and Persian phone digits', () {
      expect(normalizeExcelPhone('٠١٠ ١٢٣٤ ٥٦٧٨'), '01012345678');
      expect(normalizeExcelPhone('۰۱۰۱۲۳۴۵۶۷۸'), '01012345678');
    });

    test('normalizes Egyptian international phone prefixes', () {
      expect(normalizeExcelPhone('+20 10 1234 5678'), '01012345678');
      expect(normalizeExcelPhone('00201012345678'), '01012345678');
    });

    test('normalizes business names consistently', () {
      expect(
        normalizeExcelBusinessName('  أَكاديمية   النُّور '),
        normalizeExcelBusinessName('اكاديمية النور'),
      );
    });
  });

  group('Excel cell decoding', () {
    test('reads text, numeric, boolean and date cell values safely', () {
      expect(excelCellToText(TextCellValue('01012345678')), '01012345678');
      expect(excelCellToText(IntCellValue(123)), '123');
      expect(excelCellToText(DoubleCellValue(12.5)), '12.5');
      expect(excelCellToText(BoolCellValue(true)), 'true');
      expect(excelCellToText(DateCellValue(year: 2026, month: 12, day: 12)), '2026-12-12');
      expect(excelCellToText(null), '');
    });
  });

  test('preserves separate worksheets in a workbook round trip', () {
    final workbook = Excel.createExcel();
    final clients = workbook['Clients'];
    clients.appendRow([TextCellValue('Name'), TextCellValue('Phone')]);
    clients.appendRow([TextCellValue('عميل'), TextCellValue('01012345678')]);
    final errors = workbook['Import Errors'];
    errors.appendRow([TextCellValue('Row'), TextCellValue('Error')]);
    final bytes = workbook.encode();
    expect(bytes, isNotNull);
    if (bytes == null) return;
    final decoded = Excel.decodeBytes(bytes);
    expect(decoded.tables.keys, contains('Clients'));
    expect(decoded.tables.keys, contains('Import Errors'));
    expect(decoded.tables['Clients']?.rows.length, 2);
  });

  group('Excel export', () {
    test('exports identity, ownership, source and custom fields', () {
      const client = Client(
        id: 'client-1',
        name: 'عميل',
        company: 'شركة',
        phone: '01000000000',
        email: 'a@example.com',
        address: 'القاهرة',
        status: ClientStatus.newLead,
        notes: 'ملاحظة',
        assignedToUserId: 'employee-1',
        createdByUserId: 'owner-1',
        source: 'CODEX Sales Contact Pack',
        customFields: {'lead_id': 'L-1', 'sector': 'Restaurant'},
      );

      final values = clientToExcelExportValues(client);
      expect(values, hasLength(clientExcelExportHeaders.length));
      expect(values[0], 'client-1');
      expect(values[9], 'CODEX Sales Contact Pack');
      expect(values[10], 'employee-1');
      expect(values[11], 'owner-1');
      expect(values[12], contains('"lead_id":"L-1"'));
      expect(values[12], contains('"sector":"Restaurant"'));
      expect(values, hasLength(19));
    });
  });
}
