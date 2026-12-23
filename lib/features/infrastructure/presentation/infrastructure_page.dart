import 'package:flutter/material.dart';
import '../../../core/widgets/codex_loading_skeleton.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';


class InfrastructurePage extends ConsumerStatefulWidget{
 const InfrastructurePage({super.key});
 @override ConsumerState<InfrastructurePage> createState()=>_InfrastructurePageState();
}
class _InfrastructurePageState extends ConsumerState<InfrastructurePage>{
 late Future<_InfraData> _future;
 static const types={'website':'موقع ويب','api':'واجهة API','database':'قاعدة بيانات','domain':'دومين','ssl':'شهادة SSL'};
 @override void initState(){super.initState();_future=_load();}
 Future<_InfraData> _load()async{
  final db=ref.read(supabaseClientProvider);if(db==null)throw StateError('Supabase غير متصل');
  final r=await Future.wait([
   db.from('infrastructure_monitors').select().order('created_at',ascending:false).limit(200),
   db.from('infrastructure_checks').select().order('checked_at',ascending:false).limit(100),
  ]);
  return _InfraData((r[0] as List).map((e)=>Map<String,dynamic>.from(e)).toList(),(r[1] as List).map((e)=>Map<String,dynamic>.from(e)).toList());
 }
 String _detailsText(Map<String,dynamic> monitor){
  final raw=monitor['last_details'];
  if(raw is! Map)return '';
  final details=Map<String,dynamic>.from(raw);
  final lines=<String>[];
  final addresses=details['resolved_addresses'];
  if(addresses is List&&addresses.isNotEmpty)lines.add('DNS: ${addresses.join(', ')}');
  final registration=details['domain_registration'];
  if(registration is Map){
   if(registration['status']=='known'){
    lines.add('انتهاء الدومين: ${registration['expires_at']} • متبقي ${registration['days_remaining']} يوم');
   }else{
    lines.add('بيانات انتهاء الدومين غير متاحة من RDAP');
   }
  }
  final certificate=details['certificate_transparency'];
  if(certificate is Map){
   if(certificate['status']=='known'){
    lines.add('سجل شهادة CT: ${certificate['expires_at']} • متبقي ${certificate['days_remaining']} يوم');
   }else{
    lines.add('بيانات شهادة CT غير متاحة');
   }
  }
  if(details['domain_warning']==true)lines.add('تنبيه: موعد تجديد الدومين خلال 30 يومًا أو أقل');
  if(details['ssl_warning']==true)lines.add('تنبيه: سجل شهادة CT يشير إلى انتهاء خلال 14 يومًا أو أقل');
  if(details['check_error']==true)lines.add('آخر فحص واجه خطأ');
  return lines.join('\n');
 }
 void _refresh()=>setState(()=>_future=_load());
 Future<void> _runCheck(Map<String,dynamic> monitor) async{
  final db=ref.read(supabaseClientProvider);if(db==null)return;
  try{
   final result=await db.functions.invoke('check-infrastructure',body:{'monitor_id':monitor['id']});
   if(result.status<200||result.status>=300)throw StateError('HTTP ${result.status}: ${result.data}');
   _refresh();
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('انتهى الفحص. راجع آخر نتيجة.')));
  }catch(error, stackTrace){
   AppLogger.error('Infrastructure monitor check failed', error, stackTrace);
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تعذر تنفيذ الفحص. تحقق من إعدادات المراقبة والاتصال.')));
  }
 }
 Future<void> _add()async{
  final db=ref.read(supabaseClientProvider);final uid=db?.auth.currentUser?.id;if(db==null||uid==null)return;
  final v=await showDialog<Map<String,dynamic>>(context:context,builder:(_)=>const _MonitorDialog());
  if(v==null||!mounted)return;
  try{await db.from('infrastructure_monitors').insert({...v,'created_by_uid':uid});_refresh();}
  catch(error, stackTrace){AppLogger.error('Infrastructure monitor creation failed', error, stackTrace);if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تعذر حفظ نقطة المراقبة. راجع البيانات والصلاحيات وحاول مرة أخرى.')));}
 }
 Future<void> _toggle(Map<String,dynamic> m,bool active)async{
  final db=ref.read(supabaseClientProvider);if(db==null)return;
  try{await db.from('infrastructure_monitors').update({'is_active':active,'updated_at':DateTime.now().toUtc().toIso8601String()}).eq('id',m['id']);_refresh();}
  catch(error, stackTrace){AppLogger.error('Infrastructure monitor update failed', error, stackTrace);if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تعذر تحديث نقطة المراقبة. تحقق من البيانات والصلاحيات وحاول مرة أخرى.')));}
 }
 @override Widget build(BuildContext context){
  final canManage=ref.watch(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageInfrastructure)??false;
  return Directionality(textDirection:Directionality.of(context),child:Scaffold(
   appBar:AppBar(title:const Text('مراقبة البنية التحتية'),actions:[IconButton(onPressed:_refresh,icon:const Icon(Icons.refresh),tooltip:'تحديث')]),
   floatingActionButton:canManage?FloatingActionButton.extended(onPressed:_add,icon:const Icon(Icons.add),label:const Text('إضافة نقطة مراقبة')):null,
   body:FutureBuilder<_InfraData>(future:_future,builder:(context,snap){
    if(snap.connectionState==ConnectionState.waiting)return const CodexLoadingSkeleton();
    if(snap.hasError)return Center(child:Text('تعذر تحميل المراقبة: ${snap.error}'));
    final data=snap.data!;
    return ListView(padding:const EdgeInsets.all(16),children:[
     _InfrastructureHero(monitorCount:data.monitors.length,checkCount:data.checks.length),
     const SizedBox(height:12),
     Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Text('سجل المواقع والخدمات',style:TextStyle(fontWeight:FontWeight.w900,fontSize:16)),
      const SizedBox(height:6),
      const Text('يمكنك تسجيل المواقع وواجهات API والدومينات وقواعد البيانات. تُفحص نقاط HTTPS العامة تلقائيًا حسب الفترة المحددة. المواقع وواجهات API تُفحص بالاستجابة، والدومينات تُفحص عبر DNS وRDAP عند توفر بيانات التسجيل، وSSL يعرض مؤشرًا من سجلات Certificate Transparency. فحص قاعدة البيانات يجب أن يكون رابط Health Check عامًّا عبر HTTPS، وليس رابط اتصال أو كلمة مرور.'),
      const SizedBox(height:8),Text('نقاط المراقبة: ${data.monitors.length} • فحوصات مسجلة: ${data.checks.length}',style:Theme.of(context).textTheme.bodySmall),
     ]))),
     if(data.monitors.isEmpty)const Padding(padding:EdgeInsets.all(24),child:Center(child:Text('لم تتم إضافة نقاط مراقبة بعد.'))),
     for(final m in data.monitors)Card(child:ListTile(
      leading:const Icon(Icons.monitor_heart_outlined),
      title:Text(m['name'] as String? ?? 'خدمة',style:const TextStyle(fontWeight:FontWeight.w800)),
      subtitle:Text('${types[m['monitor_type']]??m['monitor_type']} • ${m['target_url']}\nالحالة: ${m['last_status']??'لم يتم الفحص'} • الاستجابة: ${m['last_response_ms']??'—'} ms • آخر فحص: ${m['last_checked_at']??'—'}${_detailsText(m).isEmpty?'':'\n'}${_detailsText(m)}'),
      trailing:canManage?Wrap(alignment:WrapAlignment.end,spacing:0,children:[
       IconButton(tooltip:'فحص الآن',onPressed:()=>_runCheck(m),icon:const Icon(Icons.play_circle_outline)),
       Switch(value:m['is_active']==true,onChanged:(v)=>_toggle(m,v)),
      ]):null,
     )),
     const Divider(height:28),
     const Text('آخر الفحوصات المسجلة',style:TextStyle(fontWeight:FontWeight.w900)),
     if(data.checks.isEmpty)const Padding(padding:EdgeInsets.all(16),child:Text('لا توجد نتائج فحص حتى الآن.')),
     for(final check in data.checks.take(30))ListTile(
      dense:true,leading:Icon(switch(check['status']){'up'=>Icons.check_circle_outline,'down'=>Icons.error_outline,_=>Icons.warning_amber_outlined}),
      title:Text('${check['status']} • ${check['status_code']??'—'}'),
      subtitle:Text('${check['checked_at']} • ${check['response_ms']??'—'} ms • ${check['error_message']??''}'),
     ),
    ]);
   }),
  ));
 }
}
class _InfraData{const _InfraData(this.monitors,this.checks);final List<Map<String,dynamic>> monitors,checks;}
class _MonitorDialog extends StatefulWidget{const _MonitorDialog();@override State<_MonitorDialog> createState()=>_MonitorDialogState();}
class _MonitorDialogState extends State<_MonitorDialog>{
 final _name=TextEditingController();final _url=TextEditingController();String _type='website';int _interval=5;
 @override void dispose(){_name.dispose();_url.dispose();super.dispose();}
 @override Widget build(BuildContext context)=>Directionality(textDirection:Directionality.of(context),child:AlertDialog(
  title:const Text('إضافة نقطة مراقبة'),
  content:SizedBox(width: MediaQuery.sizeOf(context).width < 520 ? MediaQuery.sizeOf(context).width * .88 : 440,child:Column(mainAxisSize:MainAxisSize.min,children:[
   TextField(controller:_name,decoration:const InputDecoration(labelText:'اسم الخدمة')),
   const SizedBox(height:8),TextField(controller:_url,decoration:const InputDecoration(labelText:'الرابط أو عنوان الخدمة')),
   const SizedBox(height:8),Text(switch(_type){'database'=>'استخدم رابط HTTPS لفحص حالة قاعدة البيانات (Health Check). لا تضع Connection String أو بيانات دخول.','domain'=>'يتم فحص DNS ومحاولة قراءة تاريخ التسجيل من RDAP.','ssl'=>'يتم فحص HTTPS مع قراءة إرشادية لسجلات الشهادات العامة CT؛ ليست قراءة مباشرة للشهادة الحالية.','api'=>'يتم اختبار استجابة واجهة API عبر HTTPS.','website'=>'يتم اختبار استجابة الموقع عبر HTTPS.',_=>''},style:const TextStyle(fontSize:12,color:Colors.grey)),
   const SizedBox(height:8),DropdownButtonFormField<String>(initialValue:_type,decoration:const InputDecoration(labelText:'النوع'),items:_InfrastructurePageState.types.entries.map((e)=>DropdownMenuItem(value:e.key,child:Text(e.value))).toList(),onChanged:(v)=>setState(()=>_type=v??_type)),
   const SizedBox(height:8),DropdownButtonFormField<int>(initialValue:_interval,decoration:const InputDecoration(labelText:'فترة الفحص المطلوبة'),items:const[DropdownMenuItem(value:5,child:Text('كل 5 دقائق')),DropdownMenuItem(value:15,child:Text('كل 15 دقيقة')),DropdownMenuItem(value:60,child:Text('كل ساعة'))],onChanged:(v)=>setState(()=>_interval=v??5)),
  ])),
  actions:[
   TextButton(onPressed:()=>Navigator.pop(context),child:const Text('إلغاء')),
   FilledButton(onPressed:(){
    final uri=Uri.tryParse(_url.text.trim());
    if(_name.text.trim().length<2||uri==null||uri.scheme!='https')return;
    Navigator.pop(context,{'name':_name.text.trim(),'monitor_type':_type,'target_url':_url.text.trim(),'interval_minutes':_interval,'is_active':true});
   },child:const Text('حفظ')),
  ],
 ));
}


