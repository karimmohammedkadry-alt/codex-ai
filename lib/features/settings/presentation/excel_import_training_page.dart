import 'dart:convert';
import '../../../core/widgets/codex_loading_skeleton.dart';
import 'dart:typed_data';
import 'package:cross_file/cross_file.dart';
import 'package:share_plus/share_plus.dart';
import 'package:excel_plus/excel_plus.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/localization/codex_localization.dart';
import '../../../core/security/access_policy.dart';
import '../../../core/widgets/codex_page_header.dart';
import '../../../core/utils/uuid.dart';
import '../../clients/data/client_excel_codec.dart';

class ExcelImportTrainingPage extends ConsumerStatefulWidget {
  const ExcelImportTrainingPage({super.key});
  @override
  ConsumerState<ExcelImportTrainingPage> createState() => _ExcelImportTrainingPageState();
}
class _ExcelImportTrainingPageState extends ConsumerState<ExcelImportTrainingPage> {
  static const fields = <String,String>{'full_name':'اسم العميل','phone':'رقم الهاتف','company_name':'الشركة','email':'البريد الإلكتروني','address':'العنوان','status':'الحالة','notes':'ملاحظات'};
  final name = TextEditingController();
  bool _nameInitialized = false;
  final mapping = <String,String?>{};
  List<String> headers = [];
  List<Map<String,dynamic>> templates = [];
  List<Map<String,dynamic>> importHistory = [];
  String? sampleName, message;
  bool busy=false, loading=true, failed=false;
  SupabaseClient get db {
    final client = ref.read(supabaseClientProvider);
    if (client == null) throw StateError('اتصال Supabase غير متاح. سجّل الدخول ثم حاول مرة أخرى.');
    return client;
  }
  @override void initState(){super.initState(); for(final k in fields.keys){mapping[k]=null;} Future.microtask(loadTemplates);}
  @override void didChangeDependencies(){super.didChangeDependencies();if(!_nameInitialized){name.text=codexText(context, 'قالب العملاء');_nameInitialized=true;}}
  @override void dispose(){name.dispose();super.dispose();}
  String normalizePhone(String raw) => normalizeExcelPhone(raw);
  String norm(String s)=>s.trim().toLowerCase().replaceAll(RegExp(r'[\s_\-]+'),'').replaceAll('أ','ا').replaceAll('إ','ا').replaceAll('آ','ا').replaceAll('ة','ه');
  String? guess(String h){
    const aliases=<String,List<String>>{
      'full_name':['name','fullname','clientname','الاسم','اسم العميل','اسمالعميل','اسم النشاط','اسم المنشأة','اسم النشاط التجاري'],
      'phone':['phone','mobile','telephone','phonenumber','الهاتف','رقمالهاتف','الموبايل','رقمالموبايل'],
      'company_name':['company','companyname','business','الشركة','اسم الشركة'],
      'email':['email','emailaddress','البريدالالكتروني','البريد الإلكتروني','الايميل'],
      'address':['address','location','العنوان'],'status':['status','stage','الحالة','حالة العميل'],'notes':['notes','note','comments','ملاحظات']};
    for(final e in aliases.entries){if(e.value.any((a)=>norm(a)==norm(h)))return e.key;} return null;
  }
  void notify(String s,{bool error=false}){if(!mounted)return;setState((){message=codexText(context,s);failed=error;});}
  Future<void> loadTemplates() async {
    setState(()=>loading=true);
    try{
      final policy = await ref.read(accessPolicyProvider.future);
      final canImport = policy?.allows(CodexPermission.importClients) == true;
      final canManageTemplates = policy?.allows(CodexPermission.manageSettings) == true;
      if (!canImport && !canManageTemplates) {
        throw StateError('لا تملك صلاحية استخدام استيراد Excel.');
      }
      final rows=await db.from('excel_import_templates').select('id,name,column_mapping').eq('entity_type','clients').order('created_at',ascending:false);
      // Import history is protected by clients.import; template management may
      // be available to Settings managers who do not have permission to import.
      final history = canImport
          ? await db.from('client_import_batches')
              .select('id,file_name,status,total_rows,imported_rows,skipped_rows,error_rows,created_at,summary')
              .order('created_at',ascending:false).limit(10)
          : <dynamic>[];
      if(!mounted)return;
      setState((){
        templates=rows.map((e)=>Map<String,dynamic>.from(e)).toList();
        importHistory=history.map((e)=>Map<String,dynamic>.from(e)).toList();
      });
    }
    catch(e){notify('تعذر تحميل قوالب الاستيراد. تحقق من الاتصال والصلاحيات.',error:true);} finally{if(mounted)setState(()=>loading=false);}
  }
  Future<void> chooseSample() async {
    try{
      final f=await FilePicker.pickFile(
        type:FileType.custom,allowedExtensions:['xlsx'],
      );
      if(f==null)return;
      final bytes=await f.readAsBytes();
      if(bytes.isEmpty||bytes.length>20*1024*1024) {
        throw Exception('ملف Excel فارغ أو أكبر من 20 ميجابايت.');
      }
      final book=await Excel.decodeBytesAsync(bytes);
      if(book.tables.isEmpty)throw Exception('الملف لا يحتوي على أوراق بيانات.');
      final sheetName=await _chooseSheetName(book.tables.keys.toList());
      if(sheetName==null)return;
      final selectedSheet=book.tables[sheetName];
      if(selectedSheet==null||selectedSheet.rows.isEmpty)throw Exception('الورقة لا تحتوي على صف عناوين.');
      final h=selectedSheet.rows.first.map((c)=>_cellText(c).trim()).toList();
      while(h.isNotEmpty&&h.last.isEmpty){h.removeLast();}
      if(h.isEmpty||h.any((e)=>e.isEmpty))throw Exception('يجب تسمية كل الأعمدة المستخدمة وإزالة الأعمدة الفارغة.');
      final normalized=h.map(norm).toList();
      if(normalized.toSet().length!=normalized.length)throw Exception('هناك عناوين أعمدة مكررة. غيّر أسماء الأعمدة لتكون فريدة.');
      setState(() { headers = h; sampleName = f.name; });
      for(final k in fields.keys){mapping[k]=h.cast<String?>().firstWhere((v)=>v!=null&&guess(v)==k,orElse:()=>null);}
      setState((){});notify('تمت قراءة الأعمدة. راجع المطابقة قبل الحفظ.');
    }catch(e){notify('تعذر قراءة ملف Excel. تأكد من سلامة الملف ووجود عناوين أعمدة صحيحة.',error:true);}
  }
  Future<void> saveTemplate() async {
    if(headers.isEmpty)return notify('ارفع ملفًا نموذجيًا أولًا.',error:true);
    if(name.text.trim().isEmpty||mapping['full_name']==null||mapping['phone']==null)return notify('اسم القالب وتحديد عمود الاسم والهاتف مطلوبة.',error:true);
    setState(()=>busy=true);
    try{final uid=db.auth.currentUser?.id;if(uid==null)throw const AuthException('انتهت جلسة الدخول.');
      final map=<String,String>{};mapping.forEach((k,v){if(v!=null&&v.isNotEmpty)map[k]=v;});
      await db.from('excel_import_templates').upsert({'name':name.text.trim(),'entity_type':'clients','column_mapping':map,'source_headers':headers,'created_by_uid':uid,'updated_at':DateTime.now().toUtc().toIso8601String()},onConflict:'created_by_uid,name');
      await loadTemplates();notify('تم حفظ القالب. سيستخدمه CODEX لمطابقة أعمدة ملفات العملاء القادمة.');
    }catch(e){notify('تعذر حفظ قالب الاستيراد. تحقق من البيانات والصلاحيات.',error:true);}finally{if(mounted)setState(()=>busy=false);}
  }
  String statusValue(String raw){switch(norm(raw)){
    case 'contacted':case 'تمالتواصل':return 'contacted';case 'interested':case 'مهتم':return 'interested';
    case 'qualified':case 'مؤهل':return 'qualified';case 'converted':case 'تمالتحويل':return 'converted';
    case 'notinterested':case 'غيرمهتم':return 'not_interested';case 'inactive':case 'غيرنشط':return 'inactive';default:return 'new';}}
  String _cellText(Data? cell) => excelCellToText(cell?.value);

