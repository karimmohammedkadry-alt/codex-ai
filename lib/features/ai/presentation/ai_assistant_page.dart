import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/localization/codex_localization.dart';
import '../../../core/widgets/codex_loading_skeleton.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import 'ai_agent_console_dialog.dart';


class _AiCommandHero extends StatelessWidget {
 const _AiCommandHero();

 @override
 Widget build(BuildContext context) {
  final reduceMotion = MediaQuery.of(context).disableAnimations;
  return Container(
   clipBehavior: Clip.antiAlias,
   padding: const EdgeInsets.fromLTRB(20, 20, 18, 18),
   decoration: BoxDecoration(
    gradient: const LinearGradient(
     begin: Alignment.topRight,
     end: Alignment.bottomLeft,
     colors: [Color(0xFF2563EB), Color(0xFF173B86), Color(0xFF080A0F)],
    ),
    borderRadius: BorderRadius.circular(26),
    boxShadow: [BoxShadow(
     color: const Color(0xFF2563EB).withOpacity(.18),
     blurRadius: 30, offset: const Offset(0, 13),
    )],
   ),
   child: Stack(
    children: [
     Positioned(
      left: -34, top: -48,
      child: Container(
       width: 164, height: 164,
       decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white.withOpacity(.10), width: 20),
       ),
      ),
     ),
     Row(
      children: [
       Expanded(
        child: Column(
         crossAxisAlignment: CrossAxisAlignment.start,
         children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
           Icon(Icons.auto_awesome_rounded, color: Color(0xFFBBD7FF), size: 15),
           SizedBox(width: 7),
           Text('CODEX AI INTELLIGENCE', style: TextStyle(
            color: Color(0xFFBBD7FF), fontSize: 9,
            letterSpacing: 1.35, fontWeight: FontWeight.w900,
           )),
          ]),
          SizedBox(height: 10),
          Text(codexText(context, 'مركز الذكاء والقرارات'), style: const TextStyle(
           color: Colors.white, fontSize: 22,
           fontWeight: FontWeight.w900, height: 1.2,
          )),
          SizedBox(height: 7),
          Text(codexText(context, 'حوّل بيانات العمل إلى رؤى واضحة وخطوات أكثر ذكاءً.'),
           style: TextStyle(color: Color(0xFFDCE8FF), fontSize: 11, height: 1.6)),
         ],
        ),
       ),
       const SizedBox(width: 12),
       SizedBox(
        width: 78, height: 78,
        child: TickerMode(
         enabled: !reduceMotion,
         child: _AiOrbitalMark(reduceMotion: reduceMotion),
        ),
       ),
      ],
     ),
    ],
   ),
  );
 }
}

class _AiOrbitalMark extends StatefulWidget {
 const _AiOrbitalMark({required this.reduceMotion});
 final bool reduceMotion;
 @override
 State<_AiOrbitalMark> createState() => _AiOrbitalMarkState();
}

class _AiOrbitalMarkState extends State<_AiOrbitalMark>
 with SingleTickerProviderStateMixin {
 late final AnimationController _controller = AnimationController(
  vsync: this, duration: const Duration(seconds: 9),
 )..repeat();

 @override
 void dispose() { _controller.dispose(); super.dispose(); }

 @override
 Widget build(BuildContext context) {
  if (widget.reduceMotion) {
   return const _AiOrbitalCore(angle: 0);
  }
  return AnimatedBuilder(
   animation: _controller,
   builder: (context, child) => _AiOrbitalCore(angle: _controller.value * math.pi * 2),
  );
 }
}

class _AiOrbitalCore extends StatelessWidget {
 const _AiOrbitalCore({required this.angle});
 final double angle;

 @override
 Widget build(BuildContext context) => Transform(
  alignment: Alignment.center,
  transform: Matrix4.identity()
   ..setEntry(3, 2, .002)
   ..rotateY(math.sin(angle) * .18)
   ..rotateX(math.cos(angle) * .12),
  child: Stack(alignment: Alignment.center, children: [
   Container(
    width: 70, height: 70,
    decoration: BoxDecoration(
     shape: BoxShape.circle,
     border: Border.all(color: Colors.white.withOpacity(.22), width: 1.2),
     boxShadow: [BoxShadow(color: const Color(0xFF8BC2FF).withOpacity(.22), blurRadius: 22, spreadRadius: 2)],
    ),
   ),
   Transform.rotate(
    angle: angle,
    child: Container(
     width: 66, height: 25,
     decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(30),
      border: Border.all(color: const Color(0xFFBBD7FF).withOpacity(.75), width: 1.2),
     ),
    ),
   ),
   Container(
    width: 43, height: 43,
    decoration: BoxDecoration(
     shape: BoxShape.circle,
     gradient: const LinearGradient(
      begin: Alignment.topLeft, end: Alignment.bottomRight,
      colors: [Color(0xFF9ACBFF), Color(0xFF2563EB), Color(0xFF102B65)],
     ),
     border: Border.all(color: Colors.white.withOpacity(.65), width: 1.2),
     boxShadow: [BoxShadow(color: Colors.black.withOpacity(.24), blurRadius: 15, offset: const Offset(0, 7))],
    ),
    child: const Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 22),
   ),
  ]),
 );
}

