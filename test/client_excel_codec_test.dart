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

    test('accepts only usable normalized phone lengths', () {
      expect(isValidExcelPhone('01012345678'), isTrue);
      expect(isValidExcelPhone('+20 10 1234 5678'), isTrue);
      expect(isValidExcelPhone('٠١٠١٢٣٤٥٦٧٨'), isTrue);
      expect(isValidExcelPhone('022603244'), isFalse);
      expect(isValidExcelPhone('+20 2 0216365'), isFalse);
      expect(isValidExcelPhone(''), isFalse);
    });

    test('normalizes Egyptian international mobile and landline prefixes', () {
      expect(normalizeExcelPhone('+20 10 1234 5678'), '01012345678');
      expect(normalizeExcelPhone('00201012345678'), '01012345678');
      expect(normalizeExcelPhone('+20 2 25198403'), '0225198403');
      expect(normalizeExcelPhone('+20 3 5621319'), '035621319');
      expect(normalizeExcelPhone('+20 95 2256086'), '0952256086');
      expect(isValidExcelPhone('+20 2 25198403'), isTrue);
      expect(isValidExcelPhone('+20 3 5621319'), isTrue);
      expect(isValidExcelPhone('+20 95 2256086'), isTrue);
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
    expect(excelCellToText(row[4]?.value), '');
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

  group('Client WhatsApp contact policy', () {
    const importedUnverified = Client(
      id: 'lead-1',
      name: 'Imported lead',
      company: '',
      phone: '01012345678',
      email: '',
      status: ClientStatus.newLead,
      notes: '',
      source: 'CODEX Sales Contact Pack',
    );

    test('blocks WhatsApp for imported leads until manual verification', () {
      expect(importedUnverified.isImportedLead, isTrue);
      expect(importedUnverified.isPhoneManuallyVerified, isFalse);
      expect(importedUnverified.canUseWhatsApp, isFalse);
    });

    test('allows WhatsApp for an imported lead after manual verification', () {
      const verified = Client(
        id: 'lead-2',
        name: 'Verified lead',
        company: '',
        phone: '01012345678',
        email: '',
        status: ClientStatus.newLead,
        notes: '',
        source: 'CODEX Sales Contact Pack',
        customFields: {'phone_status': 'تم التحقق يدويًا'},
      );
      expect(verified.canUseWhatsApp, isTrue);
    });

    test('allows a valid phone for a non-imported client', () {
      const regular = Client(
        id: 'client-1',
        name: 'Regular client',
        company: '',
        phone: '01012345678',
        email: '',
        status: ClientStatus.newLead,
        notes: '',
      );
      expect(regular.canUseWhatsApp, isTrue);
    });

    test('blocks WhatsApp when the phone number is incomplete', () {
      const incomplete = Client(
        id: 'client-2',
        name: 'Incomplete client',
        company: '',
        phone: '01012',
        email: '',
        status: ClientStatus.newLead,
        notes: '',
      );
      expect(incomplete.hasUsablePhone, isFalse);
      expect(incomplete.canUseWhatsApp, isFalse);
    });
  });

}
