import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';

class IntegrationsPage extends ConsumerStatefulWidget{
 const IntegrationsPage({super.key});
 @override ConsumerState<IntegrationsPage> createState()=>_IntegrationsPageState();
}
class _IntegrationsPageState extends ConsumerState<IntegrationsPage>{
 late Future<List<Map<String,dynamic>>> _future;
 @override void initState(){super.initState();_future=_load();}
 Future<List<Map<String,dynamic>>> _load()async{
  final db=ref.read(supabaseClientProvider);if(db==null)throw StateError('Supabase غير متصل');
  final rows=await db.from('api_integrations').select('id,provider_key,display_name,connection_status,secret_reference,public_config,last_checked_at,last_error,updated_at').order('display_name');
  return rows.map((e)=>Map<String,dynamic>.from(e)).toList();
 }
 void _refresh()=>setState(()=>_future=_load());
 Future<void> _add()async{
  final db=ref.read(supabaseClientProvider);final uid=db?.auth.currentUser?.id;if(db==null||uid==null)return;
  final v=await showDialog<Map<String,dynamic>>(context:context,builder:(_)=>const _IntegrationDialog());
  if(v==null||!mounted)return;
  try{await db.from('api_integrations').insert({...v,'created_by_uid':uid});_refresh();}
  catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تعذر حفظ التكامل: $e')));}
 }
 Future<void> _setStatus(Map<String,dynamic> row,String status)async{
  final db=ref.read(supabaseClientProvider);if(db==null)return;
  try{await db.from('api_integrations').update({'connection_status':status,'updated_at':DateTime.now().toUtc().toIso8601String(),'last_error':null}).eq('id',row['id']);_refresh();}
  catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تعذر تحديث التكامل: $e')));}
 }
 @override Widget build(BuildContext context){
  final canManage=ref.watch(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageIntegrations)??false;
  return Directionality(textDirection:TextDirection.rtl,child:Scaffold(
   appBar:AppBar(title:const Text('تكاملات API والخدمات'),actions:[IconButton(onPressed:_refresh,icon:const Icon(Icons.refresh),tooltip:'تحديث')]),
   floatingActionButton:canManage?FloatingActionButton.extended(onPressed:_add,icon:const Icon(Icons.add),label:const Text('إضافة تكامل')):null,
   body:FutureBuilder<List<Map<String,dynamic>>>(future:_future,builder:(context,snap){
    if(snap.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());
    if(snap.hasError)return Center(child:Text('تعذر تحميل التكاملات: ${snap.error}'));
    final rows=snap.data??[];
    return ListView(padding:const EdgeInsets.all(16),children:[
     Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Text('سجل الخدمات الخارجية',style:TextStyle(fontWeight:FontWeight.w900,fontSize:16)),
      const SizedBox(height:6),
      const Text('سجّل مزودي الخدمة ومراجع الأسرار فقط. لا تحفظ API keys أو كلمات المرور داخل قاعدة البيانات. حالة الاتصال لا تُعتبر مؤكدة إلا بعد اختبار فعلي خاص بالمزود.'),
      const SizedBox(height:8),
      Text('عدد التكاملات: ${rows.length}',style:Theme.of(context).textTheme.bodySmall),
     ]))),
     if(rows.isEmpty)const Padding(padding:EdgeInsets.all(24),child:Center(child:Text('لم تتم إضافة تكاملات بعد.'))),
     for(final row in rows)Card(child:ListTile(
      leading:const CircleAvatar(child:Icon(Icons.api_outlined)),
      title:Text(row['display_name'] as String? ?? row['provider_key'],style:const TextStyle(fontWeight:FontWeight.w800)),
      subtitle:Text('المعرف: ${row['provider_key']}\nالحالة: ${_status(row['connection_status'])}\nمرجع السر: ${row['secret_reference']??'غير محدد'}'),
      isThreeLine:true,
      trailing:canManage?PopupMenuButton<String>(onSelected:(v)=>_setStatus(row,v),itemBuilder:(_)=>const[
       PopupMenuItem(value:'not_configured',child:Text('غير مُهيأ')),
       PopupMenuItem(value:'pending',child:Text('قيد الإعداد')),
       PopupMenuItem(value:'disabled',child:Text('معطل')),
      ]):null,
     )),
    ]);
   }),
  ));
 }
 String _status(dynamic s)=>switch(s){'connected'=>'متصل (يحتاج اختبارًا موثقًا)','pending'=>'قيد الإعداد','error'=>'خطأ','disabled'=>'معطل',_=>'غير مُهيأ'};
}
class _IntegrationDialog extends StatefulWidget{
 const _IntegrationDialog();
 @override State<_IntegrationDialog> createState()=>_IntegrationDialogState();
}
class _IntegrationDialogState extends State<_IntegrationDialog>{
 final _key=TextEditingController();final _name=TextEditingController();final _secret=TextEditingController();
 @override void dispose(){_key.dispose();_name.dispose();_secret.dispose();super.dispose();}
 @override Widget build(BuildContext context)=>Directionality(textDirection:TextDirection.rtl,child:AlertDialog(
  title:const Text('إضافة تكامل API'),
  content:SizedBox(width:420,child:Column(mainAxisSize:MainAxisSize.min,children:[
   TextField(controller:_key,decoration:const InputDecoration(labelText:'معرف المزود (provider_key)')),
   const SizedBox(height:8),TextField(controller:_name,decoration:const InputDecoration(labelText:'اسم الخدمة')),
   const SizedBox(height:8),TextField(controller:_secret,decoration:const InputDecoration(labelText:'مرجع السر / اسم متغير البيئة فقط')),
  ])),
  actions:[
   TextButton(onPressed:()=>Navigator.pop(context),child:const Text('إلغاء')),
   FilledButton(onPressed:(){
    final key=_key.text.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9_-]'),'_');
    if(key.isEmpty||_name.text.trim().isEmpty)return;
    Navigator.pop(context,{'provider_key':key,'display_name':_name.text.trim(),'connection_status':'not_configured','secret_reference':_secret.text.trim().isEmpty?null:_secret.text.trim(),'public_config':<String,dynamic>{}});
   },child:const Text('حفظ')),
  ],
 ));
}