class AiAssistantPage extends ConsumerStatefulWidget{
 const AiAssistantPage({super.key});
 @override ConsumerState<AiAssistantPage> createState()=>_AiAssistantPageState();
}
class _AiAssistantPageState extends ConsumerState<AiAssistantPage>{
 late Future<_AiSnapshot> _future;
 _AiSnapshot? _cachedSnapshot;
 bool _refreshing = false;
 bool _refreshRequested = false;
 bool _asking = false;
 String _selectedServiceId='task_delays';
 String? _lastAnswer;
 List<Map<String,dynamic>>? _actionOverrides;
 @override void initState(){super.initState();_future=_loadAndCache();}
 @override void dispose(){super.dispose();}
 Future<_AiSnapshot> _loadAndCache() async {
  final snapshot = await _load();
  _cachedSnapshot = snapshot;
  return snapshot;
 }
 Future<_PagedAiRows> _loadPagedRows(String table,String columns)async{
  final db=ref.read(supabaseClientProvider);
  if(db==null)throw StateError('تعذر الاتصال بالخدمة');
  const pageSize=500;
  const maxRows=5000;
  final rows=<Map<String,dynamic>>[];
  for(var offset=0;offset<maxRows;offset+=pageSize){
   final end=(offset+pageSize>maxRows?maxRows:offset+pageSize)-1;
   final batch=await db.from(table).select(columns).order('id').range(offset,end);
   rows.addAll((batch as List).map((item)=>Map<String,dynamic>.from(item)));
   if(batch.length<end-offset+1)return _PagedAiRows(rows,false);
  }
  final probe=await db.from(table).select('id').order('id').range(maxRows,maxRows);
  return _PagedAiRows(rows,(probe as List).isNotEmpty);
 }

