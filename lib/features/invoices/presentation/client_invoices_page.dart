import 'package:flutter/material.dart';
import '../../../core/widgets/codex_loading_skeleton.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:storage_client/storage_client.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import '../../../core/utils/uuid.dart';

Map<String, double> _invoiceTotalsByCurrency(
  Iterable<Map<String, dynamic>> invoices,
  String amountKey,
) {
  final totals = <String, double>{};
  for (final invoice in invoices) {
    final currency = (invoice['currency']?.toString() ?? 'EGP').toUpperCase();
    final amount = (invoice[amountKey] as num?)?.toDouble() ?? 0;
    totals[currency] = (totals[currency] ?? 0) + amount;
  }
  return totals;
}

String _formatInvoiceTotals(Map<String, double> totals) {
  if (totals.isEmpty) return '0.00 EGP';
  final entries = totals.entries.toList()..sort((a, b) => a.key.compareTo(b.key));
  return entries.map((entry) => '${entry.value.toStringAsFixed(2)} ${entry.key}').join(' • ');
}

double? _parseMoneyAmount(String raw) {
  final normalized = raw.trim().replaceAll(',', '.');
  if (normalized.isEmpty) return null;
  final parts = normalized.split('.');
  if (parts.length > 2 ||
      parts.any((part) => part.isEmpty || !RegExp(r'^[0-9]+$').hasMatch(part))) {
    return null;
  }
  if (parts.length == 2 && parts[1].length > 2) return null;
  final amount = double.tryParse(normalized);
  return amount != null && amount.isFinite ? amount : null;
}

bool _isIssuedInvoice(Map<String, dynamic> invoice) =>
    const {'sent', 'partially_paid', 'paid', 'overdue'}.contains(invoice['status']);

class ClientInvoicesPage extends ConsumerStatefulWidget{
 const ClientInvoicesPage({super.key});
 @override ConsumerState<ClientInvoicesPage> createState()=>_ClientInvoicesPageState();
}
class _ClientInvoicesPageState extends ConsumerState<ClientInvoicesPage>{
 late Future<_InvoiceData> _future;
 static const _statuses={'draft':'مسودة','sent':'مرسلة','partially_paid':'مدفوعة جزئيًا','paid':'مدفوعة','overdue':'متأخرة','cancelled':'ملغاة'};
 @override void initState(){super.initState();_future=_load();}
 Future<_InvoiceData> _load()async{
  final db=ref.read(supabaseClientProvider);if(db==null)throw StateError('تعذر الاتصال بالخدمة');
  final r=await Future.wait([
   db.from('client_invoices').select().order('created_at',ascending:false).limit(300),
   db.from('clients').select('id,full_name,company_name,email').order('full_name').limit(1000),
  ]);
  final invoices=(r[0] as List).map((e)=>Map<String,dynamic>.from(e)).toList();
  final clients=(r[1] as List).map((e)=>Map<String,dynamic>.from(e)).toList();
  final invoiceIds=invoices.map((e)=>e['id'] as String).toList();
  final detailRows = invoiceIds.isEmpty
      ? [<dynamic>[], <dynamic>[]]
      : await Future.wait([
          db.from('client_invoice_items')
              .select('invoice_id,description,quantity,unit_price,line_total')
              .inFilter('invoice_id',invoiceIds),
          db.from('client_payments')
              .select('id,invoice_id,amount,currency,payment_method,reference,notes,paid_at,created_by_uid,status')
              .inFilter('invoice_id',invoiceIds)
              .order('paid_at',ascending:false),
        ]);
  final itemRows = detailRows[0];
  final paymentRows = detailRows[1];
  final paymentIds = paymentRows.map((row) => row['id'] as String).toList();
  final evidenceRows = paymentIds.isEmpty
      ? [<dynamic>[], <dynamic>[]]
      : await Future.wait([
          db.from('client_payment_receipts')
              .select('id,payment_id,file_name,storage_path,mime_type,file_size_bytes,created_at')
              .inFilter('payment_id',paymentIds)
              .order('created_at',ascending:false),
          db.from('client_payment_reversals')
              .select('id,payment_id,invoice_id,amount,currency,reason,reference,status,requested_by_uid,reviewed_by_uid,reviewed_at,created_at')
              .inFilter('payment_id',paymentIds)
              .order('created_at',ascending:false),
        ]);
  final receiptRows = evidenceRows[0];
  final reversalRows = evidenceRows[1];
  final itemsByInvoice=<String,List<Map<String,dynamic>>>{};
  for(final row in itemRows){
   final item=Map<String,dynamic>.from(row);
   final id=item['invoice_id'] as String;
   (itemsByInvoice[id] ??= <Map<String,dynamic>>[]).add(item);
  }
  final paymentsByInvoice=<String,List<Map<String,dynamic>>>{};
  for(final row in paymentRows){
   final payment=Map<String,dynamic>.from(row);
   final id=payment['invoice_id'] as String;
   (paymentsByInvoice[id] ??= <Map<String,dynamic>>[]).add(payment);
  }
  final receiptsByPayment=<String,List<Map<String,dynamic>>>{};
  for(final row in receiptRows){
   final receipt=Map<String,dynamic>.from(row);
   final id=receipt['payment_id'] as String;
   (receiptsByPayment[id] ??= <Map<String,dynamic>>[]).add(receipt);
  }
  final reversalsByPayment=<String,List<Map<String,dynamic>>>{};
  for(final row in reversalRows){
   final reversal=Map<String,dynamic>.from(row);
   final id=reversal['payment_id'] as String;
   (reversalsByPayment[id] ??= <Map<String,dynamic>>[]).add(reversal);
  }
  return _InvoiceData(invoices,clients,itemsByInvoice,paymentsByInvoice,receiptsByPayment,reversalsByPayment);
 }
 void _refresh()=>setState(()=>_future=_load());
 String _clientName(_InvoiceData d,String? id){
  for(final c in d.clients){if(c['id']==id){final company=(c['company_name'] as String?)?.trim();return company?.isNotEmpty==true?company!:c['full_name'] as String? ?? 'عميل';}}
  return 'عميل غير معروف';
 }
 Future<void> _create(_InvoiceData d)async{
  final db=ref.read(supabaseClientProvider);final uid=db?.auth.currentUser?.id;if(db==null||uid==null)return;
  if(d.clients.isEmpty){_message('أضف عميلًا أولًا قبل إنشاء فاتورة.');return;}
  final values=await showDialog<Map<String,dynamic>>(context:context,builder:(_)=>_InvoiceDialog(clients:d.clients));
  if(values==null||!mounted)return;
  final items=(values.remove('items') as List).map((item)=>Map<String,dynamic>.from(item as Map)).toList();
  try{
   await db.rpc('create_codex_invoice',params:{
    'p_invoice':{
     'client_id':values['client_id'],
     'invoice_number':values['invoice_number'],
     'currency':values['currency']??'EGP',
     'issue_date':values['issue_date'],
     'due_date':values['due_date'],
     'discount_amount':values['discount_amount']??0,
     'tax_amount':values['tax_amount']??0,
    },
    'p_items':items,
   });
   _refresh();_message('تم إنشاء الفاتورة وبنودها كمسودة في عملية واحدة.');
  }catch(e){_message('تعذر إنشاء الفاتورة: $e');}
 }
 Future<void> _recordPayment(Map<String,dynamic> invoice)async{
  if(!['sent','partially_paid','overdue'].contains(invoice['status'])){
   _message('لا يمكن تسجيل دفعة قبل إرسال الفاتورة.');
   return;
  }
  final values=await showDialog<Map<String,dynamic>>(context:context,builder:(_)=>_PaymentDialog(balance:((invoice['total_amount'] as num?)?.toDouble()??0)-((invoice['paid_amount'] as num?)?.toDouble()??0)));
  if(values==null||!mounted)return;
  final db=ref.read(supabaseClientProvider);if(db==null)return;
  try{
   await db.rpc('record_client_invoice_payment',params:{
    'p_invoice_id':invoice['id'],'p_amount':values['amount'],'p_payment_method':values['payment_method'],
    'p_reference':values['reference'],'p_notes':values['notes'],
   });
   _refresh();_message('تم تسجيل الدفعة وتحديث رصيد الفاتورة.');
  }catch(e){_message('تعذر تسجيل الدفعة: $e');}
 }
 Future<void> _uploadReceipt(Map<String,dynamic> payment) async {
  final db=ref.read(supabaseClientProvider);
  final uid=db?.auth.currentUser?.id;
  if(db==null||uid==null)return;
  final policy=ref.read(accessPolicyProvider).valueOrNull;
  if(policy?.allows(CodexPermission.manageFinance)!=true)return;
  try{
   final file=await FilePicker.pickFile(type:FileType.custom,allowedExtensions:['pdf','png','jpg','jpeg']);
   if(file==null)return;
   final bytes=await file.readAsBytes();
   if(bytes.isEmpty||bytes.length>10*1024*1024)throw Exception('حجم الإيصال يجب أن يكون أقل من 10 ميجابايت.');
   final ext=(file.extension??'').toLowerCase();
   final mime=ext=='pdf'?'application/pdf':(ext=='png'?'image/png':'image/jpeg');
   final safeName=file.name.split('/').last.split(String.fromCharCode(92)).last.replaceAll(RegExp(r'[^A-Za-z0-9._-]'),'_');
   final path='${payment['id']}/${generateUuidV4()}_$safeName';
   await db.storage.from('codex-payment-receipts').uploadBinary(path,bytes,fileOptions:FileOptions(contentType:mime,upsert:false));
   try{
    await db.from('client_payment_receipts').insert({
     'payment_id':payment['id'],'file_name':file.name,'storage_path':path,
     'mime_type':mime,'file_size_bytes':bytes.length,'uploaded_by_uid':uid,
    });
   }catch(_){
    await db.storage.from('codex-payment-receipts').remove([path]);
    rethrow;
   }
   _refresh();_message('تم حفظ الإيصال وربطه بالدفعة.');
  }catch(e){_message('تعذر رفع الإيصال: $e');}
 }

 Future<void> _openReceipt(Map<String,dynamic> receipt) async {
  final db=ref.read(supabaseClientProvider);if(db==null)return;
  try{
   final url=await db.storage.from('codex-payment-receipts').createSignedUrl(receipt['storage_path'] as String,300);
   await launchUrl(Uri.parse(url),mode:LaunchMode.externalApplication);
  }catch(e){_message('تعذر فتح الإيصال: $e');}
 }

