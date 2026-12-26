import 'package:flutter/material.dart';
import '../../../core/widgets/codex_loading_skeleton.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/localization/codex_localization.dart';
import '../../../core/security/access_policy.dart';


class InfrastructurePage extends ConsumerStatefulWidget{
 const InfrastructurePage({super.key});
 @override ConsumerState<InfrastructurePage> createState()=>_InfrastructurePageState();
}
class _InfrastructurePageState extends ConsumerState<InfrastructurePage>{
 late Future<_InfraData> _future;
 _InfraData? _cachedData;
 bool _refreshing=false;
 bool _refreshRequested=false;
 static const types={'website':'موقع ويب','api':'واجهة API','database':'قاعدة بيانات','domain':'دومين','ssl':'شهادة SSL'};
 @override void initState(){super.initState();_future=_loadAndCache();}
 Future<_InfraData> _loadAndCache()async{
  final data=await _load();
  _cachedData=data;
  return data;
 }
 Future<_InfraData> _load()async{
  final db=ref.read(supabaseClientProvider);if(db==null)throw StateError('Supabase غير متصل');
  final r=await Future.wait([
   db.from('infrastructure_monitors').select().order('created_at',ascending:false).limit(200),
   db.from('infrastructure_checks').select().order('checked_at',ascending:false).limit(100),
  ]);
  return _InfraData((r[0] as List).map((e)=>Map<String,dynamic>.from(e)).toList(),(r[1] as List).map((e)=>Map<String,dynamic>.from(e)).toList());
 }
 String _detailsText(BuildContext context, Map<String,dynamic> monitor){
  final raw=monitor['last_details'];
  if(raw is! Map)return '';
  final details=Map<String,dynamic>.from(raw);
  final lines=<String>[];
  final addresses=details['resolved_addresses'];
  if(addresses is List&&addresses.isNotEmpty)lines.add('DNS: ${addresses.join(', ')}');
  final registration=details['domain_registration'];
  if(registration is Map){
   if(registration['status']=='known'){
    lines.add(codexText(context, 'انتهاء الدومين: ${registration['expires_at']} • متبقي ${registration['days_remaining']} يوم'));
   }else{
    lines.add(codexText(context, 'بيانات انتهاء الدومين غير متاحة من RDAP'));
   }
  }
  final certificate=details['certificate_transparency'];
  if(certificate is Map){
   if(certificate['status']=='known'){
    lines.add(codexText(context, 'سجل شهادة CT: ${certificate['expires_at']} • متبقي ${certificate['days_remaining']} يوم'));
   }else{
    lines.add(codexText(context, 'بيانات شهادة CT غير متاحة'));
   }
  }
  if(details['domain_warning']==true)lines.add(codexText(context, 'تنبيه: موعد تجديد الدومين خلال 30 يومًا أو أقل'));
  if(details['ssl_warning']==true)lines.add(codexText(context, 'تنبيه: سجل شهادة CT يشير إلى انتهاء خلال 14 يومًا أو أقل'));
  if(details['check_error']==true)lines.add(codexText(context, 'آخر فحص واجه خطأ'));
  return lines.join('\n');
 }
 void _refresh(){
  if(_refreshing){_refreshRequested=true;return;}
  setState(()=>_refreshing=true);
  _future=_loadAndCache();
  setState((){});
  _future.then((_) {},onError:(Object error,StackTrace stackTrace){
   if(mounted&&_cachedData!=null){
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(codexText(context, 'تعذر تحديث المراقبة. البيانات الحالية ما زالت معروضة.'))));
   }
  }).whenComplete((){
   if(!mounted)return;
   final refreshAgain=_refreshRequested;
   _refreshRequested=false;
   setState(()=>_refreshing=false);
   if(refreshAgain)_refresh();
  });
 }
 Future<void> _runCheck(Map<String,dynamic> monitor) async{
  final db=ref.read(supabaseClientProvider);if(db==null)return;
  try{
   final result=await db.functions.invoke('check-infrastructure',body:{'monitor_id':monitor['id']});
   if(result.status<200||result.status>=300)throw StateError('HTTP ${result.status}: ${result.data}');
   _refresh();
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(codexText(context, 'انتهى الفحص. راجع آخر نتيجة.'))));
  }catch(error, stackTrace){
   AppLogger.error('Infrastructure monitor check failed', error, stackTrace);
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(codexText(context, 'تعذر تنفيذ الفحص. تحقق من إعدادات المراقبة والاتصال.'))));
  }
 }
 Future<void> _add()async{
  final db=ref.read(supabaseClientProvider);final uid=db?.auth.currentUser?.id;if(db==null||uid==null)return;
  final v=await showDialog<Map<String,dynamic>>(context:context,builder:(_)=>const _MonitorDialog());
  if(v==null||!mounted)return;
  try{await db.from('infrastructure_monitors').insert({...v,'created_by_uid':uid});_refresh();}
  catch(error, stackTrace){AppLogger.error('Infrastructure monitor creation failed', error, stackTrace);if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(codexText(context, 'تعذر حفظ نقطة المراقبة. راجع البيانات والصلاحيات وحاول مرة أخرى.'))));}
 }
 Future<void> _toggle(Map<String,dynamic> m,bool active)async{
  final db=ref.read(supabaseClientProvider);if(db==null)return;
  try{await db.from('infrastructure_monitors').update({'is_active':active,'updated_at':DateTime.now().toUtc().toIso8601String()}).eq('id',m['id']);_refresh();}
  catch(error, stackTrace){AppLogger.error('Infrastructure monitor update failed', error, stackTrace);if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(codexText(context, 'تعذر تحديث نقطة المراقبة. تحقق من البيانات والصلاحيات وحاول مرة أخرى.'))));}
 }
 @override Widget build(BuildContext context){
  final canManage=ref.watch(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageInfrastructure)??false;
  return Directionality(textDirection:Directionality.of(context),child:Scaffold(
   appBar:AppBar(title:Text(codexText(context, 'مراقبة البنية التحتية')),actions:[IconButton(onPressed:_refresh,icon:const Icon(Icons.refresh),tooltip:codexText(context, 'تحديث'))]),
   floatingActionButton:canManage?FloatingActionButton.extended(onPressed:_add,icon:const Icon(Icons.add),label:Text(codexText(context, 'إضافة نقطة مراقبة'))):null,
   body:FutureBuilder<_InfraData>(future:_future,builder:(context,snap){
    final data=snap.data??_cachedData;
    if(data==null&&snap.connectionState==ConnectionState.waiting)return const CodexLoadingSkeleton();
    if(data==null&&snap.hasError)return Center(
     child:Padding(
      padding:const EdgeInsets.all(24),
      child:Column(mainAxisSize:MainAxisSize.min,children:[
       Icon(Icons.cloud_off_outlined,size:42,color:Theme.of(context).colorScheme.onSurfaceVariant),
       const SizedBox(height:12),
       Text(codexText(context, 'تعذر تحميل المراقبة. تحقق من الاتصال والصلاحيات ثم حاول مرة أخرى.'),textAlign:TextAlign.center),
       const SizedBox(height:12),
       OutlinedButton.icon(onPressed:_refresh,icon:const Icon(Icons.refresh_rounded),label:Text(codexText(context, 'إعادة المحاولة'))),
      ]),
     ),
    );
    if(data==null)return const CodexLoadingSkeleton();
    return ListView(padding:const EdgeInsets.all(16),children:[
     if(_refreshing)const LinearProgressIndicator(minHeight:2),
     _InfrastructureHero(monitorCount:data.monitors.length,checkCount:data.checks.length),
     const SizedBox(height:12),
     Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text(codexText(context, 'سجل المواقع والخدمات'),style:const TextStyle(fontWeight:FontWeight.w900,fontSize:16)), 
      const SizedBox(height:6),
      Text(codexText(context, 'يمكنك تسجيل المواقع وواجهات API والدومينات وقواعد البيانات. تُفحص نقاط HTTPS العامة تلقائيًا حسب الفترة المحددة. المواقع وواجهات API تُفحص بالاستجابة، والدومينات تُفحص عبر DNS وRDAP عند توفر بيانات التسجيل، وSSL يعرض مؤشرًا من سجلات Certificate Transparency. فحص قاعدة البيانات يجب أن يكون رابط Health Check عامًّا عبر HTTPS، وليس رابط اتصال أو كلمة مرور.')), 
      const SizedBox(height:8),Text(codexText(context, 'نقاط المراقبة: ${data.monitors.length} • فحوصات مسجلة: ${data.checks.length}'),style:Theme.of(context).textTheme.bodySmall),
     ]))),
     if(data.monitors.isEmpty)Padding(padding:const EdgeInsets.all(24),child:Center(child:Text(codexText(context, 'لم تتم إضافة نقاط مراقبة بعد.')))), 
     for(final m in data.monitors)Card(child:ListTile(
      leading:const Icon(Icons.monitor_heart_outlined),
      title:Text(m['name'] as String? ?? codexText(context, 'خدمة'),style:const TextStyle(fontWeight:FontWeight.w800)),
      subtitle:Text('${codexText(context, types[m['monitor_type']]??m['monitor_type']?.toString()??'نوع غير معروف')} • ${m['target_url']}\n${codexText(context, 'الحالة: ')}${codexText(context, m['last_status']?.toString()??'لم يتم الفحص')} • ${codexText(context, 'الاستجابة: ')}${m['last_response_ms']??'—'} ms • ${codexText(context, 'آخر فحص: ')}${m['last_checked_at']??'—'}${_detailsText(context,m).isEmpty?'':'\n'}${_detailsText(context,m)}'),
      trailing:canManage?Wrap(alignment:WrapAlignment.end,spacing:0,children:[
       IconButton(tooltip:codexText(context, 'فحص الآن'),onPressed:()=>_runCheck(m),icon:const Icon(Icons.play_circle_outline)),
       Switch(value:m['is_active']==true,onChanged:(v)=>_toggle(m,v)),
      ]):null,
     )),
     const Divider(height:28),
     Text(codexText(context, 'آخر الفحوصات المسجلة'),style:const TextStyle(fontWeight:FontWeight.w900)), 
     if(data.checks.isEmpty)Padding(padding:const EdgeInsets.all(16),child:Text(codexText(context, 'لا توجد نتائج فحص حتى الآن.'))), 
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
  title:Text(codexText(context, 'إضافة نقطة مراقبة')), 
  content:SizedBox(width: MediaQuery.sizeOf(context).width < 520 ? MediaQuery.sizeOf(context).width * .88 : 440,child:Column(mainAxisSize:MainAxisSize.min,children:[
   TextField(controller:_name,decoration:InputDecoration(labelText:codexText(context, 'اسم الخدمة'))),
   const SizedBox(height:8),TextField(controller:_url,decoration:InputDecoration(labelText:codexText(context, 'الرابط أو عنوان الخدمة'))),
   const SizedBox(height:8),Text(codexText(context, switch(_type){'database'=>'استخدم رابط HTTPS لفحص حالة قاعدة البيانات (Health Check). لا تضع Connection String أو بيانات دخول.','domain'=>'يتم فحص DNS ومحاولة قراءة تاريخ التسجيل من RDAP.','ssl'=>'يتم فحص HTTPS مع قراءة إرشادية لسجلات الشهادات العامة CT؛ ليست قراءة مباشرة للشهادة الحالية.','api'=>'يتم اختبار استجابة واجهة API عبر HTTPS.','website'=>'يتم اختبار استجابة الموقع عبر HTTPS.',_=>''}),style:const TextStyle(fontSize:12,color:Colors.grey)), 
   const SizedBox(height:8),DropdownButtonFormField<String>(initialValue:_type,decoration:InputDecoration(labelText:codexText(context, 'النوع')),items:_InfrastructurePageState.types.entries.map((e)=>DropdownMenuItem(value:e.key,child:Text(codexText(context, e.value)))).toList(),onChanged:(v)=>setState(()=>_type=v??_type)),
   const SizedBox(height:8),DropdownButtonFormField<int>(initialValue:_interval,decoration:InputDecoration(labelText:codexText(context, 'فترة الفحص المطلوبة')),items:[DropdownMenuItem(value:5,child:Text(codexText(context, 'كل 5 دقائق'))),DropdownMenuItem(value:15,child:Text(codexText(context, 'كل 15 دقيقة'))),DropdownMenuItem(value:60,child:Text(codexText(context, 'كل ساعة')))],onChanged:(v)=>setState(()=>_interval=v??5)),
  ])),
  actions:[
   TextButton(onPressed:()=>Navigator.pop(context),child:Text(codexText(context, 'إلغاء'))),
   FilledButton(onPressed:(){
    final uri=Uri.tryParse(_url.text.trim());
    if(_name.text.trim().length<2||uri==null||uri.scheme!='https')return;
    Navigator.pop(context,{'name':_name.text.trim(),'monitor_type':_type,'target_url':_url.text.trim(),'interval_minutes':_interval,'is_active':true});
   },child:Text(codexText(context, 'حفظ'))),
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
     Text(codexText(context, 'مراقبة البنية التحتية'),style:const TextStyle(color:Colors.white,fontSize:22,fontWeight:FontWeight.w900)), 
     const SizedBox(height:6),
     Text(codexText(context, 'رؤية حالة المواقع والخدمات ونقاط المراقبة ونتائج الفحوصات المسجلة.'),style:const TextStyle(color:Color(0xFFDCE8FF),fontSize:11,height:1.6)), 
     const SizedBox(height:15),
     Wrap(spacing:8,runSpacing:8,children:[
      _InfrastructureMetric(label:codexText(context, 'نقاط المراقبة'),value:monitorCount.toString()),
      _InfrastructureMetric(label:codexText(context, 'الفحوصات المسجلة'),value:checkCount.toString()),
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
   Text(codexText(context, label),style:const TextStyle(color:Color(0xFFDCE8FF),fontSize:10,fontWeight:FontWeight.w700)), 
  ]),
 );
}
