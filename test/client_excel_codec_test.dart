import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:excel_plus/excel_plus.dart';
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

  test('handles empty and duplicate shared-string entries from Excel files', () async {
    final bytes = base64Decode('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');
    final workbook = await Excel.decodeBytesAsync(bytes);
    final row = workbook['Clients'].rows.first;
    expect(excelCellToText(row[0]?.value), 'Alpha');
    expect(excelCellToText(row[1]?.value), '');
    expect(excelCellToText(row[2]?.value), 'Bravo');
    expect(excelCellToText(row[3]?.value), 'Bravo');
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