 Future<void> _requestReversal(Map<String,dynamic> payment,_InvoiceData data) async {
  final existing=data.reversalsByPayment[payment['id']]??const <Map<String,dynamic>>[];
  final reserved=existing.where((r)=>['pending','completed'].contains(r['status']))
      .fold<double>(0,(sum,r)=>sum+((r['amount'] as num?)?.toDouble()??0));
  final paid=(payment['amount'] as num?)?.toDouble()??0;
  final remaining=(paid-reserved).clamp(0.0,paid).toDouble();
  if(remaining<=0){_message('تم حجز أو عكس كامل قيمة هذه الدفعة بالفعل.');return;}
  final values=await showDialog<Map<String,dynamic>>(context:context,builder:(_)=>_ReversalDialog(remaining:remaining));
  if(values==null||!mounted)return;
  final db=ref.read(supabaseClientProvider);if(db==null)return;
  try{
   await db.rpc('request_codex_payment_reversal',params:{
    'p_payment_id':payment['id'],'p_amount':values['amount'],
    'p_reason':values['reason'],'p_reference':values['reference'],
   });
   _refresh();
   _message('تم تسجيل طلب عكس القيد الداخلي للمراجعة. لن يتغير رصيد الفاتورة قبل اعتماده، ولن يتم تنفيذ أي تحويل مالي خارجي.');
  }catch(e){_message('تعذر تسجيل طلب عكس القيد: $e');}
 }

 Future<void> _reviewReversal(Map<String,dynamic> reversal,String decision) async {
  final db=ref.read(supabaseClientProvider);if(db==null)return;
  try{
   await db.rpc('review_codex_payment_reversal',params:{'p_reversal_id':reversal['id'],'p_decision':decision});
   _refresh();
   _message(decision=='approved'?'تم اعتماد عكس القيد الداخلي وتحديث رصيد الفاتورة. لم يتم تنفيذ رد مالي خارجي.':'تم رفض طلب عكس القيد الداخلي.');
  }catch(e){_message('تعذر مراجعة عكس القيد: $e');}
 }

 Future<void> _setStatus(Map<String,dynamic> invoice,String status)async{
  final current=invoice['status'] as String? ?? 'draft';
  final paidAmount = (invoice['paid_amount'] as num?)?.toDouble() ?? 0;
  final allowed=(status=='sent' && current=='draft') ||
    (status=='cancelled' && ['draft','sent','overdue'].contains(current) && paidAmount <= 0);
  if(!allowed){_message('تغيير الحالة غير مسموح من الحالة الحالية.');return;}
  final db=ref.read(supabaseClientProvider);if(db==null)return;
  try{final updated=await db.from('client_invoices').update({'status':status,'updated_at':DateTime.now().toUtc().toIso8601String()}).eq('id',invoice['id']).select('id').maybeSingle();if(updated==null){_message('لم يتم تحديث الفاتورة؛ قد لا تملك الصلاحية أو أن السجل لم يعد موجودًا.');return;}_refresh();}
  catch(e){_message('تعذر تحديث حالة الفاتورة: $e');}
 }