 Future<_AiSnapshot> _load()async{
  final db=ref.read(supabaseClientProvider);
  if(db==null)throw StateError(codexText(context, 'تعذر الاتصال بالخدمة'));
  final policy=await ref.read(accessPolicyProvider.future);
  final restricted=<String>[];
  Future<_PagedAiRows> loadWhenAllowed({required bool allowed,required String label,required String table,required String columns})async{
   final displayLabel=codexText(context,label);
   if(!allowed){
    if(!restricted.contains(displayLabel))restricted.add(displayLabel);
    return const _PagedAiRows([],false);
   }
   try {
    return await _loadPagedRows(table,columns);
   } catch (_) {
    // One optional dataset must not blank the entire assistant page.
    if(!restricted.contains(displayLabel))restricted.add(displayLabel);
    return const _PagedAiRows([],false);
   }
  }
  Future<List<Map<String,dynamic>>> loadActionsWhenAllowed() async {
   final displayLabel=codexText(context,'إجراءات المساعد');
   if(!policy.allows(CodexPermission.viewAi)){
    if(!restricted.contains(displayLabel))restricted.add(displayLabel);
    return const <Map<String,dynamic>>[];
   }
   try {
    final rows=await db.from('ai_action_logs').select().order('created_at',ascending:false).limit(100);
    return rows.map((row)=>Map<String,dynamic>.from(row)).toList(growable:false);
   } catch (_) {
    if(!restricted.contains(displayLabel))restricted.add(displayLabel);
    return const <Map<String,dynamic>>[];
   }
  }
  final canReadTasks=policy.allows(CodexPermission.viewTasks)||policy.allows(CodexPermission.manageTasks);
  final canReadProjects=policy.allows(CodexPermission.viewProjects)||policy.allows(CodexPermission.manageProjects);
  final canReadSales=policy.allows(CodexPermission.viewSales)||policy.allows(CodexPermission.manageSales);
  final canReadFinance=policy.allows(CodexPermission.viewFinance);
  final canReadSubscriptions=policy.allows(CodexPermission.viewSubscriptions)||policy.allows(CodexPermission.manageSubscriptions);
  final canReadTargets=policy.allows(CodexPermission.viewTargets)||policy.allows(CodexPermission.manageTargets);
  final r=await Future.wait<dynamic>(<Future<dynamic>>[
   loadWhenAllowed(allowed:canReadTasks,label:'المهام',table:'tasks',columns:'id,status,due_at,priority'),
   loadWhenAllowed(allowed:canReadProjects,label:'المشروعات',table:'projects',columns:'id,status,due_date'),
   loadWhenAllowed(allowed:canReadSales,label:'فرص البيع',table:'sales_opportunities',columns:'id,stage,amount,currency,probability,expected_close_date'),
   loadActionsWhenAllowed(),
   loadWhenAllowed(allowed:canReadFinance,label:'المؤشرات المالية',table:'client_payments',columns:'id,amount,currency,status,paid_at,due_date'),
   loadWhenAllowed(allowed:canReadFinance,label:'المؤشرات المالية',table:'operational_expenses',columns:'id,amount,currency,expense_date'),
   loadWhenAllowed(allowed:canReadSubscriptions,label:'الاشتراكات',table:'client_subscriptions',columns:'id,amount,currency,billing_interval,status,next_billing_date'),
   loadWhenAllowed(allowed:canReadTargets,label:'الأهداف المتاحة',table:'employee_targets',columns:'id,metric_label,target_value,actual_value,period_start,period_end,department_key'),
   loadWhenAllowed(allowed:canReadFinance,label:'المؤشرات المالية',table:'client_payment_reversals',columns:'id,amount,currency,status,reviewed_at'),
  ]);
  final pages=[r[0] as _PagedAiRows,r[1] as _PagedAiRows,r[2] as _PagedAiRows,
   r[4] as _PagedAiRows,r[5] as _PagedAiRows,r[6] as _PagedAiRows,r[7] as _PagedAiRows,
   r[8] as _PagedAiRows];
  return _AiSnapshot(
   pages[0].rows,pages[1].rows,pages[2].rows,
   r[3] as List<Map<String,dynamic>>,
   pages[3].rows,pages[4].rows,pages[5].rows,pages[6].rows,pages[7].rows,
   {
    codexText(context, 'المهام'):pages[0].truncated,
    codexText(context, 'المشروعات'):pages[1].truncated,
    codexText(context, 'فرص البيع'):pages[2].truncated,
    codexText(context, 'الدفعات'):pages[3].truncated,
    codexText(context, 'المصروفات'):pages[4].truncated,
    codexText(context, 'الاشتراكات'):pages[5].truncated,
    codexText(context, 'الأهداف المتاحة'):pages[6].truncated,
    codexText(context, 'عكوسات الدفعات'):pages[7].truncated,
   },
   restricted.toSet().toList(growable:false),
  );
 }
 void _refresh(){
  if(_refreshing){_refreshRequested=true;return;}
  setState(() {
   _refreshing=true;
   _future=_loadAndCache();
   _actionOverrides=null;
  });
  _future.then((_) {},onError:(Object error,StackTrace stackTrace){
   if(mounted&&_cachedSnapshot!=null){
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(codexText(context, 'تعذر تحديث التحليلات. البيانات الحالية ما زالت معروضة.'))));
   }
  }).whenComplete((){
   if(!mounted)return;
   final refreshAgain=_refreshRequested;
   _refreshRequested=false;
   setState(()=>_refreshing=false);
   if(refreshAgain)_refresh();
  });
 }
 Future<void> _refreshActions() async {
  final db=ref.read(supabaseClientProvider);
  if(db==null)return;
  try{
   final rows=await db.from('ai_action_logs').select().order('created_at',ascending:false).limit(100);
   if(mounted)setState(()=>_actionOverrides=rows.map((row)=>Map<String,dynamic>.from(row)).toList());
  }catch(_){
   // Analytics remain available even if the optional action feed cannot refresh.
  }
 }
 Future<void> _ask(String serviceId) async{
  final matches=_aiServiceOptions.where((item)=>item.id==serviceId).toList();
  if(matches.isEmpty||_asking)return;
  final service=matches.first;
  final db=ref.read(supabaseClientProvider);if(db==null)return;
  setState(()=>_asking=true);
  try{
   final policy=await ref.read(accessPolicyProvider.future);
   if(!policy.allows(CodexPermission.viewAi)){
    throw StateError('لا تملك صلاحية استخدام مساعد CODEX.');
   }
   if(!service.permissions.any(policy.allows)){
    throw StateError('الخدمة المحددة غير متاحة حسب صلاحيات حسابك.');
   }
   final result=await db.functions.invoke('codex-ai-assistant',body:{'service_id':service.id});
   if(result.status<200||result.status>=300)throw StateError('HTTP ${result.status}: ${result.data}');
   final data=Map<String,dynamic>.from(result.data as Map);
   if(mounted){
    setState(()=>_lastAnswer=data['response'] as String? ?? codexText(context, 'لم يصل رد من المساعد.'));
    await _refreshActions();
   }
  }catch(e){
   if(mounted)setState(()=>_lastAnswer=e is StateError?e.message.toString():codexText(context, 'تعذر تشغيل المساعد. تحقق من الاتصال والإعدادات ثم حاول مرة أخرى.'));
  }finally{
   if(mounted)setState(()=>_asking=false);
  }
 }
 Future<void> _execute(Map<String,dynamic> item) async{
  final db=ref.read(supabaseClientProvider);if(db==null)return;
  try{
   await db.rpc('execute_codex_ai_actions',params:{'p_log_id':item['id']});
   await _refreshActions();
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(codexText(context, 'تم تنفيذ الإجراء المعتمد.'))));
  }catch(e){
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(codexText(context, 'تعذر تنفيذ الإجراء. تحقق من الموافقة والصلاحيات ثم حاول مرة أخرى.'))));
  }
 }
 Future<void> _review(Map<String,dynamic> item,String status)async{
  final db=ref.read(supabaseClientProvider);
  if(db==null)return;
  if(status!='approved'&&status!='rejected')return;
  try{
   await db.rpc('review_codex_ai_action',params:{
    'p_log_id':item['id'],
    'p_decision':status,
   });
   await _refreshActions();
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content:Text(codexText(context, status=='approved'?'تم اعتماد الإجراء المقترح.':'تم رفض الإجراء المقترح.')),
   ));
  }catch(e){
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(codexText(context, 'تعذر تحديث القرار. تحقق من حالة الطلب والصلاحيات.'))));
  }
 }
 @override Widget build(BuildContext context){
  final policy=ref.watch(accessPolicyProvider).valueOrNull;
  final canManage=policy?.allows(CodexPermission.manageAi)??false;
  // The Edge Function independently requires ai.view; do not display service
  // choices that the backend will reject even if their data permission exists.
  final canUseAssistant=policy?.allows(CodexPermission.viewAi)==true;
  final availableServices=canUseAssistant
      ? _aiServiceOptions.where((service)=>service.permissions.any((permission)=>policy?.allows(permission)==true)).toList()
      : <_AiServiceOption>[];
  final selectedMatches=availableServices.where((service)=>service.id==_selectedServiceId).toList();
  final selectedService=selectedMatches.isNotEmpty?selectedMatches.first:(availableServices.isEmpty?null:availableServices.first);
  return Directionality(textDirection:Directionality.of(context),child:Scaffold(
   appBar:AppBar(title:Text(codexText(context, 'مساعد CODEX والتحليلات الذكية')),actions:[if(canManage) IconButton(onPressed:()=>showDialog<void>(context:context,builder:(_)=>const AiAgentConsoleDialog()),icon:const Icon(Icons.smart_toy_outlined),tooltip:codexText(context, 'إدارة AI Agents')),IconButton(onPressed:_refresh,icon:const Icon(Icons.refresh),tooltip:codexText(context, 'تحديث'))]),
   body:FutureBuilder<_AiSnapshot>(future:_future,builder:(context,snap){
    final d=snap.data??_cachedSnapshot;
    if(d==null&&snap.connectionState==ConnectionState.waiting)return const CodexLoadingSkeleton();
    if(d==null&&snap.hasError)return Center(child:Padding(
      padding:const EdgeInsets.all(24),
      child:Column(mainAxisSize:MainAxisSize.min,children:[
       const Icon(Icons.cloud_off_rounded,size:40),
       const SizedBox(height:10),
       Text(codexText(context, 'تعذر تحميل التحليلات الآن. تحقق من الاتصال وحاول مرة أخرى.'),textAlign:TextAlign.center),
       const SizedBox(height:12),
       FilledButton.icon(onPressed:_refresh,icon:const Icon(Icons.refresh),label:Text(codexText(context, 'إعادة المحاولة'))),
      ]),
     ));
    if(d==null)return const CodexLoadingSkeleton();
    final now=DateTime.now();
    final overdue=d.tasks.where((t)=>!['done','cancelled'].contains(t['status'])&&(DateTime.tryParse(t['due_at']?.toString()??'')?.isBefore(now)??false)).length;
    final blocked=d.tasks.where((t)=>t['status']=='blocked').length;
    final activeProjects=d.projects.where((p)=>p['status']=='active').length;
    final lateProjects=d.projects.where((p)=>!['completed','cancelled'].contains(p['status'])&&(DateTime.tryParse(p['due_date']?.toString()??'')?.isBefore(now)??false)).length;
    final open=d.opportunities.where((o)=>!['won','lost'].contains(o['stage']));
    final weightedByCurrency=_sumByCurrency(open.toList(),(o)=>((o['amount'] as num?)?.toDouble()??0)*((o['probability'] as num?)?.toDouble()??0)/100);
    final forecast90ByCurrency=_sumByCurrency(open.where((o){
      final close=DateTime.tryParse(o['expected_close_date']?.toString()??'');
      return close!=null&&!close.isBefore(now)&&close.isBefore(now.add(const Duration(days:90)));
    }).toList(),(o)=>((o['amount'] as num?)?.toDouble()??0)*((o['probability'] as num?)?.toDouble()??0)/100);
    final since30=now.subtract(const Duration(days:30));
    final grossCashReceived=_sumByCurrency(d.payments.where((p)=>p['status']=='paid'&&(DateTime.tryParse(p['paid_at']?.toString()??'')?.isAfter(since30)??false)).toList(),(p)=>(p['amount'] as num?)?.toDouble()??0);
    final reversedCash=_sumByCurrency(d.reversals.where((r)=>r['status']=='completed'&&(DateTime.tryParse(r['reviewed_at']?.toString()??'')?.isAfter(since30)??false)).toList(),(r)=>(r['amount'] as num?)?.toDouble()??0);
    final cashReceived=<String,double>{};
    for(final currency in {...grossCashReceived.keys,...reversedCash.keys}) {
      cashReceived[currency]=(grossCashReceived[currency]??0)-(reversedCash[currency]??0);
    }
    final expenses30=_sumByCurrency(d.expenses.where((e)=>DateTime.tryParse(e['expense_date']?.toString()??'')?.isAfter(since30)??false).toList(),(e)=>(e['amount'] as num?)?.toDouble()??0);
    final netCash=<String,double>{};
    for(final currency in {...cashReceived.keys,...expenses30.keys}){netCash[currency]=(cashReceived[currency]??0)-(expenses30[currency]??0);}
    final recurring=_sumByCurrency(d.subscriptions.where((s)=>s['status']=='active').toList(),(s){
      final amount=(s['amount'] as num?)?.toDouble()??0;
      return switch(s['billing_interval']){'quarterly'=>amount/3,'yearly'=>amount/12,_=>amount};
    });
    final overduePayments=d.payments.where((p)=>p['status']=='pending'&&(DateTime.tryParse(p['due_date']?.toString()??'')?.isBefore(now)??false)).toList();
    final overduePaymentAmounts=_sumByCurrency(overduePayments,(p)=>(p['amount'] as num?)?.toDouble()??0);
    final todayKey='${now.year}-${now.month.toString().padLeft(2,'0')}-${now.day.toString().padLeft(2,'0')}';
    final currentTargets=d.targets.where((t)=>(t['period_start'] as String? ?? '9999-99-99').compareTo(todayKey)<=0&&(t['period_end'] as String? ?? '0000-00-00').compareTo(todayKey)>=0).toList();
    final targetAverage=currentTargets.isEmpty?0.0:currentTargets.map((t){
      final goal=(t['target_value'] as num?)?.toDouble()??0;final actual=(t['actual_value'] as num?)?.toDouble()??0;
      return goal<=0?0.0:(actual/goal*100).clamp(0.0,100.0);
    }).fold<double>(0,(sum,v)=>sum+v)/currentTargets.length;
    final actionRows=_actionOverrides ?? d.actions;
    final pending=actionRows.where((a)=>a['approval_status']=='pending' || (a['approval_status']=='approved' && (a['proposed_actions'] as List? ?? []).isNotEmpty)).toList();
    return ListView(padding:const EdgeInsets.all(16),children:[
     if(_refreshing)const LinearProgressIndicator(minHeight:2),
     const _AiCommandHero(),
     if(d.truncatedDatasets.isNotEmpty)Card(child:Padding(padding:const EdgeInsets.all(14),child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Icon(Icons.warning_amber_rounded,color:Colors.orange),const SizedBox(width:10),
      Expanded(child:Text(codexText(context, 'التحليل جزئي: وصلنا إلى حد 5,000 سجل في ${d.truncatedDatasets.join("، ")}. المؤشرات لا تشمل بقية السجلات؛ لا تعتبر غياب نتيجة دليلًا قاطعًا.'),style:const TextStyle(fontSize:12))),
     ]))),
     if(d.restrictedDatasets.isNotEmpty)Card(child:Padding(padding:const EdgeInsets.all(14),child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Icon(Icons.lock_outline,color:Colors.orange),const SizedBox(width:10),
      Expanded(child:Text(codexText(context, 'بعض المؤشرات غير متاحة بسبب الصلاحيات: ') + d.restrictedDatasets.join('، ') + codexText(context, '. لم يتم احتساب البيانات المحجوبة كأنها صفر.'),style:const TextStyle(fontSize:12))),
     ]))),
     Padding(padding:const EdgeInsets.only(bottom:8),child:Text(codexText(context, 'الأرقام المعروضة تعكس السجلات المتاحة لحسابك حسب صلاحياتك ونطاق الوصول؛ وقد لا تمثل إجمالي الشركة.'),style:Theme.of(context).textTheme.bodySmall)),
     const SizedBox(height:12),
     Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Row(children:[const Icon(Icons.auto_awesome,size:28),const SizedBox(width:10),Expanded(child:Text(codexText(context, 'مركز الرؤى واتخاذ القرار'),style:const TextStyle(fontSize:17,fontWeight:FontWeight.w900)))]),
      const SizedBox(height:8),
      Text(codexText(context, 'تابع مؤشرات العمل واحصل على رؤى عملية تساعدك في ترتيب الأولويات واتخاذ القرارات.')),
     ]))),
     const SizedBox(height:12),
     Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Text(codexText(context, 'اسأل مساعد CODEX'),style:const TextStyle(fontWeight:FontWeight.w900)),
      const SizedBox(height:8),
      if(availableServices.isEmpty)
       Text(codexText(context, 'لا توجد خدمات تحليل متاحة لحسابك حسب الصلاحيات الحالية.')),
      if(availableServices.isNotEmpty)
       DropdownButtonFormField<String>(
        initialValue:selectedService!.id,
        isExpanded:true,
        decoration:InputDecoration(labelText:codexText(context, 'اختار خدمة محددة'),border:const OutlineInputBorder(),prefixIcon:const Icon(Icons.tune_rounded)),
        items:availableServices.map((service)=>DropdownMenuItem<String>(value:service.id,child:Text(codexText(context, service.label)))).toList(),
        onChanged:_asking?null:(value){if(value!=null)setState(()=>_selectedServiceId=value);},
       ),
      const SizedBox(height:8),
      Align(alignment:AlignmentDirectional.centerEnd,child:FilledButton.icon(
       onPressed:_asking||selectedService==null?null:()=>_ask(selectedService.id),
       icon:_asking?const SizedBox(width:16,height:16,child:CircularProgressIndicator(strokeWidth:2)):const Icon(Icons.play_arrow_rounded),
       label:Text(codexText(context, _asking?'جاري التحليل':'تشغيل الخدمة')),
      )),
      if(_lastAnswer!=null)Padding(padding:const EdgeInsets.only(top:12),child:Container(padding:const EdgeInsets.all(12),decoration:BoxDecoration(color:Theme.of(context).colorScheme.surfaceContainerHighest,borderRadius:BorderRadius.circular(12)),child:SelectableText(_lastAnswer!))),
     ]))),
     const SizedBox(height:10),
     Wrap(spacing:8,runSpacing:8,children:[
      _Metric(codexText(context, 'مهام متأخرة'),d.restrictedDatasets.contains(codexText(context, 'المهام'))?'—':'$overdue',Icons.warning_amber_outlined),
      _Metric(codexText(context, 'مهام متوقفة'),d.restrictedDatasets.contains(codexText(context, 'المهام'))?'—':'$blocked',Icons.pause_circle_outline),
      _Metric(codexText(context, 'مشروعات نشطة'),d.restrictedDatasets.contains(codexText(context, 'المشروعات'))?'—':'$activeProjects',Icons.account_tree_outlined),
      _Metric(codexText(context, 'مشروعات متأخرة'),d.restrictedDatasets.contains(codexText(context, 'المشروعات'))?'—':'$lateProjects',Icons.event_busy_outlined),
      _Metric(codexText(context, 'دفعات متأخرة'),d.restrictedDatasets.contains(codexText(context, 'المؤشرات المالية'))?'—':'${overduePayments.length}',Icons.payment_outlined),
      _Metric(codexText(context, 'الأهداف المتاحة'),currentTargets.length.toString(),Icons.track_changes_outlined),
     ]),
     Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text(codexText(context, 'المؤشرات المالية'),style:const TextStyle(fontWeight:FontWeight.w900,fontSize:16)),
      const SizedBox(height:10),
      _FinanceLine(codexText(context, 'إجمالي التحصيلات آخر 30 يوم'),d.restrictedDatasets.contains(codexText(context, 'المؤشرات المالية'))?'غير متاح حسب الصلاحيات':_formatMoneyMap(grossCashReceived)),
       _FinanceLine(codexText(context, 'العكوسات المحاسبية المعتمدة آخر 30 يوم'),d.restrictedDatasets.contains(codexText(context, 'المؤشرات المالية'))?'غير متاح حسب الصلاحيات':_formatMoneyMap(reversedCash)),
       _FinanceLine(codexText(context, 'صافي التحصيلات بعد العكوسات'),d.restrictedDatasets.contains(codexText(context, 'المؤشرات المالية'))?'غير متاح حسب الصلاحيات':_formatMoneyMap(cashReceived)),
      _FinanceLine(codexText(context, 'مصروفات آخر 30 يوم'),d.restrictedDatasets.contains(codexText(context, 'المؤشرات المالية'))?'غير متاح حسب الصلاحيات':_formatMoneyMap(expenses30)),
      _FinanceLine(codexText(context, 'صافي الحركة النقدية المسجلة'),d.restrictedDatasets.contains(codexText(context, 'المؤشرات المالية'))?'غير متاح حسب الصلاحيات':_formatMoneyMap(netCash)),
      _FinanceLine(codexText(context, 'الاشتراكات الشهرية المكافئة'),d.restrictedDatasets.contains(codexText(context, 'الاشتراكات'))?'غير متاح حسب الصلاحيات':_formatMoneyMap(recurring)),
      _FinanceLine(codexText(context, 'القيمة المرجحة لفرص البيع المفتوحة'),d.restrictedDatasets.contains(codexText(context, 'فرص البيع'))?'غير متاح حسب الصلاحيات':_formatMoneyMap(weightedByCurrency)),
      _FinanceLine(codexText(context, 'توقع الفرص المرجحة خلال 90 يومًا'),d.restrictedDatasets.contains(codexText(context, 'فرص البيع'))?'غير متاح حسب الصلاحيات':_formatMoneyMap(forecast90ByCurrency)),
      _FinanceLine(codexText(context, 'مدفوعات متأخرة'),d.restrictedDatasets.contains(codexText(context, 'المؤشرات المالية'))?'غير متاح حسب الصلاحيات':_formatMoneyMap(overduePaymentAmounts)),
      const SizedBox(height:5),
      Text(codexText(context, 'كل عملة منفصلة؛ لا نجمع عملات مختلفة. صافي الحركة النقدية ليس صافي ربح محاسبي.'),style:const TextStyle(fontSize:11,color:Colors.grey)),
     ]))),
     Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text(codexText(context, 'مؤشرات الأهداف والبيع المتاحة'),style:const TextStyle(fontWeight:FontWeight.w900,fontSize:16)),
      const SizedBox(height:10),
      _FinanceLine(codexText(context, 'الأهداف الظاهرة في نطاقك'),'${currentTargets.length}'),
      _FinanceLine(codexText(context, 'متوسط تحقيق الأهداف الظاهرة'),'${targetAverage.toStringAsFixed(1)}%'),
      _FinanceLine(codexText(context, 'فرص البيع المفتوحة'),d.restrictedDatasets.contains(codexText(context, 'فرص البيع'))?'غير متاح حسب الصلاحيات':'${open.length}'),
     ]))),
     Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text(codexText(context, 'توصيات تشغيلية'),style:const TextStyle(fontWeight:FontWeight.w900,fontSize:16)),
      const SizedBox(height:10),
      _Insight(icon:Icons.task_alt,text:codexText(context, d.restrictedDatasets.contains(codexText(context, 'المهام'))?codexText(context, 'بيانات المهام غير متاحة حسب صلاحيات حسابك.'):overdue>0?codexText(context, 'توجد مهام متأخرة ضمن السجلات المتاحة؛ راجع المسؤول وموعد التسليم.'):codexText(context, 'لا توجد مهام متأخرة ضمن السجلات المتاحة.'))),
      _Insight(icon:Icons.block,text:codexText(context, d.restrictedDatasets.contains(codexText(context, 'المهام'))?codexText(context, 'لا يمكن تقييم المهام المتوقفة بدون صلاحية عرض المهام.'):blocked>0?codexText(context, 'توجد مهام متوقفة ضمن السجلات المتاحة؛ حدد سبب التعطيل.'):codexText(context, 'لا توجد مهام متوقفة ضمن السجلات المتاحة.'))),
      _Insight(icon:Icons.trending_up,text:codexText(context, d.restrictedDatasets.contains(codexText(context, 'فرص البيع'))?codexText(context, 'بيانات فرص البيع غير متاحة حسب صلاحيات حسابك.'):codexText(context, 'القيمة المرجحة لفرص البيع الظاهرة حسب العملة: ') + _formatMoneyMap(weightedByCurrency) + '.')),
      _Insight(icon:Icons.payments_outlined,text:codexText(context, d.restrictedDatasets.contains(codexText(context, 'المؤشرات المالية'))?codexText(context, 'بيانات التحصيلات غير متاحة حسب صلاحيات حسابك.'):overduePayments.isNotEmpty?codexText(context, 'توجد دفعات متأخرة ضمن السجلات المتاحة.'):codexText(context, 'لا توجد دفعات متأخرة ضمن السجلات المتاحة.'))),
      _Insight(icon:Icons.track_changes_outlined,text:codexText(context, currentTargets.isEmpty?codexText(context, 'لا توجد أهداف ظاهرة في نطاق حسابك للفترة الحالية.'):codexText(context, 'متوسط تحقيق الأهداف الظاهرة ') + '${targetAverage.toStringAsFixed(1)}%.')),
      _Insight(icon:Icons.account_tree,text:codexText(context, d.restrictedDatasets.contains(codexText(context, 'المشروعات'))?codexText(context, 'بيانات المشروعات غير متاحة حسب صلاحيات حسابك.'):lateProjects>0?codexText(context, 'توجد مشروعات متأخرة ضمن المشروعات الظاهرة.'):codexText(context, 'لا توجد مشروعات متأخرة ضمن المشروعات الظاهرة.'))),
     ]))),
     const SizedBox(height:14),
     Row(children:[Expanded(child:Text(codexText(context, 'مراجعة إجراءات AI المقترحة'),style:const TextStyle(fontWeight:FontWeight.w900,fontSize:16))),Text(codexText(context, 'معلقة: ${pending.length}'))]),
     const SizedBox(height:8),
     if(pending.isEmpty)Card(child:Padding(padding:const EdgeInsets.all(18),child:Text(codexText(context, 'لا توجد إجراءات تنتظر المراجعة.')))), 
     for(final item in pending)Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text(item['request_text'] as String? ?? codexText(context, 'طلب بدون عنوان'),style:const TextStyle(fontWeight:FontWeight.w800)),
      if(item['response_summary']!=null)Padding(padding:const EdgeInsets.only(top:6),child:Text(item['response_summary'] as String)),
      const SizedBox(height:8),
      if(item['approval_status']=='pending' && canManage)Wrap(spacing:8,children:[
       OutlinedButton.icon(onPressed:()=>_review(item,'rejected'),icon:const Icon(Icons.close),label:Text(codexText(context, 'رفض'))),
       FilledButton.icon(onPressed:()=>_review(item,'approved'),icon:const Icon(Icons.check),label:Text(codexText(context, 'موافقة على المقترح'))),
      ]),
      if(item['approval_status']=='approved' && canManage)FilledButton.tonalIcon(onPressed:()=>_execute(item),icon:const Icon(Icons.play_arrow),label:Text(codexText(context, 'تنفيذ الإجراء المعتمد'))),
      Text(codexText(context, 'الحالة: ${codexText(context, item['approval_status']?.toString() ?? 'غير معروفة')}'),style:Theme.of(context).textTheme.bodySmall),
     ]))),
     const SizedBox(height:20),
     Text(codexText(context, 'سجل الإجراءات: ${actionRows.length}'),style:Theme.of(context).textTheme.bodySmall),
    ]);
   }),
  ));
 }
}
class _AiServiceOption{
 const _AiServiceOption({required this.id,required this.label,required this.permissions});
 final String id;
 final String label;
 final List<CodexPermission> permissions;
}
const _aiServiceOptions=<_AiServiceOption>[
 _AiServiceOption(id:'task_delays',label:'تحليل تأخر المهام',permissions:[CodexPermission.viewTasks,CodexPermission.manageTasks]),
 _AiServiceOption(id:'project_health',label:'تقييم حالة المشروعات',permissions:[CodexPermission.viewProjects,CodexPermission.manageProjects]),
 _AiServiceOption(id:'sales_pipeline',label:'تحليل فرص البيع',permissions:[CodexPermission.viewSales,CodexPermission.manageSales,CodexPermission.createOwnSales]),
 _AiServiceOption(id:'cashflow',label:'مراجعة التحصيلات والمصروفات',permissions:[CodexPermission.viewFinance]),
 _AiServiceOption(id:'targets',label:'متابعة الأهداف',permissions:[CodexPermission.viewTargets,CodexPermission.manageTargets]),
 _AiServiceOption(id:'subscriptions',label:'مراجعة الاشتراكات',permissions:[CodexPermission.viewSubscriptions,CodexPermission.manageSubscriptions]),
];

