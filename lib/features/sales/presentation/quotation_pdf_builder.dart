import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

Future<Uint8List> buildCodexQuotationPdf({
  required Map<String, dynamic> quote,
  required String clientName,
  required String issueDate,
  required List<Map<String, dynamic>> items,
}) async {
  if (items.isEmpty) throw StateError('Quotation items are unavailable.');
  final regularData = await rootBundle.load('assets/fonts/NotoNaskhArabic-Regular.ttf');
  final boldData = await rootBundle.load('assets/fonts/NotoNaskhArabic-Bold.ttf');
  final regular = pw.Font.ttf(regularData);
  final bold = pw.Font.ttf(boldData);
  final doc = pw.Document(title: 'CODEX Quotation ${quote['quote_number']}', author: 'CODEX');
  final currency = quote['currency']?.toString() ?? 'EGP';
  final fmt = (dynamic value) => (value as num?)?.toStringAsFixed(2) ?? '0.00';
  pw.Widget total(String label, String value, pw.Font font) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 3),
    child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
      pw.Text(label, style: pw.TextStyle(font: font, fontSize: 9)),
      pw.Text(value, style: pw.TextStyle(font: font, fontSize: 9)),
    ]),
  );
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    theme: pw.ThemeData.withFont(base: regular, bold: bold),
    margin: const pw.EdgeInsets.all(34),
    build: (_) => [
      pw.Directionality(textDirection: pw.TextDirection.rtl, child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Container(
            padding: const pw.EdgeInsets.all(18),
            decoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFF0D2340)),
            child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
              pw.Text('CODEX', style: pw.TextStyle(color: PdfColors.white, fontSize: 22, fontWeight: pw.FontWeight.bold)),
              pw.Text('عرض سعر', style: pw.TextStyle(color: PdfColors.white, fontSize: 18, fontWeight: pw.FontWeight.bold)),
            ]),
          ),
          pw.SizedBox(height: 22),
          pw.Text('رقم العرض: ${quote['quote_number']}', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 7),
          pw.Text('العميل: $clientName'),
          pw.Text('تاريخ الإصدار: ${issueDate}'),
          pw.Text('صالح حتى: ${quote['valid_until'] ?? 'غير محدد'}'),
          pw.SizedBox(height: 18),
          pw.Table(
            border: pw.TableBorder.all(color: PdfColors.grey300, width: .6),
            columnWidths: {0: const pw.FlexColumnWidth(4), 1: const pw.FlexColumnWidth(1.2), 2: const pw.FlexColumnWidth(1.6), 3: const pw.FlexColumnWidth(1.8)},
            children: [
              pw.TableRow(decoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFEAF0F7)),
                children: ['الوصف','الكمية','سعر الوحدة','الإجمالي'].map((v) => pw.Padding(
                  padding: const pw.EdgeInsets.all(8),
                  child: pw.Text(v, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10)),
                )).toList()),
              ...items.map((item) => pw.TableRow(children: [
                pw.Padding(padding: const pw.EdgeInsets.all(8), child: pw.Text(item['description']?.toString() ?? '—', style: const pw.TextStyle(fontSize: 9))),
                pw.Padding(padding: const pw.EdgeInsets.all(8), child: pw.Text(item['quantity']?.toString() ?? '0', style: const pw.TextStyle(fontSize: 9))),
                pw.Padding(padding: const pw.EdgeInsets.all(8), child: pw.Text(fmt(item['unit_price']), style: const pw.TextStyle(fontSize: 9))),
                pw.Padding(padding: const pw.EdgeInsets.all(8), child: pw.Text(fmt(item['line_total']), style: const pw.TextStyle(fontSize: 9))),
              ])),
            ],
          ),
          pw.SizedBox(height: 18),
          pw.Align(alignment: pw.Alignment.centerLeft, child: pw.Container(
            width: 230, padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey300), borderRadius: pw.BorderRadius.circular(8)),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
              total('الإجمالي قبل الخصم', '${fmt(quote['subtotal'])} $currency', regular),
              total('الخصم', '${fmt(quote['discount_amount'])} $currency', regular),
              total('الضريبة', '${fmt(quote['tax_amount'])} $currency', regular),
              pw.Divider(color: PdfColors.grey400),
              total('الإجمالي النهائي', '${fmt(quote['total_amount'])} $currency', bold),
            ]),
          )),
          if ((quote['notes'] as String?)?.trim().isNotEmpty == true) ...[
            pw.SizedBox(height: 18), pw.Text('ملاحظات: ${quote['notes']}'),
          ],
          pw.SizedBox(height: 24),
          pw.Text('هذا عرض سعر صادر من CODEX، ويظل خاضعًا للموافقة وتأكيد التعاقد.', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
        ],
      )),
    ],
  ));
  return doc.save();
}