 Future<void> _shareInvoicePdf(Map<String,dynamic> invoice,_InvoiceData data) async {
  Map<String,dynamic>? client;
  for(final row in data.clients){if(row['id']==invoice['client_id']){client=row;break;}}
  final items = data.itemsByInvoice[invoice['id']] ?? const <Map<String, dynamic>>[];
  try {
   final regularData = await rootBundle.load('assets/fonts/NotoNaskhArabic-Regular.ttf');
   final boldData = await rootBundle.load('assets/fonts/NotoNaskhArabic-Bold.ttf');
   final regular = pw.Font.ttf(regularData);
   final bold = pw.Font.ttf(boldData);
   final doc = pw.Document(title: 'CODEX Invoice ${invoice['invoice_number']}', author: 'CODEX SYSTEM');
   final currency = invoice['currency']?.toString() ?? 'EGP';
   final fmt = (dynamic value) => (value as num?)?.toStringAsFixed(2) ?? '0.00';
   doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    theme: pw.ThemeData.withFont(base: regular, bold: bold),
    margin: const pw.EdgeInsets.all(34),
    build: (context) => [
     pw.Directionality(
      textDirection: pw.TextDirection.rtl,
      child: pw.Column(
       crossAxisAlignment: pw.CrossAxisAlignment.stretch,
       children: [
        pw.Container(
         padding: const pw.EdgeInsets.all(18),
         decoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFF0D2340)),
         child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
           pw.Text('CODEX',style: pw.TextStyle(color: PdfColors.white,fontSize: 22,fontWeight: pw.FontWeight.bold)),
           pw.Text('فاتورة عميل',style: pw.TextStyle(color: PdfColors.white,fontSize: 18,fontWeight: pw.FontWeight.bold)),
          ],
         ),
        ),
        pw.SizedBox(height: 22),
        pw.Text('رقم الفاتورة: ${invoice['invoice_number']}',style: pw.TextStyle(fontSize: 14,fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 7),
        pw.Text('العميل: ${client?['company_name'] ?? client?['full_name'] ?? 'غير معروف'}'),
        if ((client?['email'] as String? ?? '').isNotEmpty) pw.Text('البريد الإلكتروني: ${client?['email']}'),
        pw.Text('تاريخ الإصدار: ${invoice['issue_date'] ?? '—'}'),
        pw.Text('تاريخ الاستحقاق: ${invoice['due_date'] ?? '—'}'),
        pw.SizedBox(height: 18),
        pw.Table(
         border: pw.TableBorder.all(color: PdfColors.grey300,width: .6),
         columnWidths: {
          0: const pw.FlexColumnWidth(4),
          1: const pw.FlexColumnWidth(1.2),
          2: const pw.FlexColumnWidth(1.6),
          3: const pw.FlexColumnWidth(1.8),
         },
         children: [
          pw.TableRow(
           decoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFEAF0F7)),
           children: ['الوصف','الكمية','سعر الوحدة','الإجمالي'].map((v)=>pw.Padding(
            padding: const pw.EdgeInsets.all(8),
            child: pw.Text(v,style: pw.TextStyle(fontWeight: pw.FontWeight.bold,fontSize: 10)),
           )).toList(),
          ),
          ...items.map((item)=>pw.TableRow(children:[
           pw.Padding(padding:const pw.EdgeInsets.all(8),child:pw.Text(item['description']?.toString() ?? '—',style:const pw.TextStyle(fontSize:9))),
           pw.Padding(padding:const pw.EdgeInsets.all(8),child:pw.Text(item['quantity']?.toString() ?? '0',style:const pw.TextStyle(fontSize:9))),
           pw.Padding(padding:const pw.EdgeInsets.all(8),child:pw.Text(fmt(item['unit_price']),style:const pw.TextStyle(fontSize:9))),
           pw.Padding(padding:const pw.EdgeInsets.all(8),child:pw.Text(fmt(item['line_total']),style:const pw.TextStyle(fontSize:9))),
          ])),
         ],
        ),
        pw.SizedBox(height: 18),
        pw.Align(
         alignment: pw.Alignment.centerLeft,
         child: pw.Container(
          width: 230,
          padding: const pw.EdgeInsets.all(12),
          decoration: pw.BoxDecoration(
           border: pw.Border.all(color: PdfColors.grey300),
           borderRadius: pw.BorderRadius.circular(8),
          ),
          child: pw.Column(
           crossAxisAlignment: pw.CrossAxisAlignment.stretch,
           children: [
            _pdfTotalRow('الإجمالي قبل الخصم', '${fmt(invoice['subtotal'])} $currency', regular),
            _pdfTotalRow('الخصم', '${fmt(invoice['discount_amount'])} $currency', regular),
            _pdfTotalRow('الضريبة', '${fmt(invoice['tax_amount'])} $currency', regular),
            pw.Divider(color: PdfColors.grey400),
            _pdfTotalRow('الإجمالي النهائي', '${fmt(invoice['total_amount'])} $currency', bold),
            _pdfTotalRow('المدفوع', '${fmt(invoice['paid_amount'])} $currency', regular),
            _pdfTotalRow('المتبقي', '${fmt(((invoice['total_amount'] as num?)?.toDouble() ?? 0)-((invoice['paid_amount'] as num?)?.toDouble() ?? 0))} $currency', bold),
           ],
          ),
         ),
        ),
        pw.SizedBox(height: 24),
        pw.Text('تم إنشاء هذه الفاتورة من خلال CODEX SYSTEM.',style:const pw.TextStyle(fontSize:9,color:PdfColors.grey700)),
       ],
      ),
     ),
    ],
   ));
   await Printing.sharePdf(bytes: await doc.save(), filename: 'CODEX-${invoice['invoice_number']}.pdf');
  } catch(error) {
   _message('تعذر إنشاء أو مشاركة ملف PDF: $error');
  }
 }

 pw.Widget _pdfTotalRow(String label,String value,pw.Font font) => pw.Padding(
  padding: const pw.EdgeInsets.symmetric(vertical:4),
  child: pw.Row(
   mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
   children: [
    pw.Text(label,style:pw.TextStyle(font:font,fontSize:9)),
    pw.Text(value,style:pw.TextStyle(font:font,fontSize:9)),
   ],
  ),
 );

 void _message(String s){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s)));}
 @override Widget build(BuildContext context){
  final policy=ref.watch(accessPolicyProvider).valueOrNull;
  final canManage=policy?.allows(CodexPermission.manageFinance)??false;
  return Directionality(textDirection:Directionality.of(context),child:Scaffold(
   appBar:AppBar(title:const Text('فواتير العملاء'),actions:[IconButton(onPressed:_refresh,icon:const Icon(Icons.refresh),tooltip:'تحديث')]),
   floatingActionButton:canManage?FloatingActionButton.extended(onPressed:()async{final d=await _future;if(mounted)_create(d);},icon:const Icon(Icons.add),label:const Text('فاتورة جديدة')):null,
   body:FutureBuilder<_InvoiceData>(future:_future,builder:(context,snap){
    if(snap.connectionState==ConnectionState.waiting)return const CodexLoadingSkeleton();
    if(snap.hasError)return const Center(child:Text('تعذر تحميل الفواتير الآن. حاول مرة أخرى.'));
    final d=snap.data!;
    // Drafts are not issued receivables; cancelled invoices are excluded
    // from collection KPIs and remain visible in the invoice register.
    final issuedInvoices = d.invoices.where(_isIssuedInvoice).toList();
    final totalByCurrency = _invoiceTotalsByCurrency(issuedInvoices, 'total_amount');
    final paidByCurrency = _invoiceTotalsByCurrency(issuedInvoices, 'paid_amount');
    final outstandingByCurrency = <String, double>{
      for (final currency in {...totalByCurrency.keys, ...paidByCurrency.keys})
        currency: (totalByCurrency[currency] ?? 0) - (paidByCurrency[currency] ?? 0),
    };
    var searchQuery = '';
    var statusFilter = 'all';
    return StatefulBuilder(builder: (context, setLocalState) {
     final normalized = searchQuery.trim().toLowerCase();
     final visibleInvoices = d.invoices.where((invoice) {
      final status = invoice['status'] as String? ?? '';
      final clientName = _clientName(d, invoice['client_id'] as String?);
      final number = invoice['invoice_number']?.toString().toLowerCase() ?? '';
      final matchesSearch = normalized.isEmpty || number.contains(normalized) ||
          clientName.toLowerCase().contains(normalized) || status.toLowerCase().contains(normalized);
      return matchesSearch && (statusFilter == 'all' || status == statusFilter);
     }).toList();
     return ListView(padding:const EdgeInsets.all(16),children:[
     const _InvoicesHero(),
     const SizedBox(height:12),
     LayoutBuilder(builder:(context,constraints){
      final columns = constraints.maxWidth >= 760 ? 3 : constraints.maxWidth >= 390 ? 2 : 1;
      final gap = 8.0;
      final itemWidth = (constraints.maxWidth - gap * (columns - 1)) / columns;
      return Wrap(spacing:gap,runSpacing:gap,children:[
       SizedBox(width:itemWidth,child:_InvoiceMetric('قيمة الفواتير المرسلة',_formatInvoiceTotals(totalByCurrency))),
       SizedBox(width:itemWidth,child:_InvoiceMetric('المحصّل من المرسل',_formatInvoiceTotals(paidByCurrency))),
       SizedBox(width:itemWidth,child:_InvoiceMetric('المتبقي من المرسل',_formatInvoiceTotals(outstandingByCurrency))),
      ]);
     }),
     const Padding(
      padding: EdgeInsets.only(top:6),
      child: Text('مؤشرات التحصيل تخص الفواتير المرسلة فقط؛ المسودات والملغاة مستبعدة، وكل عملة معروضة منفصلة.', style: TextStyle(fontSize:11,color:Colors.grey)),
     ),
     const SizedBox(height:12),
     TextField(
      onChanged:(value)=>setLocalState(()=>searchQuery=value),
      textDirection:Directionality.of(context),
      decoration:const InputDecoration(prefixIcon:Icon(Icons.search_rounded),hintText:'ابحث برقم الفاتورة أو اسم العميل'),
     ),
     const SizedBox(height:8),
     Wrap(spacing:8,runSpacing:8,children:[
      for(final option in const [('all','الكل'),('draft','مسودة'),('sent','مرسلة'),('partially_paid','مدفوعة جزئيًا'),('overdue','متأخرة'),('paid','مدفوعة'),('cancelled','ملغاة')])
       ChoiceChip(label:Text(option.$2),selected:statusFilter==option.$1,onSelected:(_)=>setLocalState(()=>statusFilter=option.$1)),
     ]),
     const SizedBox(height:10),
     if(d.invoices.isEmpty)const Padding(padding:EdgeInsets.all(28),child:Center(child:Text('لا توجد فواتير مسجلة بعد.')))
     else if(visibleInvoices.isEmpty)const Padding(padding:EdgeInsets.all(28),child:Center(child:Text('لا توجد فواتير تطابق البحث أو التصفية.'))),
     for(final invoice in visibleInvoices)
      Card(
       elevation: 0,
       margin: const EdgeInsets.symmetric(vertical: 6),
       clipBehavior: Clip.antiAlias,
       shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant.withOpacity(.72)),
       ),
       child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
       Row(children:[
        Expanded(child:Text(invoice['invoice_number'] as String? ?? 'فاتورة',style:const TextStyle(fontWeight:FontWeight.w900,fontSize:14))),
        Chip(
         visualDensity: VisualDensity.compact,
         side: BorderSide.none,
         backgroundColor: Theme.of(context).colorScheme.primaryContainer.withOpacity(.72),
         label:Text(_statuses[invoice['status']]??invoice['status'],style:TextStyle(color:Theme.of(context).colorScheme.onPrimaryContainer,fontWeight:FontWeight.w700)),
        ),
       ]),
       Text(_clientName(d,invoice['client_id'] as String?)),
       const SizedBox(height:6),
       Text('الإجمالي: ${invoice['total_amount']} ${invoice['currency']} • المدفوع: ${invoice['paid_amount']} • المتبقي: ${(((invoice['total_amount'] as num?)?.toDouble()??0)-((invoice['paid_amount'] as num?)?.toDouble()??0)).toStringAsFixed(2)}'),
       Text('تاريخ الاستحقاق: ${invoice['due_date']??'غير محدد'}',style:Theme.of(context).textTheme.bodySmall),
       ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: Text('تفاصيل البنود (${d.itemsByInvoice[invoice['id']]?.length ?? 0})'),
        children: (d.itemsByInvoice[invoice['id']] ?? []).map((item)=>ListTile(
         dense:true,
         contentPadding:EdgeInsets.zero,
         title:Text(item['description']?.toString() ?? 'بند'),
         subtitle:Text('الكمية: ${item['quantity']} × سعر الوحدة: ${item['unit_price']}'),
         trailing:Text((item['line_total'] ?? ((item['quantity'] as num)* (item['unit_price'] as num))).toString()),
        )).toList(),
       ),
       ExpansionTile(
        tilePadding: EdgeInsets.zero,
        leading: const Icon(Icons.receipt_long_outlined),
        title: Text('سجل التحصيل (${d.paymentsByInvoice[invoice['id']]?.length ?? 0} دفعة)'),
        children: (d.paymentsByInvoice[invoice['id']] ?? []).map((payment) {
         final paidAt = DateTime.tryParse(payment['paid_at']?.toString() ?? '')?.toLocal();
         final dateLabel = paidAt == null ? 'تاريخ غير متاح' : '${paidAt.day}/${paidAt.month}/${paidAt.year} • ${paidAt.hour.toString().padLeft(2, '0')}:${paidAt.minute.toString().padLeft(2, '0')}';
         final receipts=d.receiptsByPayment[payment['id']]??const <Map<String,dynamic>>[];
         final reversals=d.reversalsByPayment[payment['id']]??const <Map<String,dynamic>>[];
         return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          ListTile(
           dense:true,contentPadding:EdgeInsets.zero,leading:const Icon(Icons.payments_outlined),
           title:Text('${payment['amount']} ${payment['currency']??invoice['currency']}'),
           subtitle:Text([
            dateLabel,_paymentMethodLabel(payment['payment_method']?.toString()),
            if((payment['reference']?.toString()??'').trim().isNotEmpty)'مرجع: ${payment['reference']}',
            if((payment['notes']?.toString()??'').trim().isNotEmpty)payment['notes'].toString(),
           ].join(' • ')),
          ),
          Wrap(spacing:6,runSpacing:4,children:[
           if(canManage)TextButton.icon(onPressed:()=>_uploadReceipt(payment),icon:const Icon(Icons.attach_file),label:Text('إرفاق إيصال (${receipts.length})')),
           if(canManage && payment['status']=='paid')TextButton.icon(onPressed:()=>_requestReversal(payment,d),icon:const Icon(Icons.undo),label:const Text('طلب عكس قيد داخلي')),
          ]),
          ...receipts.map((receipt)=>ListTile(
           dense:true,contentPadding:const EdgeInsetsDirectional.only(start:28),
           leading:const Icon(Icons.picture_as_pdf_outlined),
           title:Text(receipt['file_name']?.toString()??'إيصال'),
           subtitle:Text('${((receipt['file_size_bytes'] as num?)??0)~/1024} KB • ${receipt['mime_type']}'),
           trailing:IconButton(onPressed:()=>_openReceipt(receipt),icon:const Icon(Icons.open_in_new),tooltip:'فتح الإيصال'),
          )),
          ...reversals.map((reversal){
           final status=reversal['status'] as String? ?? 'pending';
           final statusLabel=status=='pending'?'قيد المراجعة':status=='completed'?'مكتمل':'مرفوض';
           return Card(
            margin:const EdgeInsetsDirectional.only(start:24,bottom:6),
            child:ListTile(
             dense:true,
             title:Text('عكس قيد ${reversal['amount']} ${reversal['currency']??invoice['currency']} • $statusLabel'),
             subtitle:Text(reversal['reason']?.toString()??'—'),
             trailing:canManage&&status=='pending'?Wrap(children:[
              IconButton(onPressed:()=>_reviewReversal(reversal,'approved'),icon:const Icon(Icons.check_circle_outline),tooltip:'اعتماد'),
              IconButton(onPressed:()=>_reviewReversal(reversal,'rejected'),icon:const Icon(Icons.cancel_outlined),tooltip:'رفض'),
             ]):null,
            ),
           );
          }),
          const Divider(height:18),
         ]);
        }).toList(),
       ),
       Wrap(spacing:6,children:[
        TextButton.icon(
         onPressed:()=>_shareInvoicePdf(invoice,d),
         icon:const Icon(Icons.picture_as_pdf_outlined),
         label:const Text('مشاركة PDF'),
        ),
        if(canManage && ['sent','partially_paid','overdue'].contains(invoice['status']))
         TextButton.icon(onPressed:()=>_recordPayment(invoice),icon:const Icon(Icons.payments_outlined),label:const Text('تسجيل دفعة')),
        if(canManage && ['draft','sent','partially_paid','overdue'].contains(invoice['status']))
         PopupMenuButton<String>(
          onSelected:(v)=>_setStatus(invoice,v),
          itemBuilder:(_)=>[
           if(invoice['status']=='draft') const PopupMenuItem(value:'sent',child:Text('إرسال الفاتورة')),
           if(['draft','sent','overdue'].contains(invoice['status']) &&
              ((invoice['paid_amount'] as num?)?.toDouble() ?? 0) <= 0)
            const PopupMenuItem(value:'cancelled',child:Text('إلغاء الفاتورة')),
          ],
          child:const Padding(padding:EdgeInsets.all(8),child:Text('تغيير الحالة')),
         ),
       ]),
      ]))),
    ]); });
   }),
  ));
 }
}
String _paymentMethodLabel(String? method) => switch(method) {
  'cash' => 'نقدًا',
  'bank_transfer' => 'تحويل بنكي',
  'instapay' => 'إنستاباي',
  'card' => 'بطاقة',
  'other' => 'أخرى',
  _ => 'طريقة غير محددة',
};

class _InvoiceData {
  const _InvoiceData(this.invoices, this.clients, this.itemsByInvoice, this.paymentsByInvoice, this.receiptsByPayment, this.reversalsByPayment);
  final List<Map<String, dynamic>> invoices, clients;
  final Map<String, List<Map<String, dynamic>>> itemsByInvoice, paymentsByInvoice, receiptsByPayment, reversalsByPayment;
}
class _InvoiceMetric extends StatelessWidget{const _InvoiceMetric(this.label,this.value);final String label,value;@override Widget build(BuildContext context)=>Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(value,style:const TextStyle(fontWeight:FontWeight.w900)),Text(label,style:Theme.of(context).textTheme.bodySmall)])));}
class _InvoiceLineDraft {
  _InvoiceLineDraft() {
    quantity.text = '1';
    unitPrice.text = '0';
  }
  final description = TextEditingController();
  final quantity = TextEditingController();
  final unitPrice = TextEditingController();
  void dispose() {
    description.dispose();
    quantity.dispose();
    unitPrice.dispose();
  }
}

