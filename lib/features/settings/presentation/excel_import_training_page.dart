import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import '../../../core/utils/uuid.dart';

class ExcelImportTrainingPage extends ConsumerStatefulWidget {
  const ExcelImportTrainingPage({super.key});
  @override
  ConsumerState<ExcelImportTrainingPage> createState() => _ExcelImportTrainingPageState();
}
class _ExcelImportTrainingPageState extends ConsumerState<ExcelImportTrainingPage> {
  static const fields = <String,String>{'full_name':'اسم العميل','phone':'رقم الهاتف','company_name':'الشركة','email':'البريد الإلكتروني','address':'العنوان','status':'الحالة','notes':'ملاحظات'};
  final name = TextEditingController(text:'قالب العملاء');
  final mapping = <String,String?>{};
  List<String> headers = [];
  List<Map<String,dynamic>> templates = [];
  List<Map<String,dynamic>> importHistory = [];
  String? sampleName, message;
  bool busy=false, loading=true, failed=false;
  SupabaseClient get db => ref.read(supabaseClientProvider)!;
  @override void initState(){super.initState(); for(final k in fields.keys){mapping[k]=null;} Future.microtask(loadTemplates);}
  @override void dispose(){name.dispose();super.dispose();}
  String normalizePhone(String raw) {
    final digits = raw.replaceAllMapped(RegExp(r'[٠-٩۰-۹]'), (match) {
      final rune = match.group(0)!.runes.first;
      return String.fromCharCode(rune >= 0x06F0 ? rune - 0x06F0 + 48 : rune - 0x0660 + 48);
    });
    final normalized = digits.replaceAll(RegExp(r'[^0-9]'), '');
    if (normalized.startsWith('0020') && normalized.length == 14) {
      return '0' + normalized.substring(4);
    }
    if (normalized.startsWith('20') && normalized.length == 12) {
      return '0' + normalized.substring(2);
    }
    return normalized;
  }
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
  void notify(String s,{bool error=false}){if(!mounted)return;setState((){message=s;failed=error;});}
  Future<void> loadTemplates() async {
    setState(()=>loading=true);
    try{
      final rows=await db.from('excel_import_templates').select('id,name,column_mapping').eq('entity_type','clients').order('created_at',ascending:false);
      final history=await db.from('client_import_batches')
          .select('id,file_name,status,total_rows,imported_rows,skipped_rows,error_rows,created_at,summary')
          .order('created_at',ascending:false).limit(10);
      if(!mounted)return;
      setState((){
        templates=rows.map((e)=>Map<String,dynamic>.from(e)).toList();
        importHistory=history.map((e)=>Map<String,dynamic>.from(e)).toList();
      });
    }
    catch(e){notify('تعذر تحميل القوالب: $e',error:true);} finally{if(mounted)setState(()=>loading=false);}
  }
  Future<void> chooseSample() async {
    try{
      final f=await FilePicker.pickFile(
        type:FileType.custom,allowedExtensions:['xlsx'],
      );
      if(f==null)return;
      final fileSize=f.lengthSync()??await f.length();
      if(fileSize==null||fileSize<=0||fileSize>20*1024*1024) {
        throw Exception('ملف Excel فارغ أو أكبر من 20 ميجابايت.');
      }
      final bytes=await f.readAsBytes();
      final book=Excel.decodeBytes(bytes);if(book.tables.isEmpty||book.tables.values.first.rows.isEmpty)throw Exception('الملف لا يحتوي على صف عناوين.');
      final h=book.tables.values.first.rows.first.map((c)=>c?.value?.toString().trim()??'').toList();
      while(h.isNotEmpty&&h.last.isEmpty){h.removeLast();}
      if(h.isEmpty||h.any((e)=>e.isEmpty))throw Exception('يجب تسمية كل الأعمدة المستخدمة وإزالة الأعمدة الفارغة.');
      final normalized=h.map(norm).toList();
      if(normalized.toSet().length!=normalized.length)throw Exception('هناك عناوين أعمدة مكررة. غيّر أسماء الأعمدة لتكون فريدة.');
      setState(() { headers = h; sampleName = f.name; });
      for(final k in fields.keys){mapping[k]=h.cast<String?>().firstWhere((v)=>v!=null&&guess(v)==k,orElse:()=>null);}
      setState((){});notify('تمت قراءة الأعمدة. راجع المطابقة قبل الحفظ.');
    }catch(e){notify('تعذر قراءة الملف: $e',error:true);}
  }
  Future<void> saveTemplate() async {
    if(headers.isEmpty)return notify('ارفع ملفًا نموذجيًا أولًا.',error:true);
    if(name.text.trim().isEmpty||mapping['full_name']==null||mapping['phone']==null)return notify('اسم القالب وتحديد عمود الاسم والهاتف مطلوبة.',error:true);
    setState(()=>busy=true);
    try{final uid=db.auth.currentUser?.id;if(uid==null)throw const AuthException('انتهت جلسة الدخول.');
      final map=<String,String>{};mapping.forEach((k,v){if(v!=null&&v.isNotEmpty)map[k]=v;});
      await db.from('excel_import_templates').upsert({'name':name.text.trim(),'entity_type':'clients','column_mapping':map,'source_headers':headers,'created_by_uid':uid,'updated_at':DateTime.now().toUtc().toIso8601String()},onConflict:'created_by_uid,name');
      await loadTemplates();notify('تم حفظ القالب. سيستخدمه CODEX لمطابقة أعمدة ملفات العملاء القادمة.');
    }catch(e){notify('فشل حفظ القالب: $e',error:true);}finally{if(mounted)setState(()=>busy=false);}
  }
  String statusValue(String raw){switch(norm(raw)){
    case 'contacted':case 'تمالتواصل':return 'contacted';case 'interested':case 'مهتم':return 'interested';
    case 'qualified':case 'مؤهل':return 'qualified';case 'converted':case 'تمالتحويل':return 'converted';
    case 'notinterested':case 'غيرمهتم':return 'not_interested';case 'inactive':case 'غيرنشط':return 'inactive';default:return 'new';}}
  String _normalizeBusinessName(String value) => value
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll('أ', 'ا')
      .replaceAll('إ', 'ا')
      .replaceAll('آ', 'ا')
      .replaceAll('ة', 'ه');