class _PagedAiRows{
 const _PagedAiRows(this.rows,this.truncated);
 final List<Map<String,dynamic>> rows;
 final bool truncated;
}
class _AiSnapshot{
 const _AiSnapshot(this.tasks,this.projects,this.opportunities,this.actions,this.payments,this.expenses,this.subscriptions,this.targets,this.reversals,this.completeness,this.restrictedDatasets);
 final List<Map<String,dynamic>> tasks,projects,opportunities,actions,payments,expenses,subscriptions,targets,reversals;
 final Map<String,bool> completeness;
 final List<String> restrictedDatasets;
 List<String> get truncatedDatasets=>completeness.entries.where((entry)=>entry.value).map((entry)=>entry.key).toList(growable:false);
}
Map<String,double> _sumByCurrency(List<Map<String,dynamic>> rows,double Function(Map<String,dynamic>) amount){
 final totals=<String,double>{};
 for(final row in rows){final currency=(row['currency'] as String? ?? 'غير محدد').toUpperCase();totals[currency]=(totals[currency]??0)+amount(row);}
 return totals;
}
String _formatMoneyMap(Map<String,double> values){
 if(values.isEmpty)return 'لا توجد بيانات';
 final entries=values.entries.toList()..sort((a,b)=>a.key.compareTo(b.key));
 return entries.map((e)=>'${e.key} ${e.value.toStringAsFixed(0)}').join(' • ');
}
class _FinanceLine extends StatelessWidget{
 const _FinanceLine(this.label,this.value);final String label,value;
 @override Widget build(BuildContext context)=>Padding(padding:const EdgeInsets.symmetric(vertical:6),child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[Expanded(flex:5,child:Text(codexText(context, label))),const SizedBox(width:10),Expanded(flex:6,child:Text(codexText(context, value),style:const TextStyle(fontWeight:FontWeight.w800)))]));
}
class _Metric extends StatelessWidget{const _Metric(this.label,this.value,this.icon);final String label,value;final IconData icon;@override Widget build(BuildContext context)=>SizedBox(width:MediaQuery.sizeOf(context).width>600?180:155,child:Card(child:Padding(padding:const EdgeInsets.all(13),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Icon(icon,color:Theme.of(context).colorScheme.primary),const SizedBox(height:8),Text(value,style:Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight:FontWeight.w900)),Text(codexText(context, label),style:Theme.of(context).textTheme.bodySmall)]))));}
class _Insight extends StatelessWidget{const _Insight({required this.icon,required this.text});final IconData icon;final String text;@override Widget build(BuildContext context)=>Padding(padding:const EdgeInsets.only(top:9),child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[Icon(icon,size:18),const SizedBox(width:9),Expanded(child:Text(codexText(context, text)))]));}