class _InvoiceDialog extends StatefulWidget {
  const _InvoiceDialog({required this.clients});
  final List<Map<String,dynamic>> clients;
  @override
  State<_InvoiceDialog> createState() => _InvoiceDialogState();
}

class _InvoiceDialogState extends State<_InvoiceDialog> {
  final _number = TextEditingController();
  final _discount = TextEditingController(text: '0');
  final _tax = TextEditingController(text: '0');
  final List<_InvoiceLineDraft> _lines = [_InvoiceLineDraft()];
  late String _client;
  String _currency = 'EGP';
  DateTime _due = DateTime.now().add(const Duration(days: 14));

  @override
  void initState() {
    super.initState();
    _client = widget.clients.first['id'] as String;
    _number.text = 'INV-${DateTime.now().millisecondsSinceEpoch}';
  }

  @override
  void dispose() {
    _number.dispose();
    _discount.dispose();
    _tax.dispose();
    for (final line in _lines) {
      line.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: Directionality.of(context),
    child: AlertDialog(
      title: const Text('إنشاء فاتورة'),
      content: SizedBox(
        width: MediaQuery.sizeOf(context).width < 600 ? MediaQuery.sizeOf(context).width * .78 : 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: _number, decoration: const InputDecoration(labelText: 'رقم الفاتورة')),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _client,
                decoration: const InputDecoration(labelText: 'العميل'),
                items: widget.clients.map((c) => DropdownMenuItem(
                  value: c['id'] as String,
                  child: Text((c['company_name'] as String?)?.trim().isNotEmpty == true
                    ? c['company_name'] as String
                    : c['full_name'] as String? ?? 'عميل'),
                )).toList(),
                onChanged: (v) => setState(() => _client = v ?? _client),
              ),
              const SizedBox(height: 14),
              Row(children: [
                const Expanded(child: Text('بنود الفاتورة', style: TextStyle(fontWeight: FontWeight.w900))),
                TextButton.icon(
                  onPressed: () => setState(() => _lines.add(_InvoiceLineDraft())),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('إضافة بند'),
                ),
              ]),
              ..._lines.asMap().entries.map((entry) {
                final index = entry.key;
                final line = entry.value;
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(children: [
                      Row(children: [
                        Expanded(child: Text('البند ${index + 1}', style: const TextStyle(fontWeight: FontWeight.w800))),
                        if (_lines.length > 1)
                          IconButton(
                            tooltip: 'حذف البند',
                            onPressed: () => setState(() {
                              _lines.removeAt(index).dispose();
                            }),
                            icon: const Icon(Icons.delete_outline, color: Colors.red),
                          ),
                      ]),
                      TextField(
                        controller: line.description,
                        decoration: const InputDecoration(labelText: 'وصف الخدمة أو المنتج'),
                      ),
                      const SizedBox(height: 8),
                      Row(children: [
                        Expanded(child: TextField(
                          controller: line.quantity,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(labelText: 'الكمية'),
                        )),
                        const SizedBox(width: 8),
                        Expanded(child: TextField(
                          controller: line.unitPrice,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(labelText: 'سعر الوحدة'),
                        )),
                      ]),
                    ]),
                  ),
                );
              }),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: TextField(
                  controller: _discount,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'الخصم الإجمالي'),
                )),
                const SizedBox(width: 8),
                Expanded(child: TextField(
                  controller: _tax,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'الضريبة الإجمالية'),
                )),
              ]),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _currency,
                decoration: const InputDecoration(labelText: 'العملة'),
                items: const [
                  DropdownMenuItem(value: 'EGP', child: Text('EGP')),
                  DropdownMenuItem(value: 'USD', child: Text('USD')),
                  DropdownMenuItem(value: 'SAR', child: Text('SAR')),
                ],
                onChanged: (v) => setState(() => _currency = v ?? 'EGP'),
              ),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('تاريخ الاستحقاق'),
                subtitle: Text('${_due.day}/${_due.month}/${_due.year}'),
                trailing: TextButton(
                  onPressed: () async {
                    final date = await showDatePicker(
                      context: context,
                      initialDate: _due,
                      firstDate: DateTime.now().subtract(const Duration(days: 365)),
                      lastDate: DateTime.now().add(const Duration(days: 3650)),
                    );
                    if (date != null) setState(() => _due = date);
                  },
                  child: const Text('تغيير'),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        FilledButton(
          onPressed: () {
            final discount = double.tryParse(_discount.text.trim());
            final tax = double.tryParse(_tax.text.trim());
            if (_number.text.trim().isEmpty || discount == null || tax == null ||
                discount < 0 || tax < 0) return;
            final items = <Map<String,dynamic>>[];
            var subtotal = 0.0;
            for (final line in _lines) {
              final description = line.description.text.trim();
              final quantity = double.tryParse(line.quantity.text.trim());
              final unitPrice = double.tryParse(line.unitPrice.text.trim());
              if (description.isEmpty || description.length > 500 ||
                  quantity == null || quantity <= 0 ||
                  unitPrice == null || unitPrice < 0) return;
              subtotal += quantity * unitPrice;
              // line_total is a generated database column and must not be inserted.
              items.add({
                'description': description,
                'quantity': quantity,
                'unit_price': unitPrice,
              });
            }
            if (discount > subtotal) return;
            final total = subtotal - discount + tax;
            Navigator.pop(context, <String,dynamic>{
              'client_id': _client,
              'invoice_number': _number.text.trim(),
              'status': 'draft',
              'currency': _currency,
              'issue_date': DateTime.now().toIso8601String().substring(0, 10),
              'due_date': _due.toIso8601String().substring(0, 10),
              'subtotal': subtotal,
              'discount_amount': discount,
              'tax_amount': tax,
              'total_amount': total,
              'paid_amount': 0,
              'items': items,
            });
          },
          child: const Text('حفظ كمسودة'),
        ),
      ],
    ),
  );
}

class _ReversalDialog extends StatefulWidget {
 const _ReversalDialog({required this.remaining});
 final double remaining;
 @override State<_ReversalDialog> createState()=>_ReversalDialogState();
}
class _ReversalDialogState extends State<_ReversalDialog>{
 final _amount=TextEditingController();
 final _reason=TextEditingController();
 final _reference=TextEditingController();
 @override void dispose(){_amount.dispose();_reason.dispose();_reference.dispose();super.dispose();}
 @override Widget build(BuildContext context)=>Directionality(textDirection:Directionality.of(context),child:AlertDialog(
  title:const Text('طلب عكس قيد دفعة داخلي'),
  content:SizedBox(width: MediaQuery.sizeOf(context).width < 500 ? MediaQuery.sizeOf(context).width * .78 : 420,child:Column(mainAxisSize:MainAxisSize.min,children:[
   Text('المتاح لعكسه: ${widget.remaining.toStringAsFixed(2)}'),
   const SizedBox(height:8),
   TextField(controller:_amount,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'مبلغ عكس القيد')),
   const SizedBox(height:8),
   TextField(controller:_reason,minLines:2,maxLines:3,decoration:const InputDecoration(labelText:'سبب عكس القيد')),
   const SizedBox(height:8),
   TextField(controller:_reference,decoration:const InputDecoration(labelText:'مرجع مستند داعم (اختياري)')),
  ])),
  actions:[
   TextButton(onPressed:()=>Navigator.pop(context),child:const Text('إلغاء')),
   FilledButton(onPressed:(){
    final amount=_parseMoneyAmount(_amount.text);
    final reason=_reason.text.trim();
    if(amount==null||amount<=0||amount>widget.remaining||reason.length<3){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('أدخل مبلغًا صحيحًا بحد أقصى منزلتين عشريتين، واكتب سببًا واضحًا.')));return;}
    Navigator.pop(context,{'amount':amount,'reason':reason,'reference':_reference.text.trim().isEmpty?null:_reference.text.trim()});
   },child:const Text('إرسال للمراجعة')),
  ],
 ));
}

class _PaymentDialog extends StatefulWidget{const _PaymentDialog({required this.balance});final double balance;@override State<_PaymentDialog> createState()=>_PaymentDialogState();}
class _PaymentDialogState extends State<_PaymentDialog>{
 final _amount=TextEditingController();final _reference=TextEditingController();final _notes=TextEditingController();String _method='cash';
 @override void dispose(){_amount.dispose();_reference.dispose();_notes.dispose();super.dispose();}
 @override Widget build(BuildContext context)=>Directionality(textDirection:Directionality.of(context),child:AlertDialog(
  title:const Text('تسجيل دفعة على الفاتورة'),
  content:SizedBox(width: MediaQuery.sizeOf(context).width < 500 ? MediaQuery.sizeOf(context).width * .78 : 420,child:Column(mainAxisSize:MainAxisSize.min,children:[
   Text('الرصيد المتبقي: ${widget.balance.toStringAsFixed(2)}'),
   const SizedBox(height:8),TextField(controller:_amount,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'قيمة الدفعة')),
   const SizedBox(height:8),DropdownButtonFormField<String>(initialValue:_method,decoration:const InputDecoration(labelText:'طريقة الدفع'),items:const[DropdownMenuItem(value:'cash',child:Text('نقدًا')),DropdownMenuItem(value:'bank_transfer',child:Text('تحويل بنكي')),DropdownMenuItem(value:'instapay',child:Text('إنستاباي')),DropdownMenuItem(value:'card',child:Text('بطاقة')),DropdownMenuItem(value:'other',child:Text('أخرى'))],onChanged:(v)=>setState(()=>_method=v??'cash')),
   const SizedBox(height:8),TextField(controller:_reference,decoration:const InputDecoration(labelText:'رقم مرجعي (اختياري)')),
   const SizedBox(height:8),TextField(controller:_notes,decoration:const InputDecoration(labelText:'ملاحظات')),
  ])),
  actions:[
   TextButton(onPressed:()=>Navigator.pop(context),child:const Text('إلغاء')),
   FilledButton(onPressed:(){final a=_parseMoneyAmount(_amount.text);if(a==null||a<=0||a>widget.balance){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('أدخل مبلغًا صحيحًا بحد أقصى منزلتين عشريتين ولا يتجاوز الرصيد المتبقي.')));return;}Navigator.pop(context,{'amount':a,'payment_method':_method,'reference':_reference.text.trim().isEmpty?null:_reference.text.trim(),'notes':_notes.text.trim().isEmpty?null:_notes.text.trim()});},child:const Text('تأكيد الدفعة')),
  ],
 ));
}


class _InvoicesHero extends StatelessWidget {
  const _InvoicesHero();
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(19),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(23),
      gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF2563EB), Color(0xFF173B86), Color(0xFF080A0F)]),
      boxShadow: [BoxShadow(color: const Color(0xFF2563EB).withOpacity(.13), blurRadius: 22, offset: const Offset(0, 9))],
    ),
    child: const Row(children: [
      _InvoicesHeroMark(),
      SizedBox(width: 13),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('CODEX BILLING', style: TextStyle(color: Color(0xFFDCE8FF), fontSize: 9, letterSpacing: 1.3, fontWeight: FontWeight.w900)),
        SizedBox(height: 4),
        Text('فواتير العملاء', style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900)),
        SizedBox(height: 4),
        Text('إنشاء الفواتير ومتابعة التحصيل والأرصدة المستحقة لكل عميل.', style: TextStyle(color: Color(0xFFDCE8FF), fontSize: 10, height: 1.4)),
      ])),
    ]),
  );
}