class _InfrastructureHero extends StatelessWidget {
 const _InfrastructureHero({required this.monitorCount,required this.checkCount});
 final int monitorCount;
 final int checkCount;

 @override
 Widget build(BuildContext context)=>Container(
  clipBehavior:Clip.antiAlias,
  decoration:BoxDecoration(
   gradient:const LinearGradient(begin:Alignment.topRight,end:Alignment.bottomLeft,colors:[Color(0xFF2563EB),Color(0xFF173B86),Color(0xFF080A0F)]),
   borderRadius:BorderRadius.circular(24),
   boxShadow:[BoxShadow(color:const Color(0xFF2563EB).withValues(alpha:.14),blurRadius:22,offset:const Offset(0,10))],
  ),
  child:Stack(children:[
   PositionedDirectional(end:-36,top:-52,child:Icon(Icons.monitor_heart_rounded,size:190,color:Colors.white.withValues(alpha:.055))),
   Padding(
    padding:const EdgeInsets.all(19),
    child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
     const Row(children:[
      Icon(Icons.monitor_heart_outlined,color:Color(0xFFBFD4FF),size:19),
      SizedBox(width:8),
      Text('CODEX INFRASTRUCTURE CONTROL',style:TextStyle(color:Color(0xFFEAF1FF),fontSize:9,fontWeight:FontWeight.w900,letterSpacing:1.0)),
     ]),
     const SizedBox(height:12),
     const Text('مراقبة البنية التحتية',style:TextStyle(color:Colors.white,fontSize:22,fontWeight:FontWeight.w900)),
     const SizedBox(height:6),
     const Text('رؤية حالة المواقع والخدمات ونقاط المراقبة ونتائج الفحوصات المسجلة.',style:TextStyle(color:Color(0xFFDCE8FF),fontSize:11,height:1.6)),
     const SizedBox(height:15),
     Wrap(spacing:8,runSpacing:8,children:[
      _InfrastructureMetric(label:'نقاط المراقبة',value:monitorCount.toString()),
      _InfrastructureMetric(label:'الفحوصات المسجلة',value:checkCount.toString()),
     ]),
    ]),
   ),
  ]),
 );
}

class _InfrastructureMetric extends StatelessWidget {
 const _InfrastructureMetric({required this.label,required this.value});
 final String label;
 final String value;
 @override
 Widget build(BuildContext context)=>Container(
  padding:const EdgeInsets.symmetric(horizontal:11,vertical:8),
  decoration:BoxDecoration(color:Colors.white.withValues(alpha:.12),borderRadius:BorderRadius.circular(13),border:Border.all(color:Colors.white.withValues(alpha:.10))),
  child:Row(mainAxisSize:MainAxisSize.min,children:[
   Text(value,style:const TextStyle(color:Colors.white,fontSize:15,fontWeight:FontWeight.w900)),
   const SizedBox(width:7),
   Text(label,style:const TextStyle(color:Color(0xFFDCE8FF),fontSize:10,fontWeight:FontWeight.w700)),
  ]),
 );
}