  String _sheetValue(List<Data?> row, Map<String,int> indexes, String key) {
    final index = indexes[key];
    if (index == null || index >= row.length) return '';
    return _cellText(row[index]).trim();
  }

  Future<String?> _chooseSheetName(List<String> sheetNames) async {
    if (sheetNames.isEmpty) return null;
    if (sheetNames.length == 1) return sheetNames.first;
    return showDialog<String>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: Directionality.of(dialogContext),
        child: AlertDialog(
          title: Text(codexText(context, 'اختر ورقة Excel')),
          content: SizedBox(
            width: 420,
            child: ListView(
              shrinkWrap: true,
              children: sheetNames.map((sheet) => ListTile(
                leading: const Icon(Icons.table_chart_outlined),
                title: Text(sheet),
                onTap: () => Navigator.pop(dialogContext, sheet),
              )).toList(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(codexText(context, 'إلغاء')),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _downloadImportErrors(String batchId) async {
    try {
      final allRows = await db.from('client_import_rows')
          .select('row_number,raw_data,normalized_data,validation_errors,row_status')
          .eq('batch_id', batchId)
          .order('row_number');
      final rows = allRows.where((row) {
        final status = row['row_status']?.toString() ?? '';
        final errors = row['validation_errors'];
        return ['invalid', 'duplicate', 'skipped'].contains(status) ||
            (errors is List && errors.isNotEmpty);
      }).toList();
      if (rows.isEmpty) {
        notify('لا توجد صفوف مرفوضة أو بها ملاحظات تحقق في هذه العملية.');
        return;
      }
      final book = Excel.createExcel();
      final sheet = book['Import Errors'];
      sheet.appendRow([
        'Excel Row', 'Status', 'Validation Errors', 'Original Row (JSON)',
        'Normalized Data (JSON)',
      ].map((value) => TextCellValue(value)).toList());
      for (final row in rows) {
        sheet.appendRow([
          row['row_number']?.toString() ?? '',
          row['row_status']?.toString() ?? '',
          (row['validation_errors'] is List)
              ? (row['validation_errors'] as List).join(' | ')
              : (row['validation_errors']?.toString() ?? ''),
          jsonEncode(row['raw_data'] ?? <String, dynamic>{}),
          jsonEncode(row['normalized_data'] ?? <String, dynamic>{}),
        ].map((value) => TextCellValue(value)).toList());
      }
      final bytes = book.encode();
      if (bytes == null || bytes.isEmpty) throw StateError('تعذر إنشاء تقرير الأخطاء.');
      String? auditWarning;
      try {
        await db.rpc('log_client_export', params: {
          'p_export_type': 'client_import_errors',
          'p_row_count': rows.length,
          'p_filters': {'batch_id': batchId},
        });
      } catch (error) {
        // Audit logging must not prevent the user from receiving the error report.
        auditWarning = error.toString();
      }
      await SharePlus.instance.share(ShareParams(
        files: [
          XFile.fromData(
            Uint8List.fromList(bytes),
            name: 'CODEX_Import_Errors.xlsx',
            mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
          ),
        ],
        text: 'تقرير أخطاء استيراد CODEX',
        fileNameOverrides: const ['CODEX_Import_Errors.xlsx'],
      ));
      notify(auditWarning == null
          ? codexText(context, 'تم تجهيز تقرير الأخطاء: ') + rows.length.toString() + codexText(context, ' صف.')
          : codexText(context, 'تم تجهيز التقرير، لكن تعذر تسجيل عملية التصدير في سجل التدقيق.'));
    } catch (error) {
      notify('تعذر تنزيل تقرير الأخطاء. تحقق من الاتصال والصلاحيات ثم حاول مرة أخرى.', error: true);
    }
  }

  Future<void> importUsing([Map<String,dynamic>? template]) async {
    final access = await ref.read(accessPolicyProvider.future);
    if (!access.allows(CodexPermission.importClients)) {
      return notify('حسابك لا يملك صلاحية استيراد العملاء. اطلب تفعيل clients.import.', error: true);
    }
    setState(() => busy = true);
    try {
      final f = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['xlsx'],
      );
      if (f == null) return;
      final bytes = await f.readAsBytes();
      if (bytes.isEmpty || bytes.length > 20 * 1024 * 1024) {
        throw Exception('ملف Excel فارغ أو أكبر من 20 ميجابايت.');
      }
      final book = await Excel.decodeBytesAsync(bytes);
      if (book.tables.isEmpty) throw Exception('لا توجد أوراق بيانات في الملف.');
      final sheetNames = book.tables.keys.toList();
      final sheetName = sheetNames.contains('قاعدة البيانات الكاملة')
          ? 'قاعدة البيانات الكاملة'
          : await _chooseSheetName(sheetNames);
      if (sheetName == null) return;
      final selectedSheet = book.tables[sheetName];
      if (selectedSheet == null) throw Exception('تعذر فتح ورقة Excel المختارة.');
      final rows = selectedSheet.rows;
      if (rows.length < 2) throw Exception('الورقة المختارة لا تحتوي على سجلات للاستيراد.');

      final rawHeaders = rows.first.map((cell) => _cellText(cell).trim()).toList();
      while (rawHeaders.isNotEmpty && rawHeaders.last.isEmpty) {
        rawHeaders.removeLast();
      }
      if (rawHeaders.isEmpty || rawHeaders.any((header) => header.isEmpty)) {
        throw Exception('تأكد من تسمية كل الأعمدة المستخدمة وإزالة الأعمدة الفارغة.');
      }
      final heads = rawHeaders.map(norm).toList();
      if (heads.toSet().length != heads.length) {
        throw Exception('توجد عناوين أعمدة مكررة في الورقة المختارة.');
      }

      final isCodexSalesPack = sheetName.trim() == 'قاعدة البيانات الكاملة';
      final indexes = <String, int>{};
      if (isCodexSalesPack) {
        const nativeColumns = <String, String>{
          'full_name':'اسم النشاط','phone':'الهاتف','address':'العنوان','email':'البريد الإلكتروني',
          'lead_id':'ID','sector':'القطاع','city':'المحافظة / المدينة','phone_status':'حالة الهاتف',
          'whatsapp_status':'WhatsApp','website':'الموقع الإلكتروني','website_status':'حالة الموقع',
          'social_links':'روابط السوشيال','lead_classification':'تصنيف الفرصة',
          'problem_or_need':'المشكلة / الاحتياج','directory_url':'رابط دليل النشاط',
          'contact_reason':'سبب التواصل','codex_service':'خدمة CODEX المقترحة',
          'reference_price':'السعر المرجعي الرسمي','proposed_offer':'العرض المبدئي المقترح',
          'initial_priority':'أولوية أولية','verified_date':'تاريخ التحقق',
          'contact_status':'حالة التواصل','next_step':'الخطوة التالية','source_notes':'ملاحظات',
        };
        for (final entry in nativeColumns.entries) {
          final index = heads.indexOf(norm(entry.value));
          if (index >= 0) indexes[entry.key] = index;
        }
      } else {
        final savedMapping = template?['column_mapping'];
        final saved = savedMapping is Map
            ? Map<String, dynamic>.from(savedMapping)
            : <String, dynamic>{};
        saved.forEach((key, value) {
          final index = heads.indexOf(norm(value?.toString() ?? ''));
          if (index >= 0) indexes[key] = index;
        });
      }
      if (!indexes.containsKey('full_name') || !indexes.containsKey('phone')) {
        throw Exception(isCodexSalesPack
            ? 'لم أجد عمودي اسم النشاط والهاتف في الورقة المختارة.'
            : 'عناوين الأعمدة لا تطابق القالب المحفوظ. أعد تدريب القالب.');
      }

      final uid = db.auth.currentUser?.id;
      if (uid == null) throw const AuthException('انتهت جلسة الدخول. سجّل الدخول مجددًا.');
      final preparedRows = <Map<String, dynamic>>[];
      final seenKeys = <String>{};
      var duplicateInFile = 0;
      var missingPhones = 0;
      var invalidPhones = 0;
      var numericPhones = 0;
      var invalidNames = 0;
      final preview = <List<String>>[];

      for (var rowIndex = 1; rowIndex < rows.length; rowIndex++) {
        final row = rows[rowIndex];
        final rawData = <String, dynamic>{};
        for (var column = 0; column < rawHeaders.length; column++) {
          final value = column < row.length ? _cellText(row[column]) : '';
          rawData[rawHeaders[column]] = value.trim();
        }
        if (rawData.values.every((value) => value.toString().trim().isEmpty)) {
          preparedRows.add({
            'row_number': rowIndex + 1,
            'raw_data': rawData,
            'row_status': 'skipped',
            'validation_errors': ['صف فارغ'],
          });
          continue;
        }

        final nameValue = _sheetValue(row, indexes, 'full_name');
        final phoneValue = _sheetValue(row, indexes, 'phone');
        final phoneColumnIndex = indexes['phone'];
        final phoneCell = phoneColumnIndex != null && phoneColumnIndex < row.length
            ? row[phoneColumnIndex]
            : null;
        final phoneStoredAsNumber = phoneCell?.value is IntCellValue ||
            phoneCell?.value is DoubleCellValue;
        final normalizedPhone = normalizePhone(phoneValue);
        final phoneIsValid = isValidExcelPhone(phoneValue);
        final nameKey = normalizeExcelBusinessName(nameValue);
        final leadId = _sheetValue(row, indexes, 'lead_id');
        final errors = <String>[];
        var rowStatus = 'valid';

        if (nameValue.isEmpty) {
          rowStatus = 'invalid';
          invalidNames++;
          errors.add('اسم العميل مطلوب');
        }
        if (phoneValue.isEmpty) {
          missingPhones++;
          if (isCodexSalesPack) errors.add('رقم الهاتف غير موجود؛ يحتاج استكمالًا يدويًا');
        } else if (!phoneIsValid) {
          invalidPhones++;
          if (isCodexSalesPack) {
            errors.add('رقم الهاتف قصير أو غير مكتمل؛ يحتاج مراجعة يدوية');
          } else {
            rowStatus = 'invalid';
            errors.add('رقم الهاتف غير صالح؛ يجب أن يحتوي على 10 إلى 13 رقمًا');
          }
        }
        if (phoneStoredAsNumber) {
          numericPhones++;
          errors.add('رقم الهاتف مخزن كقيمة رقمية؛ راجع الصفر الأول واجعل عمود الهاتف نصًا في Excel.');
          if (!isCodexSalesPack) rowStatus = 'invalid';
        }

        final duplicateKey = leadId.isNotEmpty
            ? 'lead:' + leadId
            : (normalizedPhone.isNotEmpty && nameKey.isNotEmpty
                ? normalizedPhone + '|' + nameKey
                : '');
        if (rowStatus == 'valid' && duplicateKey.isNotEmpty && !seenKeys.add(duplicateKey)) {
          rowStatus = 'duplicate';
          duplicateInFile++;
          errors.add('مكرر داخل ملف Excel');
        }

        final city = _sheetValue(row, indexes, 'city');
        final street = _sheetValue(row, indexes, 'address');
        final address = [city, street].where((value) => value.isNotEmpty).join(' — ');
        final sourceNotes = _sheetValue(row, indexes, 'source_notes');
        final reason = _sheetValue(row, indexes, 'contact_reason');
        final nextStep = _sheetValue(row, indexes, 'next_step');
        final importedNotes = _sheetValue(row, indexes, 'notes');
        final notesParts = [
          if (importedNotes.isNotEmpty) importedNotes,
          if (sourceNotes.isNotEmpty) sourceNotes,
          if (reason.isNotEmpty) 'سبب التواصل: ' + reason,
          if (nextStep.isNotEmpty) 'الخطوة التالية: ' + nextStep,
        ];
        final customFields = <String, dynamic>{};
        for (final key in [
          'lead_id','sector','city','phone_status','whatsapp_status','website',
          'website_status','social_links','lead_classification','problem_or_need',
          'directory_url','contact_reason','codex_service','reference_price',
          'proposed_offer','initial_priority','verified_date','contact_status',
          'next_step','source_notes',
        ]) {
          final value = _sheetValue(row, indexes, key);
          if (value.isNotEmpty) customFields[key] = value;
        }
        if (isCodexSalesPack && phoneStoredAsNumber) {
          customFields['phone_status'] = 'رقم الهاتف مخزن كرقم؛ يحتاج مراجعة الصفر الأول من المصدر';
        } else if (isCodexSalesPack && phoneValue.isEmpty) {
          customFields['phone_status'] = 'لا يوجد رقم هاتف في المصدر';
        } else if (isCodexSalesPack && !phoneIsValid) {
          customFields['phone_status'] = 'رقم قصير/غير مكتمل؛ يحتاج مراجعة يدوية';
        }

        final clientData = <String, dynamic>{
          'full_name': nameValue,
          'phone': phoneStoredAsNumber || !phoneIsValid ? null : normalizedPhone,
          'company_name': _sheetValue(row, indexes, 'company_name').isEmpty
              ? nameValue
              : _sheetValue(row, indexes, 'company_name'),
          'email': _sheetValue(row, indexes, 'email').isEmpty
              ? null
              : _sheetValue(row, indexes, 'email'),
          'address': address.isEmpty ? null : address,
          'status': isCodexSalesPack ? 'new' : statusValue(_sheetValue(row, indexes, 'status')),
          'notes': notesParts.isEmpty
              ? (isCodexSalesPack ? 'فرصة استكشافية — لم يتم التواصل بعد.' : null)
              : notesParts.join('\n'),
          'source': isCodexSalesPack ? 'CODEX Sales Contact Pack' : 'Excel Import',
          'custom_fields': customFields,
        };

        if (preview.length < 15) {
          preview.add([
            nameValue,
            phoneValue,
            clientData['company_name']?.toString() ?? '',
            rowStatus == 'valid' && errors.isEmpty ? 'جاهز' : errors.join('؛ '),
          ]);
        }
        preparedRows.add({
          'row_number': rowIndex + 1,
          'raw_data': rawData,
          'client_data': clientData,
          'row_status': rowStatus,
          'validation_errors': errors,
        });
      }

      if (preparedRows.isEmpty) throw Exception('لا توجد صفوف قابلة للمعالجة.');
      final validRows = preparedRows.where((row) => row['row_status'] == 'valid').length;
      if (validRows > 500) {
        throw Exception('الملف يحتوي على أكثر من 500 سجل صالح. قسّمه إلى ملفات أصغر.');
      }

      final approved = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => Directionality(
          textDirection: Directionality.of(context),
          child: AlertDialog(
            title: Text(codexText(context, 'معاينة الاستيراد قبل التنفيذ')),
            content: SizedBox(
              width: 620,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(codexText(context, 'الملف: ') + f.name),
                    Text(codexText(context, 'الورقة المختارة: ') + sheetName),
                    Text(codexText(context, 'إجمالي الصفوف: ') + (rows.length - 1).toString()),
                    Text(codexText(context, 'صفوف صالحة مبدئيًا: ') + validRows.toString()),
                    Text(codexText(context, 'مكرر داخل الملف: ') + duplicateInFile.toString()),
                    Text(codexText(context, 'أسماء ناقصة: ') + invalidNames.toString()),
                    Text(codexText(context, 'بدون هاتف: ') + missingPhones.toString()),
                    Text(codexText(context, 'أرقام غير صالحة: ') + invalidPhones.toString()),
                    Text(codexText(context, 'أرقام مخزنة كقيم رقمية وتحتاج مراجعة: ') + numericPhones.toString()),
                    const SizedBox(height: 12),
                    Text(codexText(context, 'معاينة أول 15 صفًا مع حالة التحقق'), style: const TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: DataTable(
                        columns: [
                          DataColumn(label: Text(codexText(context, 'الاسم'))),
                          DataColumn(label: Text(codexText(context, 'الهاتف'))),
                          DataColumn(label: Text(codexText(context, 'الشركة'))),
                          DataColumn(label: Text(codexText(context, 'الحالة / الأخطاء'))),
                        ],
                        rows: preview.map((values) => DataRow(
                          cells: values.map((value) => DataCell(
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 180),
                              child: Text(value, maxLines: 2, overflow: TextOverflow.ellipsis),
                            ),
                          )).toList(),
                        )).toList(),
                      ),
                    ),
                    if (isCodexSalesPack) ...[
                      const SizedBox(height: 10),
                      Text(
                        codexText(context, 'تنبيه: الفرص التي ينقصها الهاتف أو تحتاج تحققًا ستظل محفوظة كفرص جديدة، مع إظهارها في تقرير الأخطاء للمراجعة.'),
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: Text(codexText(context, 'إلغاء')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: Text(codexText(context, 'تأكيد الاستيراد')),
              ),
            ],
          ),
        ),
      );
      if (approved != true) return;

      final batchId = generateUuidV4();
      final result = await db.rpc('import_clients_excel_atomic', params: {
        'p_batch_id': batchId,
        'p_file_name': f.name,
        'p_sheet_name': sheetName,
        'p_rows': preparedRows,
      });
      final summary = result is Map
          ? Map<String, dynamic>.from(result)
          : <String, dynamic>{};
      await loadTemplates();
      final imported = summary['imported_rows'] ?? 0;
      final duplicates = summary['duplicate_rows'] ?? duplicateInFile;
      final errors = summary['error_rows'] ?? 0;
      final skipped = summary['skipped_rows'] ?? 0;
      notify(
        codexText(context, 'انتهى الاستيراد الذري من ورقة "') + sheetName +
        codexText(context, '". تمت إضافة ') + imported.toString() +
        codexText(context, ' سجل، وتخطي ') + skipped.toString() +
        codexText(context, '، ومكررات ') + duplicates.toString() +
        codexText(context, '، وأخطاء ') + errors.toString() +
        codexText(context, '. يمكنك تنزيل تقرير الصفوف المكررة والأخطاء من سجل الاستيراد.'),
        error: summary['status'] == 'failed',
      );
    } catch (error) {
      notify('تعذر إتمام الاستيراد. راجع ملف البيانات والصلاحيات ثم حاول مرة أخرى.', error: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override Widget build(BuildContext context){
    final policy=ref.watch(accessPolicyProvider);
    return Directionality(textDirection:Directionality.of(context),child:Scaffold(appBar:AppBar(title:Text(codexText(context, 'تدريب استيراد Excel'))),body:policy.when(
      loading:()=>const CodexLoadingSkeleton(),error:(e,_)=>Center(child:Text(codexText(context, 'تعذر التحقق من الصلاحيات. حاول تحديث الصفحة.'))),
      data:(p)=>(!p.allows(CodexPermission.manageSettings)&&!p.allows(CodexPermission.importClients))?Center(child:Text(codexText(context, 'لا تملك صلاحية استخدام استيراد Excel.'))):ListView(padding:const EdgeInsets.all(18),children:[
         CodexPageHeader(
           icon: Icons.table_view_outlined,
           title: codexText(context, 'تدريب استيراد Excel'),
           subtitle: codexText(context, 'جهّز قوالب مطابقة الأعمدة واستورد بيانات العملاء بطريقة منظمة.'),
         ),
         const SizedBox(height: 14),
        if(p.allows(CodexPermission.manageSettings)) Card(child:Padding(padding:const EdgeInsets.all(18),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(codexText(context, 'درّب CODEX على شكل ملف Excel'),style:const TextStyle(fontWeight:FontWeight.w900,fontSize:18)),const SizedBox(height:8),
          Text(codexText(context, 'ارفع نموذجًا مرة واحدة، وطابق عناوين أعمدته مع حقول العملاء، ثم احفظ القالب. النظام يحفظ قواعد المطابقة وليس محتوى الملف؛ هذا إعداد للاستيراد وليس تدريبًا لنموذج ذكاء اصطناعي.')), 
          const SizedBox(height:14),TextField(controller:name,decoration:InputDecoration(labelText:codexText(context, 'اسم القالب'))),const SizedBox(height:10),
          OutlinedButton.icon(onPressed:busy?null:chooseSample,icon:const Icon(Icons.upload_file),label:Text(sampleName??codexText(context, 'رفع ملف Excel نموذجي (.xlsx)'))),
          if(headers.isNotEmpty)...[const SizedBox(height:12),Text(codexText(context, 'راجع مطابقة الأعمدة'),style:const TextStyle(fontWeight:FontWeight.w800)),
            ...fields.entries.map((e)=>Padding(padding:const EdgeInsets.only(top:8),child:DropdownButtonFormField<String?>(initialValue:mapping[e.key],decoration:InputDecoration(labelText:codexText(context, e.value)),items:[DropdownMenuItem<String?>(value:null,child:Text(codexText(context, 'غير محدد'))),...headers.map((h)=>DropdownMenuItem<String?>(value:h,child:Text(h.isEmpty?codexText(context, '(بدون عنوان)'):h)))],onChanged:busy?null:(v)=>setState(()=>mapping[e.key]=v)))),
            const SizedBox(height:12),FilledButton.icon(onPressed:busy?null:saveTemplate,icon:const Icon(Icons.save),label:Text(codexText(context, 'حفظ قالب التدريب')))]
        ]))),
        if(p.allows(CodexPermission.importClients)) ...[
          const SizedBox(height:14),
          Card(child:Padding(padding:const EdgeInsets.all(18),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text(codexText(context, 'استيراد ملف العملاء'),style:const TextStyle(fontWeight:FontWeight.w900,fontSize:16)),
            const SizedBox(height:8),
            Text(codexText(context, 'يمكنك استيراد ملف CODEX Sales Contact Pack مباشرة دون إنشاء قالب مسبق. سيختار النظام ورقة «قاعدة البيانات الكاملة» تلقائيًا إن وُجدت.')), 
            const SizedBox(height:10),
            FilledButton.icon(
              onPressed: busy ? null : () => importUsing(),
              icon: const Icon(Icons.file_upload_outlined),
              label: Text(codexText(context, 'استيراد ملف Excel مباشرة')),
            ),
            const Divider(height:28),
            Text(codexText(context, 'القوالب المحفوظة'),style:const TextStyle(fontWeight:FontWeight.w900,fontSize:16)),const SizedBox(height:8),
            if(loading)const LinearProgressIndicator()else if(templates.isEmpty)Text(codexText(context, 'لا توجد قوالب محفوظة بعد.'))
            else ...templates.map((t)=>ListTile(contentPadding:EdgeInsets.zero,leading:const Icon(Icons.table_chart_outlined),title:Text(t['name']?.toString()??codexText(context, 'قالب')),subtitle:Text(codexText(context, 'مطابقة ${(t['column_mapping'] as Map?)?.length ?? 0} أعمدة')),trailing:IconButton(onPressed:busy?null:()=>importUsing(t),tooltip:codexText(context, 'استيراد بهذا القالب'),icon:const Icon(Icons.file_upload_outlined))))
          ]))),
          const SizedBox(height:14),
          Card(child:Padding(padding:const EdgeInsets.all(18),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text(codexText(context, 'سجل عمليات الاستيراد'),style:const TextStyle(fontWeight:FontWeight.w900,fontSize:16)),
            if(importHistory.isEmpty)Padding(padding:const EdgeInsets.only(top:8),child:Text(codexText(context, 'لا توجد عمليات استيراد مسجلة بعد.')))
            else ...importHistory.map((b)=>ListTile(
              contentPadding:EdgeInsets.zero,
              leading:Icon(b['status']=='completed'?Icons.check_circle_outline:Icons.error_outline,color:b['status']=='completed'?Colors.green:Theme.of(context).colorScheme.error),
              title:Text(b['file_name']?.toString()??codexText(context, 'ملف Excel')),
              subtitle:Text(codexText(context, 'تم استيراد ${b['imported_rows']??0} من ${b['total_rows']??0} صف • تم تخطي ${b['skipped_rows']??0} • أخطاء ${b['error_rows']??0}')),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(codexText(context, b['status']=='completed'?'مكتمل':b['status']=='processing'?'جارٍ':'فشل'),style:const TextStyle(fontSize:11)),
                  IconButton(
                    tooltip: codexText(context, 'تنزيل تقرير الأخطاء'),
                    onPressed: busy || b['id'] == null ? null : () => _downloadImportErrors(b['id'].toString()),
                    icon: const Icon(Icons.download_for_offline_outlined),
                  ),
                ],
              ),
            )),
          ]))),
        ],
        if(busy)const Padding(padding:EdgeInsets.all(12),child:LinearProgressIndicator()),
        if(message!=null)Padding(padding:const EdgeInsets.only(top:12),child:Text(message ?? '',style:TextStyle(color:failed?Theme.of(context).colorScheme.error:Colors.green.shade700,fontWeight:FontWeight.w600)))
      ]))));
  }
}