class _InvoicesHeroMark extends StatelessWidget {
  const _InvoicesHeroMark();
  @override
  Widget build(BuildContext context) => Container(
    width: 48, height: 48,
    decoration: BoxDecoration(color: Colors.white.withOpacity(.14), borderRadius: BorderRadius.circular(15), border: Border.all(color: Colors.white.withOpacity(.18))),
    child: const Icon(Icons.receipt_long_rounded, color: Colors.white, size: 25),
  );
}
).hasMatch(normalized)) return null;
  final amount = double.tryParse(normalized);
  return amount != null && amount.isFinite ? amount : null;
}

bool _isIssuedInvoice(Map<String, dynamic> invoice) =>
    const {'sent', 'partially_paid', 'paid', 'overdue'}.contains(invoice['status']);

class ClientInvoicesPage extends ConsumerStatefulWidget{
 const ClientInvoicesPage({super.key});
 @override ConsumerState<ClientInvoicesPage> createState()=>_ClientInvoicesPageState();
}
class _ClientInvoicesPageState extends ConsumerState<ClientInvoicesPage>{
 late Future<_InvoiceData> _future;
 static const _statuses={'draft':'مسودة','sent':'مرسلة','partially_paid':'مدفوعة جزئيًا','paid':'مدفوعة','overdue':'متأخرة','cancelled':'ملغاة'};
 @override void initState(){super.initState();_future=_load();}
 Future<_InvoiceData> _load()async{
  final db=ref.read(supabaseClientProvider);if(db==null)throw StateError('تعذر الاتصال بالخدمة');
  final r=await Future.wait([
   db.from('client_invoices').select().order('created_at',ascending:false).limit(300),
   db.from('clients').select('id,full_name,company_name,email').order('full_name').limit(1000),
  ]);
  final invoices=(r[0] as List).map((e)=>Map<String,dynamic>.from(e)).toList();
  final clients=(r[1] as List).map((e)=>Map<String,dynamic>.from(e)).toList();
  final invoiceIds=invoices.map((e)=>e['id'] as String).toList();
  final detailRows = invoiceIds.isEmpty
      ? [<dynamic>[], <dynamic>[]]
      : await Future.wait([
          db.from('client_invoice_items')
              .select('invoice_id,description,quantity,unit_price,line_total')
              .inFilter('invoice_id',invoiceIds),
          db.from('client_payments')
              .select('id,invoice_id,amount,currency,payment_method,reference,notes,paid_at,created_by_uid,status')
              .inFilter('invoice_id',invoiceIds)
              .order('paid_at',ascending:false),
        ]);
  final itemRows = detailRows[0];
  final paymentRows = detailRows[1];
  final paymentIds = paymentRows.map((row) => row['id'] as String).toList();
  final evidenceRows = paymentIds.isEmpty
      ? [<dynamic>[], <dynamic>[]]
      : await Future.wait([
          db.from('client_payment_receipts')
              .select('id,payment_id,file_name,storage_path,mime_type,file_size_bytes,created_at')
              .inFilter('payment_id',paymentIds)
              .order('created_at',ascending:false),
          db.from('client_payment_reversals')
              .select('id,payment_id,invoice_id,amount,currency,reason,reference,status,requested_by_uid,reviewed_by_uid,reviewed_at,created_at')
              .inFilter('payment_id',paymentIds)
              .order('created_at',ascending:false),
        ]);
  final receiptRows = evidenceRows[0];
  final reversalRows = evidenceRows[1];
  final itemsByInvoice=<String,List<Map<String,dynamic>>>{};
  for(final row in itemRows){
   final item=Map<String,dynamic>.from(row);
   final id=item['invoice_id'] as String;
   (itemsByInvoice[id] ??= <Map<String,dynamic>>[]).add(item);
  }
  final paymentsByInvoice=<String,List<Map<String,dynamic>>>{};
  for(final row in paymentRows){
   final payment=Map<String,dynamic>.from(row);
   final id=payment['invoice_id'] as String;
   (paymentsByInvoice[id] ??= <Map<String,dynamic>>[]).add(payment);
  }
  final receiptsByPayment=<String,List<Map<String,dynamic>>>{};
  for(final row in receiptRows){
   final receipt=Map<String,dynamic>.from(row);
   final id=receipt['payment_id'] as String;
   (receiptsByPayment[id] ??= <Map<String,dynamic>>[]).add(receipt);
  }
  final reversalsByPayment=<String,List<Map<String,dynamic>>>{};
  for(final row in reversalRows){
   final reversal=Map<String,dynamic>.from(row);
   final id=reversal['payment_id'] as String;
   (reversalsByPayment[id] ??= <Map<String,dynamic>>[]).add(reversal);
  }
  return _InvoiceData(invoices,clients,itemsByInvoice,paymentsByInvoice,receiptsByPayment,reversalsByPayment);
 }
 void _refresh()=>setState(()=>_future=_load());
 String _clientName(_InvoiceData d,String? id){
  for(final c in d.clients){if(c['id']==id){final company=(c['company_name'] as String?)?.trim();return company?.isNotEmpty==true?company!:c['full_name'] as String? ?? 'عميل';}}
  return 'عميل غير معروف';
 }
 Future<void> _create(_InvoiceData d)async{
  final db=ref.read(supabaseClientProvider);final uid=db?.auth.currentUser?.id;if(db==null||uid==null)return;
  if(d.clients.isEmpty){_message('أضف عميلًا أولًا قبل إنشاء فاتورة.');return;}
  final values=await showDialog<Map<String,dynamic>>(context:context,builder:(_)=>_InvoiceDialog(clients:d.clients));
  if(values==null||!mounted)return;
  final items=(values.remove('items') as List).map((item)=>Map<String,dynamic>.from(item as Map)).toList();
  try{
   await db.rpc('create_codex_invoice',params:{
    'p_invoice':{
     'client_id':values['client_id'],
     'invoice_number':values['invoice_number'],
     'currency':values['currency']??'EGP',
     'issue_date':values['issue_date'],
     'due_date':values['due_date'],
     'discount_amount':values['discount_amount']??0,
     'tax_amount':values['tax_amount']??0,
    },
    'p_items':items,
   });
   _refresh();_message('تم إنشاء الفاتورة وبنودها كمسودة في عملية واحدة.');
  }catch(e){_message('تعذر إنشاء الفاتورة: $e');}
 }
 Future<void> _recordPayment(Map<String,dynamic> invoice)async{
  if(!['sent','partially_paid','overdue'].contains(invoice['status'])){
   _message('لا يمكن تسجيل دفعة قبل إرسال الفاتورة.');
   return;
  }
  final values=await showDialog<Map<String,dynamic>>(context:context,builder:(_)=>_PaymentDialog(balance:((invoice['total_amount'] as num?)?.toDouble()??0)-((invoice['paid_amount'] as num?)?.toDouble()??0)));
  if(values==null||!mounted)return;
  final db=ref.read(supabaseClientProvider);if(db==null)return;
  try{
   await db.rpc('record_client_invoice_payment',params:{
    'p_invoice_id':invoice['id'],'p_amount':values['amount'],'p_payment_method':values['payment_method'],
    'p_reference':values['reference'],'p_notes':values['notes'],
   });
   _refresh();_message('تم تسجيل الدفعة وتحديث رصيد الفاتورة.');
  }catch(e){_message('تعذر تسجيل الدفعة: $e');}
 }
 Future<void> _uploadReceipt(Map<String,dynamic> payment) async {
  final db=ref.read(supabaseClientProvider);
  final uid=db?.auth.currentUser?.id;
  if(db==null||uid==null)return;
  final policy=ref.read(accessPolicyProvider).valueOrNull;
  if(policy?.allows(CodexPermission.manageFinance)!=true)return;
  try{
   final file=await FilePicker.pickFile(type:FileType.custom,allowedExtensions:['pdf','png','jpg','jpeg']);
   if(file==null)return;
   final bytes=await file.readAsBytes();
   if(bytes.isEmpty||bytes.length>10*1024*1024)throw Exception('حجم الإيصال يجب أن يكون أقل من 10 ميجابايت.');
   final ext=(file.extension??'').toLowerCase();
   final mime=ext=='pdf'?'application/pdf':(ext=='png'?'image/png':'image/jpeg');
   final safeName=file.name.split('/').last.split(String.fromCharCode(92)).last.replaceAll(RegExp(r'[^A-Za-z0-9._-]'),'_');
   final path='${payment['id']}/${generateUuidV4()}_$safeName';
   await db.storage.from('codex-payment-receipts').uploadBinary(path,bytes,fileOptions:FileOptions(contentType:mime,upsert:false));
   try{
    await db.from('client_payment_receipts').insert({
     'payment_id':payment['id'],'file_name':file.name,'storage_path':path,
     'mime_type':mime,'file_size_bytes':bytes.length,'uploaded_by_uid':uid,
    });
   }catch(_){
    await db.storage.from('codex-payment-receipts').remove([path]);
    rethrow;
   }
   _refresh();_message('تم حفظ الإيصال وربطه بالدفعة.');
  }catch(e){_message('تعذر رفع الإيصال: $e');}
 }

 Future<void> _openReceipt(Map<String,dynamic> receipt) async {
  final db=ref.read(supabaseClientProvider);if(db==null)return;
  try{
   final url=await db.storage.from('codex-payment-receipts').createSignedUrl(receipt['storage_path'] as String,300);
   await launchUrl(Uri.parse(url),mode:LaunchMode.externalApplication);
  }catch(e){_message('تعذر فتح الإيصال: $e');}
 }

 Future<void> _requestReversal(Map<String,dynamic> payment,_InvoiceData data) async {
  final existing=data.reversalsByPayment[payment['id']]??const <Map<String,dynamic>>[];
  final reserved=existing.where((r)=>['pending','completed'].contains(r['status']))
      .fold<double>(0,(sum,r)=>sum+((r['amount'] as num?)?.toDouble()??0));
  final paid=(payment['amount'] as num?)?.toDouble()??0;
  final remaining=(paid-reserved).clamp(0.0,paid).toDouble();
  if(remaining<=0){_message('تم حجز أو عكس كامل قيمة هذه الدفعة بالفعل.');return;}
  final values=await showDialog<Map<String,dynamic>>(context:context,builder:(_)=>_ReversalDialog(remaining:remaining));
  if(values==null||!mounted)return;
  final db=ref.read(supabaseClientProvider);if(db==null)return;
  try{
   await db.rpc('request_codex_payment_reversal',params:{
    'p_payment_id':payment['id'],'p_amount':values['amount'],
    'p_reason':values['reason'],'p_reference':values['reference'],
   });
   _refresh();
   _message('تم تسجيل طلب عكس القيد الداخلي للمراجعة. لن يتغير رصيد الفاتورة قبل اعتماده، ولن يتم تنفيذ أي تحويل مالي خارجي.');
  }catch(e){_message('تعذر تسجيل طلب عكس القيد: $e');}
 }

