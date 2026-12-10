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
  String? sampleName, message;
  bool busy=false, loading=true, failed=false;
  SupabaseClient get db => ref.read(supabaseClientProvider)!;
  @override void initState(){super.initState(); for(final k in fields.keys){mapping[k]=null;} Future.microtask(loadTemplates);}
  @override void dispose(){name.dispose();super.dispose();}
  String norm(String s)=>s.trim().toLowerCase().replaceAll(RegExp(r'[\s_\-]+'),'').replaceAll('أ','ا').replaceAll('إ','ا').replaceAll('آ','ا').replaceAll('ة','ه');
  String? guess(String h){
    const aliases=<String,List<String>>{
      'full_name':['name','fullname','clientname','الاسم','اسم العميل','اسمالعميل'],
      'phone':['phone','mobile','telephone','phonenumber','الهاتف','رقمالهاتف','الموبايل','رقمالموبايل'],
      'company_name':['company','companyname','business','الشركة','اسم الشركة'],
      'email':['email','emailaddress','البريدالالكتروني','البريد الإلكتروني','الايميل'],
      'address':['address','location','العنوان'],'status':['status','stage','الحالة','حالة العميل'],'notes':['notes','note','comments','ملاحظات']};
    for(final e in aliases.entries){if(e.value.any((a)=>norm(a)==norm(h)))return e.key;} return null;
  }
  void notify(String s,{bool error=false}){if(!mounted)return;setState((){message=s;failed=error;});}
  Future<void> loadTemplates() async {
    setState(()=>loading=true);
    try{final rows=await db.from('excel_import_templates').select('id,name,column_mapping').eq('entity_type','clients').order('created_at',ascending:false);
      if(!mounted)return;setState(()=>templates=rows.map((e)=>Map<String,dynamic>.from(e)).toList());}
    catch(e){notify('تعذر تحميل القوالب: $e',error:true);} finally{if(mounted)setState(()=>loading=false);}
  }
  Future<void> chooseSample() async {
    try{final f=await FilePicker.pickFile(type:FileType.custom,allowedExtensions:['xlsx']);if(f==null)return;
      final book=Excel.decodeBytes(await f.readAsBytes());if(book.tables.isEmpty||book.tables.values.first.rows.isEmpty)throw Exception('الملف لا يحتوي على صف عناوين.');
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
  Future<void> importUsing(Map<String,dynamic> template) async {
    final access=await ref.read(accessPolicyProvider.future);
    if(!access.allows(CodexPermission.importClients))return notify('حسابك لا يملك صلاحية استيراد العملاء. اطلب تفعيل clients.import.',error:true);
    setState(()=>busy=true);
    try{final f=await FilePicker.pickFile(type:FileType.custom,allowedExtensions:['xlsx']);if(f==null)return;
      final book=Excel.decodeBytes(await f.readAsBytes());if(book.tables.isEmpty)throw Exception('لا توجد ورقة بيانات.');
      final rows=book.tables.values.first.rows;if(rows.length<2)throw Exception('لا توجد سجلات للاستيراد.');
      final heads=rows.first.map((c)=>norm(c?.value?.toString()??'')).toList();
      final saved=Map<String,dynamic>.from(template['column_mapping'] as Map);final indexes=<String,int>{};
      saved.forEach((k,v){final i=heads.indexOf(norm(v.toString()));if(i>=0)indexes[k]=i;});
      if(!indexes.containsKey('full_name')||!indexes.containsKey('phone'))throw Exception('عناوين الأعمدة لا تطابق القالب المحفوظ. أعد تدريب القالب.');
      String value(List<Data?> row,String key){final i=indexes[key];return i==null||i>=row.length?'':(row[i]?.value?.toString().trim()??'');}
      final uid=db.auth.currentUser?.id;if(uid==null)throw const AuthException('انتهت جلسة الدخول.');
      final batch=<Map<String,dynamic>>[];final seenPhones=<String>{};var skipped=0;var duplicatePhones=0;
      for(final row in rows.skip(1)){final n=value(row,'full_name'),p=value(row,'phone');if(n.isEmpty||p.isEmpty){skipped++;continue;}
        final phoneKey=p.trim().replaceAll(' ','').replaceAll('-','').replaceAll('(','').replaceAll(')','');if(!seenPhones.add(phoneKey)){duplicatePhones++;continue;}
        final s=value(row,'status');batch.add({'id':generateUuidV4(),'full_name':n,'phone':p,'company_name':value(row,'company_name').isEmpty?null:value(row,'company_name'),'email':value(row,'email').isEmpty?null:value(row,'email'),'address':value(row,'address').isEmpty?null:value(row,'address'),'status':s.isEmpty?'new':statusValue(s),'notes':value(row,'notes').isEmpty?null:value(row,'notes'),'created_by_user_id':uid});}
      if(batch.isEmpty)throw Exception('لا توجد صفوف صالحة؛ الاسم والهاتف مطلوبان.');
      if(batch.length>500)throw Exception('الملف يحتوي على أكثر من 500 عميل. قسّمه إلى ملفات أصغر لتجنب الاستيراد الجزئي.');
      await db.from('clients').insert(batch);
      notify('اكتمل الاستيراد: ${batch.length} عميل. تم تخطي ${skipped} صف ناقص و${duplicatePhones} رقم مكرر داخل الملف.');
    }catch(e){notify('فشل الاستيراد: $e',error:true);}finally{if(mounted)setState(()=>busy=false);}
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
        if(p.allows(CodexPermission.importClients)) ...[const SizedBox(height:14),Card(child:Padding(padding:const EdgeInsets.all(18),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          const Text('القوالب المحفوظة',style:TextStyle(fontWeight:FontWeight.w900,fontSize:16)),const SizedBox(height:8),
          if(loading)const LinearProgressIndicator()else if(templates.isEmpty)const Text('لا توجد قوالب محفوظة بعد.')
          else ...templates.map((t)=>ListTile(contentPadding:EdgeInsets.zero,leading:const Icon(Icons.table_chart_outlined),title:Text(t['name']?.toString()??'قالب'),subtitle:Text('مطابقة ${(t['column_mapping'] as Map?)?.length ?? 0} أعمدة'),trailing:IconButton(onPressed:busy?null:()=>importUsing(t),tooltip:'استيراد بهذا القالب',icon:const Icon(Icons.file_upload_outlined))))
        ])))],
        if(busy)const Padding(padding:EdgeInsets.all(12),child:LinearProgressIndicator()),
        if(message!=null)Padding(padding:const EdgeInsets.only(top:12),child:Text(message!,style:TextStyle(color:failed?Theme.of(context).colorScheme.error:Colors.green.shade700,fontWeight:FontWeight.w600)))
      ]))));
  }
}
