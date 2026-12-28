import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:flutter/services.dart';

Future<Uint8List> buildCodexContractDraftPdf({
  required Map<String, dynamic> contract,
  required String clientName,
  required String issueDate,
}) async {
  final regularData = await rootBundle.load('assets/fonts/NotoNaskhArabic-Regular.ttf');
  final boldData = await rootBundle.load('assets/fonts/NotoNaskhArabic-Bold.ttf');
  final regular = pw.Font.ttf(regularData);
  final bold = pw.Font.ttf(boldData);
  final doc = pw.Document(
    title: 'CODEX Contract ${contract['contract_number'] ?? contract['title']}',
    author: 'CODEX',
  );
  final currency = contract['currency']?.toString() ?? 'EGP';
  final value = contract['contract_value'];
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    theme: pw.ThemeData.withFont(base: regular, bold: bold),
    margin: const pw.EdgeInsets.all(38),
    build: (_) => [
      pw.Directionality(textDirection: pw.TextDirection.rtl, child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Container(
            padding: const pw.EdgeInsets.all(20),
            decoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFF0D2340)),
            child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
              pw.Text('CODEX', style: pw.TextStyle(color: PdfColors.white, fontSize: 22, fontWeight: pw.FontWeight.bold)),
              pw.Text('مسودة بيانات عقد', style: pw.TextStyle(color: PdfColors.white, fontSize: 18, fontWeight: pw.FontWeight.bold)),
            ]),
          ),
          pw.SizedBox(height: 26),
          pw.Text(contract['title']?.toString() ?? 'عقد عميل', style: pw.TextStyle(fontSize: 19, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 14),
          _contractPdfRow('رقم العقد', contract['contract_number']?.toString().trim().isNotEmpty == true ? contract['contract_number'].toString() : 'غير محدد', bold, regular),
          _contractPdfRow('العميل', clientName, bold, regular),
          _contractPdfRow('تاريخ إعداد المسودة', issueDate, bold, regular),
          _contractPdfRow('حالة العقد', 'مسودة — غير مفعّل', bold, regular),
          if (value is num) _contractPdfRow('قيمة العقد', '${value.toStringAsFixed(2)} $currency', bold, regular),
          pw.SizedBox(height: 22),
          pw.Text('نطاق الاتفاق ووصفه', style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 8),
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey400), borderRadius: pw.BorderRadius.circular(6)),
            child: pw.Text(
              (contract['description']?.toString().trim().isNotEmpty == true)
                  ? contract['description'].toString()
                  : 'لم يتم إدخال وصف أو نطاق للاتفاق.',
              style: const pw.TextStyle(fontSize: 11, lineSpacing: 4),
            ),
          ),
          pw.SizedBox(height: 32),
          pw.Text('التوقيعات', style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 30),
          pw.Row(children: [
            pw.Expanded(child: pw.Column(children: [
              pw.Container(height: 1, color: PdfColors.grey700),
              pw.SizedBox(height: 7),
              pw.Text('الطرف الأول / CODEX', style: const pw.TextStyle(fontSize: 10)),
            ])),
            pw.SizedBox(width: 35),
            pw.Expanded(child: pw.Column(children: [
              pw.Container(height: 1, color: PdfColors.grey700),
              pw.SizedBox(height: 7),
              pw.Text('الطرف الثاني / العميل', style: const pw.TextStyle(fontSize: 10)),
            ])),
          ]),
          pw.SizedBox(height: 28),
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              color: PdfColor.fromInt(0xFFFFF4DD),
              border: pw.Border.all(color: PdfColors.orange300),
              borderRadius: pw.BorderRadius.circular(5),
            ),
            child: pw.Text(
              'تنبيه: هذا المستند مسودة لعرض بيانات العقد والتوقيعات فقط، ولا يُعد عقدًا قانونيًا نهائيًا أو إثباتًا للتفعيل. يجب مراجعة وإضافة الشروط القانونية والتفصيلية واعتمادها قبل التوقيع.',
              style: const pw.TextStyle(fontSize: 9, lineSpacing: 3),
            ),
          ),
        ],
      )),
    ],
  ));
  return doc.save();
}

pw.Widget _contractPdfRow(String label, String value, pw.Font bold, pw.Font regular) =>
    pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 5),
      child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.SizedBox(width: 145, child: pw.Text(label, style: pw.TextStyle(font: bold, fontSize: 10))),
        pw.Expanded(child: pw.Text(value, style: pw.TextStyle(font: regular, fontSize: 10))),
      ]),
    );