 Future<void> _reviewReversal(Map<String,dynamic> reversal,String decision) async {
  final db=ref.read(supabaseClientProvider);if(db==null)return;
  try{
   await db.rpc('review_codex_payment_reversal',params:{'p_reversal_id':reversal['id'],'p_decision':decision});
   _refresh();
   _message(decision=='approved'?'تم اعتماد عكس القيد الداخلي وتحديث رصيد الفاتورة. لم يتم تنفيذ رد مالي خارجي.':'تم رفض طلب عكس القيد الداخلي.');
  }catch(e){_message('تعذر مراجعة عكس القيد: $e');}
 }

 Future<void> _setStatus(Map<String,dynamic> invoice,String status)async{
  final current=invoice['status'] as String? ?? 'draft';
  final paidAmount = (invoice['paid_amount'] as num?)?.toDouble() ?? 0;
  final allowed=(status=='sent' && current=='draft') ||
    (status=='cancelled' && ['draft','sent','overdue'].contains(current) && paidAmount <= 0);
  if(!allowed){_message('تغيير الحالة غير مسموح من الحالة الحالية.');return;}
  final db=ref.read(supabaseClientProvider);if(db==null)return;
  try{final updated=await db.from('client_invoices').update({'status':status,'updated_at':DateTime.now().toUtc().toIso8601String()}).eq('id',invoice['id']).select('id').maybeSingle();if(updated==null){_message('لم يتم تحديث الفاتورة؛ قد لا تملك الصلاحية أو أن السجل لم يعد موجودًا.');return;}_refresh();}
  catch(e){_message('تعذر تحديث حالة الفاتورة: $e');}
 }

