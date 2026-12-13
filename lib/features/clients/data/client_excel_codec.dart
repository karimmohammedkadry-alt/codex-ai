import 'dart:convert';

import 'package:excel_plus/excel_plus.dart';

import '../domain/client.dart';


String excelCellToText(CellValue? value) {
  if (value == null) return '';
  if (value is TextCellValue) return value.value.text ?? '';
  if (value is IntCellValue) return value.value.toString();
  if (value is DoubleCellValue) return value.value.toString();
  if (value is BoolCellValue) return value.value ? 'true' : 'false';
  if (value is DateCellValue) {
    return DateTime(value.year, value.month, value.day).toIso8601String().split('T').first;
  }
  if (value is DateTimeCellValue) return value.asDateTimeLocal().toIso8601String();
  if (value is TimeCellValue) return value.asDuration().toString();
  if (value is FormulaCellValue) return value.formula;
  return value.toString();
}

String normalizeExcelPhone(String raw) {
  final asciiDigits = raw.replaceAllMapped(RegExp(r'[٠-٩۰-۹]'), (match) {
    final rune = match.group(0)?.runes.first;
    if (rune == null) return '';
    return String.fromCharCode(
      rune >= 0x06F0 ? rune - 0x06F0 + 48 : rune - 0x0660 + 48,
    );
  });
  final normalized = asciiDigits.replaceAll(RegExp(r'[^0-9]'), '');
  // Egyptian numbers may be supplied in international form. Convert the
  // country code to the local leading zero for mobile and landline numbers.
  if (normalized.startsWith('0020') &&
      normalized.length >= 12 &&
      normalized.length <= 14) {
    return '0' + normalized.substring(4);
  }
  if (normalized.startsWith('20') &&
      normalized.length >= 10 &&
      normalized.length <= 12) {
    return '0' + normalized.substring(2);
  }
  return normalized;
}

bool isValidExcelPhone(String raw) {
  final normalized = normalizeExcelPhone(raw);
  if (normalized.startsWith('01')) return normalized.length == 11;
  if (normalized.startsWith('02')) return normalized.length == 10;
  if (normalized.startsWith('03')) return normalized.length == 9;
  if (normalized.startsWith('0')) {
    return normalized.length >= 10 && normalized.length <= 11;
  }
  return normalized.length >= 10 && normalized.length <= 13;
}

String normalizeExcelBusinessName(String value) => value
    .trim()
    .replaceAll(RegExp(r'[\u064B-\u065F\u0670]'), '')
    .toLowerCase()
    .replaceAll(RegExp(r'\s+'), ' ')
    .replaceAll('أ', 'ا')
    .replaceAll('إ', 'ا')
    .replaceAll('آ', 'ا')
    .replaceAll('ة', 'ه');

const clientExcelExportHeaders = <String>[
  'Client ID',
  'Name',
  'Company',
  'Phone',
  'Email',
  'Address',
  'Status',
  'Status (Arabic)',
  'Notes',
  'Source',
  'Assigned To User ID',
  'Created By User ID',
  'Custom Fields (JSON)',
  'Import Batch ID',
  'Last Contacted At',
  'Next Follow Up At',
  'Created At',
  'Updated At',
  'Archived',
];

List<String> clientToExcelExportValues(Client client) => <String>[
  client.id,
  client.name,
  client.company,
  client.phone,
  client.email,
  client.address,
  client.status.databaseValue,
  client.statusLabel,
  client.notes,
  client.source ?? '',
  client.assignedToUserId ?? '',
  client.createdByUserId ?? '',
  jsonEncode(client.customFields),
  client.importBatchId ?? '',
  client.lastContactedAt ?? '',
  client.nextFollowUpAt ?? '',
  client.createdAt ?? '',
  client.updatedAt ?? '',
  client.isArchived ? 'true' : 'false',
];