  String _sheetValue(List<Data?> row, Map<String,int> indexes, String key) {
    final index = indexes[key];
    if (index == null || index >= row.length) return '';
    return row[index]?.value?.toString().trim() ?? '';
  }

  Future<void> importUsing(Map<String,dynamic> template) async {
    final access=await ref.read(accessPolicyProvider.future);
    if(!access.allows(CodexPermission.importClients)) {
      return notify('حسابك لا يملك صلاحية استيراد العملاء. اطلب تفعيل clients.import.',error:true);
    }
    setState(()=>busy=true);
    String? batchId;
    try {
      final f=await FilePicker.pickFile(
        type:FileType.custom,allowedExtensions:['xlsx'],
      );
      if(f==null)return;
      final fileSize=f.lengthSync()??await f.length();
      if(fileSize==null||fileSize<=0||fileSize>20*1024*1024) {
        throw Exception('ملف Excel فارغ أو أكبر من 20 ميجابايت.');
      }
      final bytes=await f.readAsBytes();
      final book=Excel.decodeBytes(bytes);
      if(book.tables.isEmpty)throw Exception('لا توجد ورقة بيانات.');
      final preferred = book.tables.entries.where((entry) =>
          entry.key.trim() == 'قاعدة البيانات الكاملة').toList();
      final selectedSheet = preferred.isNotEmpty ? preferred.first : book.tables.entries.first;
      final sheetName = selectedSheet.key;
      final rows=selectedSheet.value.rows;
      if(rows.length<2)throw Exception('لا توجد سجلات للاستيراد.');
      final rawHeaders=rows.first.map((cell)=>cell?.value?.toString().trim()??'').toList();
      final heads=rawHeaders.map(norm).toList();
      final isCodexSalesPack = sheetName.trim() == 'قاعدة البيانات الكاملة';
      final indexes=<String,int>{};

      if (isCodexSalesPack) {
        const nativeColumns = <String,String>{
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
        for(final entry in nativeColumns.entries) {
          final index=heads.indexOf(norm(entry.value));
          if(index>=0) indexes[entry.key]=index;
        }
      } else {
        final saved=Map<String,dynamic>.from(template['column_mapping'] as Map);
        saved.forEach((key,value) {
          final index=heads.indexOf(norm(value.toString()));
          if(index>=0) indexes[key]=index;
        });
      }
      if(!indexes.containsKey('full_name')||!indexes.containsKey('phone')) {
        throw Exception(isCodexSalesPack
          ? 'لم أجد عمودي اسم النشاط والهاتف في قاعدة البيانات الكاملة.'
          : 'عناوين الأعمدة لا تطابق القالب المحفوظ. أعد تدريب القالب.');
      }
      final uid=db.auth.currentUser?.id;
      if(uid==null)throw const AuthException('انتهت جلسة الدخول.');

      final existingKeys=<String>{};
      final existingLeadIds=<String>{};
      var offset=0;
      while(offset<50000) {
        final existing=await db.from('clients').select('full_name,phone,source,custom_fields').range(offset,offset+999);
        for(final item in existing) {
          final phoneKey=normalizePhone(item['phone']?.toString()??'');
          final nameKey=_normalizeBusinessName(item['full_name']?.toString()??'');
          if(phoneKey.isNotEmpty&&nameKey.isNotEmpty) existingKeys.add('$phoneKey|$nameKey');
          final customFields = item['custom_fields'];
          final leadId = customFields is Map ? customFields['lead_id']?.toString() : null;
          if(item['source'] == 'CODEX Sales Contact Pack' && leadId != null && leadId.isNotEmpty) {
            existingLeadIds.add(leadId);
          }
        }
        if(existing.length<1000)break;
        offset+=1000;
      }

      final batch=<Map<String,dynamic>>[];
      final seenKeys=<String>{};
      var skipped=0, duplicateInFile=0, duplicateInDatabase=0, invalidPhones=0, missingPhones=0;
      for(final row in rows.skip(1)) {
        final nameValue=_sheetValue(row,indexes,'full_name');
        final phoneValue=_sheetValue(row,indexes,'phone');
        if(nameValue.isEmpty) { skipped++; continue; }
        final phoneKey=normalizePhone(phoneValue);
        final hasPhone = phoneValue.isNotEmpty;
        final phoneIsValidLength = phoneKey.length >= 10 && phoneKey.length <= 13;
        if(!hasPhone) {
          missingPhones++;
        } else if(!phoneIsValidLength) {
          invalidPhones++;
        }
        final nameKey=_normalizeBusinessName(nameValue);
        final leadId=_sheetValue(row,indexes,'lead_id');
        final duplicateKey = isCodexSalesPack && leadId.isNotEmpty
            ? 'lead:$leadId'
            : phoneKey.isEmpty ? 'no-phone:${batch.length}' : '$phoneKey|$nameKey';
        if(isCodexSalesPack && leadId.isNotEmpty && existingLeadIds.contains(leadId)) {
          duplicateInDatabase++;
          continue;
        }
        if(phoneKey.isNotEmpty && existingKeys.contains('$phoneKey|$nameKey')) {
          duplicateInDatabase++;
          continue;
        }
        if(!seenKeys.add(duplicateKey)) { duplicateInFile++; continue; }

        final city=_sheetValue(row,indexes,'city');
        final street=_sheetValue(row,indexes,'address');
        final address=[city,street].where((value)=>value.isNotEmpty).join(' — ');
        final sourceNotes=_sheetValue(row,indexes,'source_notes');
        final reason=_sheetValue(row,indexes,'contact_reason');
        final nextStep=_sheetValue(row,indexes,'next_step');
        final importedNotes=_sheetValue(row,indexes,'notes');
        final notesParts=[
          if(importedNotes.isNotEmpty) importedNotes,
          if(sourceNotes.isNotEmpty) sourceNotes,
          if(reason.isNotEmpty) 'سبب التواصل: $reason',
          if(nextStep.isNotEmpty) 'الخطوة التالية: $nextStep',
        ];
        final customFields=<String,dynamic>{};
        for(final key in [
          'lead_id','sector','city','phone_status','whatsapp_status','website',
          'website_status','social_links','lead_classification','problem_or_need',
          'directory_url','contact_reason','codex_service','reference_price',
          'proposed_offer','initial_priority','verified_date','contact_status',
          'next_step','source_notes',
        ]) {
          final value=_sheetValue(row,indexes,key);
          if(value.isNotEmpty) customFields[key]=value;
        }
        if(isCodexSalesPack && !hasPhone) {
          customFields['phone_status']='لا يوجد رقم هاتف في المصدر';
        } else if(isCodexSalesPack && !phoneIsValidLength) {
          customFields['phone_status']='رقم قصير/غير مكتمل؛ يحتاج مراجعة يدوية';
        }
        batch.add({
          'id':generateUuidV4(),'full_name':nameValue,'phone':hasPhone?phoneValue:null,
          'company_name':_sheetValue(row,indexes,'company_name').isEmpty ? nameValue : _sheetValue(row,indexes,'company_name'),
          'email':_sheetValue(row,indexes,'email').isEmpty?null:_sheetValue(row,indexes,'email'),
          'address':address.isEmpty?null:address,
          // Native CODEX prospect packs always enter as untouched new leads.
          'status':isCodexSalesPack ? 'new' : statusValue(_sheetValue(row,indexes,'status')),
          'notes':notesParts.isEmpty
              ? (isCodexSalesPack ? 'فرصة استكشافية — لم يتم التواصل بعد.' : null)
              : notesParts.join('\n'),
          'source':isCodexSalesPack?'CODEX Sales Contact Pack': 'Excel Import',
          'custom_fields':customFields,
          'created_by_user_id':uid,
        });
      }
      if(batch.isEmpty) {
        throw Exception('لا توجد صفوف جديدة صالحة بعد استبعاد الأرقام الناقصة أو القصيرة والمكررة.');
      }
      if(batch.length>500) {
        throw Exception('الملف يحتوي على أكثر من 500 عميل جديد. قسّمه إلى ملفات أصغر لتجنب الاستيراد الجزئي.');
      }

      final approved = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: const Text('مراجعة الاستيراد قبل التنفيذ'),
            content: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('ورقة البيانات: $sheetName'),
                  Text('إجمالي الصفوف: ${rows.length - 1}'),
                  Text('سجلات جاهزة للإضافة: ${batch.length}'),
                  Text('مكرر داخل الملف (الاسم + الهاتف): $duplicateInFile'),
                  Text('مكرر ضمن سجلات العملاء المتاحة لحسابك: $duplicateInDatabase'),
                  Text('بدون رقم هاتف: $missingPhones'),
                  Text('أرقام قصيرة أو غير صالحة: $invalidPhones'),
                  if (isCodexSalesPack) ...[
                    const SizedBox(height: 10),
                    const Text(
                      'تنبيه: الأرقام منقولة من مصدر الدليل وتحتاج تحققًا يدويًا. ستُضاف كل السجلات كفرص جديدة غير متواصل معها، ولن تُسجل كعملاء مهتمين.',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('مراجعة لاحقًا'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('تأكيد الاستيراد'),
              ),
            ],
          ),
        ),
      );
      if (approved != true) return;

      batchId=generateUuidV4();
      await db.from('client_import_batches').insert({
        'id':batchId,'file_name':f.name,'uploaded_by':uid,'status':'processing',
        'total_rows':rows.length-1,'imported_rows':0,
        'skipped_rows':skipped+duplicateInFile+duplicateInDatabase,'error_rows':0,
        'summary':{
          'source_sheet':sheetName,'native_codex_sales_pack':isCodexSalesPack,
          'duplicate_in_file':duplicateInFile,'duplicate_in_database':duplicateInDatabase,
          'invalid_short_or_long_phones':invalidPhones,'missing_phone':missingPhones,
        },
      });
      await db.from('clients').insert(batch.map((item)=>({...item,'import_batch_id':batchId})).toList());
      await db.from('client_import_batches').update({
        'status':'completed','imported_rows':batch.length,
        'skipped_rows':skipped+duplicateInFile+duplicateInDatabase,'error_rows':0,
        'summary':{
          'source_sheet':sheetName,'native_codex_sales_pack':isCodexSalesPack,
          'duplicate_in_file':duplicateInFile,'duplicate_in_database':duplicateInDatabase,
          'invalid_short_or_long_phones':invalidPhones,'missing_phone':missingPhones,
          'phones_require_manual_verification':isCodexSalesPack,
          'records_kept_as_new_leads':batch.length,
          'missing_phone_rows_imported_for_enrichment':missingPhones,
          'invalid_phone_rows_imported_for_correction':invalidPhones,
        },
        'completed_at':DateTime.now().toUtc().toIso8601String(),
      }).eq('id',batchId);
      await loadTemplates();
      notify('اكتمل الاستيراد من ورقة "$sheetName": ${batch.length} سجل جديد. المكرر داخل الملف: $duplicateInFile، المكرر ضمن سجلاتك المتاحة: $duplicateInDatabase، بدون هاتف: $missingPhones، أرقام قصيرة/غير مكتملة: $invalidPhones. تم حفظ جميع الفرص بحالة "جديد" لاستكمال بياناتها والتحقق منها.');
    } catch(e) {
      if(batchId!=null) {
        try {
          await db.from('client_import_batches').update({
            'status':'failed','error_rows':1,
            'completed_at':DateTime.now().toUtc().toIso8601String(),
            'summary':{'error':e.toString()},
          }).eq('id',batchId);
        } catch(_) {}
      }
      notify('فشل الاستيراد: $e',error:true);
    } finally {
      if(mounted)setState(()=>busy=false);
    }
  }
  @override Widget build(BuildContext context){
    final policy=ref.watch(accessPolicyProvider);
    return Directionality(textDirection:TextDirection.rtl,child:Scaffold(appBar:AppBar(title:const Text('تدريب استيراد Excel')),body:policy.when(
      loading:()=>const Center(child:CircularProgressIndicator()),error:(e,_)=>Center(child:Text('تعذر التحقق من الصلاحيات: $e')),
      data:(p)=>(!p.allows(CodexPermission.manageSettings)&&!p.allows(CodexPermission.importClients))?const Center(child:Text('لا تملك صلاحية استخدام استيراد Excel.')):ListView(padding:const EdgeInsets.all(18),children:[
        if(p.allows(CodexPermission.manageSettings)) Card(child:Padding(padding:const EdgeInsets.all(18),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          const Text('درّب CODEX على شكل ملف Excel',style:TextStyle(fontWeight:FontWeight.w900,fontSize:18)),const SizedBox(height:8),
          const Text('ارفع نموذجًا مرة واحدة، وطابق عناوين أعمدته مع حقول العملاء، ثم احفظ القالب. النظام يحفظ قواعد المطابقة وليس محتوى الملف؛ هذا إعداد للاستيراد وليس تدريبًا لنموذج ذكاء اصطناعي.'),
          const SizedBox(height:14),TextField(controller:name,decoration:const InputDecoration(labelText:'اسم القالب')),const SizedBox(height:10),
          OutlinedButton.icon(onPressed:busy?null:chooseSample,icon:const Icon(Icons.upload_file),label:Text(sampleName??'رفع ملف Excel نموذجي (.xlsx)')),
          if(headers.isNotEmpty)...[const SizedBox(height:12),const Text('راجع مطابقة الأعمدة',style:TextStyle(fontWeight:FontWeight.w800)),
            ...fields.entries.map((e)=>Padding(padding:const EdgeInsets.only(top:8),child:DropdownButtonFormField<String?>(initialValue:mapping[e.key],decoration:InputDecoration(labelText:e.value),items:[const DropdownMenuItem<String?>(value:null,child:Text('غير محدد')),...headers.map((h)=>DropdownMenuItem<String?>(value:h,child:Text(h.isEmpty?'(بدون عنوان)':h)))],onChanged:busy?null:(v)=>setState(()=>mapping[e.key]=v)))),
            const SizedBox(height:12),FilledButton.icon(onPressed:busy?null:saveTemplate,icon:const Icon(Icons.save),label:const Text('حفظ قالب التدريب'))]
        ]))),
        if(p.allows(CodexPermission.importClients)) ...[
          const SizedBox(height:14),
          Card(child:Padding(padding:const EdgeInsets.all(18),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            const Text('القوالب المحفوظة',style:TextStyle(fontWeight:FontWeight.w900,fontSize:16)),const SizedBox(height:8),
            if(loading)const LinearProgressIndicator()else if(templates.isEmpty)const Text('لا توجد قوالب محفوظة بعد.')
            else ...templates.map((t)=>ListTile(contentPadding:EdgeInsets.zero,leading:const Icon(Icons.table_chart_outlined),title:Text(t['name']?.toString()??'قالب'),subtitle:Text('مطابقة ${(t['column_mapping'] as Map?)?.length ?? 0} أعمدة'),trailing:IconButton(onPressed:busy?null:()=>importUsing(t),tooltip:'استيراد بهذا القالب',icon:const Icon(Icons.file_upload_outlined))))
          ]))),
          const SizedBox(height:14),
          Card(child:Padding(padding:const EdgeInsets.all(18),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            const Text('سجل عمليات الاستيراد',style:TextStyle(fontWeight:FontWeight.w900,fontSize:16)),
            if(importHistory.isEmpty)const Padding(padding:EdgeInsets.only(top:8),child:Text('لا توجد عمليات استيراد مسجلة بعد.'))
            else ...importHistory.map((b)=>ListTile(
              contentPadding:EdgeInsets.zero,
              leading:Icon(b['status']=='completed'?Icons.check_circle_outline:Icons.error_outline,color:b['status']=='completed'?Colors.green:Theme.of(context).colorScheme.error),
              title:Text(b['file_name']?.toString()??'ملف Excel'),
              subtitle:Text('تم استيراد ${b['imported_rows']??0} من ${b['total_rows']??0} صف • تم تخطي ${b['skipped_rows']??0}'),
              trailing:Text(b['status']=='completed'?'مكتمل':b['status']=='processing'?'جارٍ':'فشل',style:const TextStyle(fontSize:11)),
            )),
          ]))),
        ],
        if(busy)const Padding(padding:EdgeInsets.all(12),child:LinearProgressIndicator()),
        if(message!=null)Padding(padding:const EdgeInsets.only(top:12),child:Text(message!,style:TextStyle(color:failed?Theme.of(context).colorScheme.error:Colors.green.shade700,fontWeight:FontWeight.w600)))
      ]))));
  }
}