 Future<void> _shareInvoicePdf(Map<String,dynamic> invoice,_InvoiceData data) async {
  Map<String,dynamic>? client;
  for(final row in data.clients){if(row['id']==invoice['client_id']){client=row;break;}}
  final items = data.itemsByInvoice[invoice['id']] ?? const <Map<String, dynamic>>[];
  try {
   final regularData = await rootBundle.load('assets/fonts/NotoNaskhArabic-Regular.ttf');
   final boldData = await rootBundle.load('assets/fonts/NotoNaskhArabic-Bold.ttf');
   final regular = pw.Font.ttf(regularData);
   final bold = pw.Font.ttf(boldData);
   final doc = pw.Document(title: 'CODEX Invoice ${invoice['invoice_number']}', author: 'CODEX SYSTEM');
   final currency = invoice['currency']?.toString() ?? 'EGP';
   final fmt = (dynamic value) => (value as num?)?.toStringAsFixed(2) ?? '0.00';
   doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    theme: pw.ThemeData.withFont(base: regular, bold: bold),
    margin: const pw.EdgeInsets.all(34),
    build: (context) => [
     pw.Directionality(
      textDirection: pw.TextDirection.rtl,
      child: pw.Column(
       crossAxisAlignment: pw.CrossAxisAlignment.stretch,
       children: [
        pw.Container(
         padding: const pw.EdgeInsets.all(18),
         decoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFF0D2340)),
         child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
           pw.Text('CODEX',style: pw.TextStyle(color: PdfColors.white,fontSize: 22,fontWeight: pw.FontWeight.bold)),
           pw.Text('فاتورة عميل',style: pw.TextStyle(color: PdfColors.white,fontSize: 18,fontWeight: pw.FontWeight.bold)),
          ],
         ),
        ),
        pw.SizedBox(height: 22),
        pw.Text('رقم الفاتورة: ${invoice['invoice_number']}',style: pw.TextStyle(fontSize: 14,fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 7),
        pw.Text('العميل: ${client?['company_name'] ?? client?['full_name'] ?? 'غير معروف'}'),
        if ((client?['email'] as String? ?? '').isNotEmpty) pw.Text('البريد الإلكتروني: ${client?['email']}'),
        pw.Text('تاريخ الإصدار: ${invoice['issue_date'] ?? '—'}'),
        pw.Text('تاريخ الاستحقاق: ${invoice['due_date'] ?? '—'}'),
        pw.SizedBox(height: 18),
        pw.Table(
         border: pw.TableBorder.all(color: PdfColors.grey300,width: .6),
         columnWidths: {
          0: const pw.FlexColumnWidth(4),
          1: const pw.FlexColumnWidth(1.2),
          2: const pw.FlexColumnWidth(1.6),
          3: const pw.FlexColumnWidth(1.8),
         },
         children: [
          pw.TableRow(
           decoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFEAF0F7)),
           children: ['الوصف','الكمية','سعر الوحدة','الإجمالي'].map((v)=>pw.Padding(
            padding: const pw.EdgeInsets.all(8),
            child: pw.Text(v,style: pw.TextStyle(fontWeight: pw.FontWeight.bold,fontSize: 10)),
           )).toList(),
          ),
          ...items.map((item)=>pw.TableRow(children:[
           pw.Padding(padding:const pw.EdgeInsets.all(8),child:pw.Text(item['description']?.toString() ?? '—',style:const pw.TextStyle(fontSize:9))),
           pw.Padding(padding:const pw.EdgeInsets.all(8),child:pw.Text(item['quantity']?.toString() ?? '0',style:const pw.TextStyle(fontSize:9))),
           pw.Padding(padding:const pw.EdgeInsets.all(8),child:pw.Text(fmt(item['unit_price']),style:const pw.TextStyle(fontSize:9))),
           pw.Padding(padding:const pw.EdgeInsets.all(8),child:pw.Text(fmt(item['line_total']),style:const pw.TextStyle(fontSize:9))),
          ])),
         ],
        ),
        pw.SizedBox(height: 18),
        pw.Align(
         alignment: pw.Alignment.centerLeft,
         child: pw.Container(
          width: 230,
          padding: const pw.EdgeInsets.all(12),
          decoration: pw.BoxDecoration(
           border: pw.Border.all(color: PdfColors.grey300),
           borderRadius: pw.BorderRadius.circular(8),
          ),
          child: pw.Column(
           crossAxisAlignment: pw.CrossAxisAlignment.stretch,
           children: [
            _pdfTotalRow('الإجمالي قبل الخصم', '${fmt(invoice['subtotal'])} $currency', regular),
            _pdfTotalRow('الخصم', '${fmt(invoice['discount_amount'])} $currency', regular),
            _pdfTotalRow('الضريبة', '${fmt(invoice['tax_amount'])} $currency', regular),
            pw.Divider(color: PdfColors.grey400),
            _pdfTotalRow('الإجمالي النهائي', '${fmt(invoice['total_amount'])} $currency', bold),
            _pdfTotalRow('المدفوع', '${fmt(invoice['paid_amount'])} $currency', regular),
            _pdfTotalRow('المتبقي', '${fmt(((invoice['total_amount'] as num?)?.toDouble() ?? 0)-((invoice['paid_amount'] as num?)?.toDouble() ?? 0))} $currency', bold),
           ],
          ),
         ),
        ),
        pw.SizedBox(height: 24),
        pw.Text('تم إنشاء هذه الفاتورة من خلال CODEX SYSTEM.',style:const pw.TextStyle(fontSize:9,color:PdfColors.grey700)),
       ],
      ),
     ),
    ],
   ));
   await Printing.sharePdf(bytes: await doc.save(), filename: 'CODEX-${invoice['invoice_number']}.pdf');
  } catch(error) {
   _message('تعذر إنشاء أو مشاركة ملف PDF: $error');
  }
 }

 pw.Widget _pdfTotalRow(String label,String value,pw.Font font) => pw.Padding(
  padding: const pw.EdgeInsets.symmetric(vertical:4),
  child: pw.Row(
   mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
   children: [
    pw.Text(label,style:pw.TextStyle(font:font,fontSize:9)),
    pw.Text(value,style:pw.TextStyle(font:font,fontSize:9)),
   ],
  ),
 );

 void _message(String s){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s)));}
 @override Widget build(BuildContext context){
  final policy=ref.watch(accessPolicyProvider).valueOrNull;
  final canManage=policy?.allows(CodexPermission.manageFinance)??false;
  return Directionality(textDirection:Directionality.of(context),child:Scaffold(
   appBar:AppBar(title:const Text('فواتير العملاء'),actions:[IconButton(onPressed:_refresh,icon:const Icon(Icons.refresh),tooltip:'تحديث')]),
   floatingActionButton:canManage?FloatingActionButton.extended(onPressed:()async{final d=await _future;if(mounted)_create(d);},icon:const Icon(Icons.add),label:const Text('فاتورة جديدة')):null,
   body:FutureBuilder<_InvoiceData>(future:_future,builder:(context,snap){
    if(snap.connectionState==ConnectionState.waiting)return const CodexLoadingSkeleton();
    if(snap.hasError)return const Center(child:Text('تعذر تحميل الفواتير الآن. حاول مرة أخرى.'));
    final d=snap.data!;
    // Drafts are not issued receivables; cancelled invoices are excluded
    // from collection KPIs and remain visible in the invoice register.
    final issuedInvoices = d.invoices.where(_isIssuedInvoice).toList();
    final totalByCurrency = _invoiceTotalsByCurrency(issuedInvoices, 'total_amount');
    final paidByCurrency = _invoiceTotalsByCurrency(issuedInvoices, 'paid_amount');
    final outstandingByCurrency = <String, double>{
      for (final currency in {...totalByCurrency.keys, ...paidByCurrency.keys})
        currency: (totalByCurrency[currency] ?? 0) - (paidByCurrency[currency] ?? 0),
    };
    var searchQuery = '';
    var statusFilter = 'all';
    return StatefulBuilder(builder: (context, setLocalState) {
     final normalized = searchQuery.trim().toLowerCase();
     final visibleInvoices = d.invoices.where((invoice) {
      final status = invoice['status'] as String? ?? '';
      final clientName = _clientName(d, invoice['client_id'] as String?);
      final number = invoice['invoice_number']?.toString().toLowerCase() ?? '';
      final matchesSearch = normalized.isEmpty || number.contains(normalized) ||
          clientName.toLowerCase().contains(normalized) || status.toLowerCase().contains(normalized);
      return matchesSearch && (statusFilter == 'all' || status == statusFilter);
     }).toList();
     return ListView(padding:const EdgeInsets.all(16),children:[
     const _InvoicesHero(),
     const SizedBox(height:12),
     LayoutBuilder(builder:(context,constraints){
      final columns = constraints.maxWidth >= 760 ? 3 : constraints.maxWidth >= 390 ? 2 : 1;
      final gap = 8.0;
      final itemWidth = (constraints.maxWidth - gap * (columns - 1)) / columns;
      return Wrap(spacing:gap,runSpacing:gap,children:[
       SizedBox(width:itemWidth,child:_InvoiceMetric('قيمة الفواتير المرسلة',_formatInvoiceTotals(totalByCurrency))),
       SizedBox(width:itemWidth,child:_InvoiceMetric('المحصّل من المرسل',_formatInvoiceTotals(paidByCurrency))),
       SizedBox(width:itemWidth,child:_InvoiceMetric('المتبقي من المرسل',_formatInvoiceTotals(outstandingByCurrency))),
      ]);
     }),
     const Padding(
      padding: EdgeInsets.only(top:6),
      child: Text('مؤشرات التحصيل تخص الفواتير المرسلة فقط؛ المسودات والملغاة مستبعدة، وكل عملة معروضة منفصلة.', style: TextStyle(fontSize:11,color:Colors.grey)),
     ),
     const SizedBox(height:12),
     TextField(
      onChanged:(value)=>setLocalState(()=>searchQuery=value),
      textDirection:Directionality.of(context),
      decoration:const InputDecoration(prefixIcon:Icon(Icons.search_rounded),hintText:'ابحث برقم الفاتورة أو اسم العميل'),
     ),
     const SizedBox(height:8),
     Wrap(spacing:8,runSpacing:8,children:[
      for(final option in const [('all','الكل'),('draft','مسودة'),('sent','مرسلة'),('partially_paid','مدفوعة جزئيًا'),('overdue','متأخرة'),('paid','مدفوعة'),('cancelled','ملغاة')])
       ChoiceChip(label:Text(option.$2),selected:statusFilter==option.$1,onSelected:(_)=>setLocalState(()=>statusFilter=option.$1)),
     ]),
     const SizedBox(height:10),
     if(d.invoices.isEmpty)const Padding(padding:EdgeInsets.all(28),child:Center(child:Text('لا توجد فواتير مسجلة بعد.')))
     else if(visibleInvoices.isEmpty)const Padding(padding:EdgeInsets.all(28),child:Center(child:Text('لا توجد فواتير تطابق البحث أو التصفية.'))),
     for(final invoice in visibleInvoices)
      Card(
       elevation: 0,
       margin: const EdgeInsets.symmetric(vertical: 6),
       clipBehavior: Clip.antiAlias,
       shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant.withOpacity(.72)),
       ),
       child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
       Row(children:[
        Expanded(child:Text(invoice['invoice_number'] as String? ?? 'فاتورة',style:const TextStyle(fontWeight:FontWeight.w900,fontSize:14))),
        Chip(
         visualDensity: VisualDensity.compact,
         side: BorderSide.none,
         backgroundColor: Theme.of(context).colorScheme.primaryContainer.withOpacity(.72),
         label:Text(_statuses[invoice['status']]??invoice['status'],style:TextStyle(color:Theme.of(context).colorScheme.onPrimaryContainer,fontWeight:FontWeight.w700)),
        ),
       ]),
       Text(_clientName(d,invoice['client_id'] as String?)),
       const SizedBox(height:6),
       Text('الإجمالي: ${invoice['total_amount']} ${invoice['currency']} • المدفوع: ${invoice['paid_amount']} • المتبقي: ${(((invoice['total_amount'] as num?)?.toDouble()??0)-((invoice['paid_amount'] as num?)?.toDouble()??0)).toStringAsFixed(2)}'),
       Text('تاريخ الاستحقاق: ${invoice['due_date']??'غير محدد'}',style:Theme.of(context).textTheme.bodySmall),
       ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: Text('تفاصيل البنود (${d.itemsByInvoice[invoice['id']]?.length ?? 0})'),
        children: (d.itemsByInvoice[invoice['id']] ?? []).map((item)=>ListTile(
         dense:true,
         contentPadding:EdgeInsets.zero,
         title:Text(item['description']?.toString() ?? 'بند'),
         subtitle:Text('الكمية: ${item['quantity']} × سعر الوحدة: ${item['unit_price']}'),
         trailing:Text((item['line_total'] ?? ((item['quantity'] as num)* (item['unit_price'] as num))).toString()),
        )).toList(),
       ),
       ExpansionTile(
        tilePadding: EdgeInsets.zero,
        leading: const Icon(Icons.receipt_long_outlined),
        title: Text('سجل التحصيل (${d.paymentsByInvoice[invoice['id']]?.length ?? 0} دفعة)'),
        children: (d.paymentsByInvoice[invoice['id']] ?? []).map((payment) {
         final paidAt = DateTime.tryParse(payment['paid_at']?.toString() ?? '')?.toLocal();
         final dateLabel = paidAt == null ? 'تاريخ غير متاح' : '${paidAt.day}/${paidAt.month}/${paidAt.year} • ${paidAt.hour.toString().padLeft(2, '0')}:${paidAt.minute.toString().padLeft(2, '0')}';
         final receipts=d.receiptsByPayment[payment['id']]??const <Map<String,dynamic>>[];
         final reversals=d.reversalsByPayment[payment['id']]??const <Map<String,dynamic>>[];
         return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          ListTile(
           dense:true,contentPadding:EdgeInsets.zero,leading:const Icon(Icons.payments_outlined),
           title:Text('${payment['amount']} ${payment['currency']??invoice['currency']}'),
           subtitle:Text([
            dateLabel,_paymentMethodLabel(payment['payment_method']?.toString()),
            if((payment['reference']?.toString()??'').trim().isNotEmpty)'مرجع: ${payment['reference']}',
            if((payment['notes']?.toString()??'').trim().isNotEmpty)payment['notes'].toString(),
           ].join(' • ')),
          ),
          Wrap(spacing:6,runSpacing:4,children:[
           if(canManage)TextButton.icon(onPressed:()=>_uploadReceipt(payment),icon:const Icon(Icons.attach_file),label:Text('إرفاق إيصال (${receipts.length})')),
           if(canManage && payment['status']=='paid')TextButton.icon(onPressed:()=>_requestReversal(payment,d),icon:const Icon(Icons.undo),label:const Text('طلب عكس قيد داخلي')),
          ]),
          ...receipts.map((receipt)=>ListTile(
           dense:true,contentPadding:const EdgeInsetsDirectional.only(start:28),
           leading:const Icon(Icons.picture_as_pdf_outlined),
           title:Text(receipt['file_name']?.toString()??'إيصال'),
           subtitle:Text('${((receipt['file_size_bytes'] as num?)??0)~/1024} KB • ${receipt['mime_type']}'),
           trailing:IconButton(onPressed:()=>_openReceipt(receipt),icon:const Icon(Icons.open_in_new),tooltip:'فتح الإيصال'),
          )),
          ...reversals.map((reversal){
           final status=reversal['status'] as String? ?? 'pending';
           final statusLabel=status=='pending'?'قيد المراجعة':status=='completed'?'مكتمل':'مرفوض';
           return Card(
            margin:const EdgeInsetsDirectional.only(start:24,bottom:6),
            child:ListTile(
             dense:true,
             title:Text('عكس قيد ${reversal['amount']} ${reversal['currency']??invoice['currency']} • $statusLabel'),
             subtitle:Text(reversal['reason']?.toString()??'—'),
             trailing:canManage&&status=='pending'?Wrap(children:[
              IconButton(onPressed:()=>_reviewReversal(reversal,'approved'),icon:const Icon(Icons.check_circle_outline),tooltip:'اعتماد'),
              IconButton(onPressed:()=>_reviewReversal(reversal,'rejected'),icon:const Icon(Icons.cancel_outlined),tooltip:'رفض'),
             ]):null,
            ),
           );
          }),
          const Divider(height:18),
         ]);
        }).toList(),
       ),
       Wrap(spacing:6,children:[
        TextButton.icon(
         onPressed:()=>_shareInvoicePdf(invoice,d),
         icon:const Icon(Icons.picture_as_pdf_outlined),
         label:const Text('مشاركة PDF'),
        ),
        if(canManage && ['sent','partially_paid','overdue'].contains(invoice['status']))
         TextButton.icon(onPressed:()=>_recordPayment(invoice),icon:const Icon(Icons.payments_outlined),label:const Text('تسجيل دفعة')),
        if(canManage && ['draft','sent','partially_paid','overdue'].contains(invoice['status']))
         PopupMenuButton<String>(
          onSelected:(v)=>_setStatus(invoice,v),
          itemBuilder:(_)=>[
           if(invoice['status']=='draft') const PopupMenuItem(value:'sent',child:Text('إرسال الفاتورة')),
           if(['draft','sent','overdue'].contains(invoice['status']) &&
              ((invoice['paid_amount'] as num?)?.toDouble() ?? 0) <= 0)
            const PopupMenuItem(value:'cancelled',child:Text('إلغاء الفاتورة')),
          ],
          child:const Padding(padding:EdgeInsets.all(8),child:Text('تغيير الحالة')),
         ),
       ]),
      ]))),
    ]); });
   }),
  ));
 }
}
String _paymentMethodLabel(String? method) => switch(method) {
  'cash' => 'نقدًا',
  'bank_transfer' => 'تحويل بنكي',
  'instapay' => 'إنستاباي',
  'card' => 'بطاقة',
  'other' => 'أخرى',
  _ => 'طريقة غير محددة',
};

class _InvoiceData {
  const _InvoiceData(this.invoices, this.clients, this.itemsByInvoice, this.paymentsByInvoice, this.receiptsByPayment, this.reversalsByPayment);
  final List<Map<String, dynamic>> invoices, clients;
  final Map<String, List<Map<String, dynamic>>> itemsByInvoice, paymentsByInvoice, receiptsByPayment, reversalsByPayment;
}
class _InvoiceMetric extends StatelessWidget{const _InvoiceMetric(this.label,this.value);final String label,value;@override Widget build(BuildContext context)=>Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(value,style:const TextStyle(fontWeight:FontWeight.w900)),Text(label,style:Theme.of(context).textTheme.bodySmall)])));}
class _InvoiceLineDraft {
  _InvoiceLineDraft() {
    quantity.text = '1';
    unitPrice.text = '0';
  }
  final description = TextEditingController();
  final quantity = TextEditingController();
  final unitPrice = TextEditingController();
  void dispose() {
    description.dispose();
    quantity.dispose();
    unitPrice.dispose();
  }
}

class _InvoiceDialog extends StatefulWidget {
  const _InvoiceDialog({required this.clients});
  final List<Map<String,dynamic>> clients;
  @override
  State<_InvoiceDialog> createState() => _InvoiceDialogState();
}

class _InvoiceDialogState extends State<_InvoiceDialog> {
  final _number = TextEditingController();
  final _discount = TextEditingController(text: '0');
  final _tax = TextEditingController(text: '0');
  final List<_InvoiceLineDraft> _lines = [_InvoiceLineDraft()];
  late String _client;
  String _currency = 'EGP';
  DateTime _due = DateTime.now().add(const Duration(days: 14));

  @override
  void initState() {
    super.initState();
    _client = widget.clients.first['id'] as String;
    _number.text = 'INV-${DateTime.now().millisecondsSinceEpoch}';
  }

  @override
  void dispose() {
    _number.dispose();
    _discount.dispose();
    _tax.dispose();
    for (final line in _lines) {
      line.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: Directionality.of(context),
    child: AlertDialog(
      title: const Text('إنشاء فاتورة'),
      content: SizedBox(
        width: MediaQuery.sizeOf(context).width < 600 ? MediaQuery.sizeOf(context).width * .78 : 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: _number, decoration: const InputDecoration(labelText: 'رقم الفاتورة')),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _client,
                decoration: const InputDecoration(labelText: 'العميل'),
                items: widget.clients.map((c) => DropdownMenuItem(
                  value: c['id'] as String,
                  child: Text((c['company_name'] as String?)?.trim().isNotEmpty == true
                    ? c['company_name'] as String
                    : c['full_name'] as String? ?? 'عميل'),
                )).toList(),
                onChanged: (v) => setState(() => _client = v ?? _client),
              ),
              const SizedBox(height: 14),
              Row(children: [
                const Expanded(child: Text('بنود الفاتورة', style: TextStyle(fontWeight: FontWeight.w900))),
                TextButton.icon(
                  onPressed: () => setState(() => _lines.add(_InvoiceLineDraft())),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('إضافة بند'),
                ),
              ]),
              ..._lines.asMap().entries.map((entry) {
                final index = entry.key;
                final line = entry.value;
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(children: [
                      Row(children: [
                        Expanded(child: Text('البند ${index + 1}', style: const TextStyle(fontWeight: FontWeight.w800))),
                        if (_lines.length > 1)
                          IconButton(
                            tooltip: 'حذف البند',
                            onPressed: () => setState(() {
                              _lines.removeAt(index).dispose();
                            }),
                            icon: const Icon(Icons.delete_outline, color: Colors.red),
                          ),
                      ]),
                      TextField(
                        controller: line.description,
                        decoration: const InputDecoration(labelText: 'وصف الخدمة أو المنتج'),
                      ),
                      const SizedBox(height: 8),
                      Row(children: [
                        Expanded(child: TextField(
                          controller: line.quantity,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(labelText: 'الكمية'),
                        )),
                        const SizedBox(width: 8),
                        Expanded(child: TextField(
                          controller: line.unitPrice,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(labelText: 'سعر الوحدة'),
                        )),
                      ]),
                    ]),
                  ),
                );
              }),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: TextField(
                  controller: _discount,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'الخصم الإجمالي'),
                )),
                const SizedBox(width: 8),
                Expanded(child: TextField(
                  controller: _tax,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'الضريبة الإجمالية'),
                )),
              ]),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _currency,
                decoration: const InputDecoration(labelText: 'العملة'),
                items: const [
                  DropdownMenuItem(value: 'EGP', child: Text('EGP')),
                  DropdownMenuItem(value: 'USD', child: Text('USD')),
                  DropdownMenuItem(value: 'SAR', child: Text('SAR')),
                ],
                onChanged: (v) => setState(() => _currency = v ?? 'EGP'),
              ),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('تاريخ الاستحقاق'),
                subtitle: Text('${_due.day}/${_due.month}/${_due.year}'),
                trailing: TextButton(
                  onPressed: () async {
                    final date = await showDatePicker(
                      context: context,
                      initialDate: _due,
                      firstDate: DateTime.now().subtract(const Duration(days: 365)),
                      lastDate: DateTime.now().add(const Duration(days: 3650)),
                    );
                    if (date != null) setState(() => _due = date);
                  },
                  child: const Text('تغيير'),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        FilledButton(
          onPressed: () {
            final discount = double.tryParse(_discount.text.trim());
            final tax = double.tryParse(_tax.text.trim());
            if (_number.text.trim().isEmpty || discount == null || tax == null ||
                discount < 0 || tax < 0) return;
            final items = <Map<String,dynamic>>[];
            var subtotal = 0.0;
            for (final line in _lines) {
              final description = line.description.text.trim();
              final quantity = double.tryParse(line.quantity.text.trim());
              final unitPrice = double.tryParse(line.unitPrice.text.trim());
              if (description.isEmpty || description.length > 500 ||
                  quantity == null || quantity <= 0 ||
                  unitPrice == null || unitPrice < 0) return;
              subtotal += quantity * unitPrice;
              // line_total is a generated database column and must not be inserted.
              items.add({
                'description': description,
                'quantity': quantity,
                'unit_price': unitPrice,
              });
            }
            if (discount > subtotal) return;
            final total = subtotal - discount + tax;
            Navigator.pop(context, <String,dynamic>{
              'client_id': _client,
              'invoice_number': _number.text.trim(),
              'status': 'draft',
              'currency': _currency,
              'issue_date': DateTime.now().toIso8601String().substring(0, 10),
              'due_date': _due.toIso8601String().substring(0, 10),
              'subtotal': subtotal,
              'discount_amount': discount,
              'tax_amount': tax,
              'total_amount': total,
              'paid_amount': 0,
              'items': items,
            });
          },
          child: const Text('حفظ كمسودة'),
        ),
      ],
    ),
  );
}

class _ReversalDialog extends StatefulWidget {
 const _ReversalDialog({required this.remaining});
 final double remaining;
 @override State<_ReversalDialog> createState()=>_ReversalDialogState();
}
class _ReversalDialogState extends State<_ReversalDialog>{
 final _amount=TextEditingController();
 final _reason=TextEditingController();
 final _reference=TextEditingController();
 @override void dispose(){_amount.dispose();_reason.dispose();_reference.dispose();super.dispose();}
 @override Widget build(BuildContext context)=>Directionality(textDirection:Directionality.of(context),child:AlertDialog(
  title:const Text('طلب عكس قيد دفعة داخلي'),
  content:SizedBox(width: MediaQuery.sizeOf(context).width < 500 ? MediaQuery.sizeOf(context).width * .78 : 420,child:Column(mainAxisSize:MainAxisSize.min,children:[
   Text('المتاح لعكسه: ${widget.remaining.toStringAsFixed(2)}'),
   const SizedBox(height:8),
   TextField(controller:_amount,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'مبلغ عكس القيد')),
   const SizedBox(height:8),
   TextField(controller:_reason,minLines:2,maxLines:3,decoration:const InputDecoration(labelText:'سبب عكس القيد')),
   const SizedBox(height:8),
   TextField(controller:_reference,decoration:const InputDecoration(labelText:'مرجع مستند داعم (اختياري)')),
  ])),
  actions:[
   TextButton(onPressed:()=>Navigator.pop(context),child:const Text('إلغاء')),
   FilledButton(onPressed:(){
    final amount=double.tryParse(_amount.text.trim());
    final reason=_reason.text.trim();
    if(amount==null||amount<=0||amount>widget.remaining||reason.length<3)return;
    Navigator.pop(context,{'amount':amount,'reason':reason,'reference':_reference.text.trim().isEmpty?null:_reference.text.trim()});
   },child:const Text('إرسال للمراجعة')),
  ],
 ));
}

class _PaymentDialog extends StatefulWidget{const _PaymentDialog({required this.balance});final double balance;@override State<_PaymentDialog> createState()=>_PaymentDialogState();}
class _PaymentDialogState extends State<_PaymentDialog>{
 final _amount=TextEditingController();final _reference=TextEditingController();final _notes=TextEditingController();String _method='cash';
 @override void dispose(){_amount.dispose();_reference.dispose();_notes.dispose();super.dispose();}
 @override Widget build(BuildContext context)=>Directionality(textDirection:Directionality.of(context),child:AlertDialog(
  title:const Text('تسجيل دفعة على الفاتورة'),
  content:SizedBox(width: MediaQuery.sizeOf(context).width < 500 ? MediaQuery.sizeOf(context).width * .78 : 420,child:Column(mainAxisSize:MainAxisSize.min,children:[
   Text('الرصيد المتبقي: ${widget.balance.toStringAsFixed(2)}'),
   const SizedBox(height:8),TextField(controller:_amount,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'قيمة الدفعة')),
   const SizedBox(height:8),DropdownButtonFormField<String>(initialValue:_method,decoration:const InputDecoration(labelText:'طريقة الدفع'),items:const[DropdownMenuItem(value:'cash',child:Text('نقدًا')),DropdownMenuItem(value:'bank_transfer',child:Text('تحويل بنكي')),DropdownMenuItem(value:'instapay',child:Text('إنستاباي')),DropdownMenuItem(value:'card',child:Text('بطاقة')),DropdownMenuItem(value:'other',child:Text('أخرى'))],onChanged:(v)=>setState(()=>_method=v??'cash')),
   const SizedBox(height:8),TextField(controller:_reference,decoration:const InputDecoration(labelText:'رقم مرجعي (اختياري)')),
   const SizedBox(height:8),TextField(controller:_notes,decoration:const InputDecoration(labelText:'ملاحظات')),
  ])),
  actions:[
   TextButton(onPressed:()=>Navigator.pop(context),child:const Text('إلغاء')),
   FilledButton(onPressed:(){final a=double.tryParse(_amount.text.trim());if(a==null||a<=0||a>widget.balance)return;Navigator.pop(context,{'amount':a,'payment_method':_method,'reference':_reference.text.trim().isEmpty?null:_reference.text.trim(),'notes':_notes.text.trim().isEmpty?null:_notes.text.trim()});},child:const Text('تأكيد الدفعة')),
  ],
 ));
}


class _InvoicesHero extends StatelessWidget {
  const _InvoicesHero();
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(19),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(23),
      gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF2563EB), Color(0xFF173B86), Color(0xFF080A0F)]),
      boxShadow: [BoxShadow(color: const Color(0xFF2563EB).withOpacity(.13), blurRadius: 22, offset: const Offset(0, 9))],
    ),
    child: const Row(children: [
      _InvoicesHeroMark(),
      SizedBox(width: 13),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('CODEX BILLING', style: TextStyle(color: Color(0xFFDCE8FF), fontSize: 9, letterSpacing: 1.3, fontWeight: FontWeight.w900)),
        SizedBox(height: 4),
        Text('فواتير العملاء', style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900)),
        SizedBox(height: 4),
        Text('إنشاء الفواتير ومتابعة التحصيل والأرصدة المستحقة لكل عميل.', style: TextStyle(color: Color(0xFFDCE8FF), fontSize: 10, height: 1.4)),
      ])),
    ]),
  );
}

class _InvoicesHeroMark extends StatelessWidget {
  const _InvoicesHeroMark();
  @override
  Widget build(BuildContext context) => Container(
    width: 48, height: 48,
    decoration: BoxDecoration(color: Colors.white.withOpacity(.14), borderRadius: BorderRadius.circular(15), border: Border.all(color: Colors.white.withOpacity(.18))),
    child: const Icon(Icons.receipt_long_rounded, color: Colors.white, size: 25),
  );
}
