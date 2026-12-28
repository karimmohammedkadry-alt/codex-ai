import 'package:flutter/material.dart';
import '../../../core/localization/codex_localization.dart';
import '../../../core/widgets/codex_loading_skeleton.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import 'ai_agent_console_dialog.dart';
import 'ai_workspace_visual.dart';


class _AiCommandHero extends StatelessWidget {
  const _AiCommandHero();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.outlineVariant.withOpacity(.65)),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: colors.primary.withOpacity(.09),
              borderRadius: BorderRadius.circular(15),
            ),
            child: Icon(Icons.auto_awesome_rounded, color: colors.primary, size: 25),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CODEX INTELLIGENCE',
                  style: TextStyle(
                    color: colors.primary,
                    fontSize: 9,
                    letterSpacing: 1.15,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  codexText(context, 'مركز الذكاء والقرارات'),
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  codexText(context, 'حوّل بيانات العمل إلى رؤى واضحة وخطوات أكثر ذكاءً.'),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class AiAssistantPage extends ConsumerStatefulWidget{
 const AiAssistantPage({super.key});
 @override ConsumerState<AiAssistantPage> createState()=>_AiAssistantPageState();
}
class _AiAssistantPageState extends ConsumerState<AiAssistantPage>{
 late Future<_AiSnapshot> _future;
 final _prompt = TextEditingController();
 String _selectedServiceId = 'task_delays';
 bool _asking = false;
 String? _lastAnswer;
 @override void initState(){super.initState();_future=_load();}
 @override void dispose(){_prompt.dispose();super.dispose();}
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
   if(!allowed){
    final displayLabel=codexText(context,label);
    if(!restricted.contains(displayLabel))restricted.add(displayLabel);
    return const _PagedAiRows([],false);
   }
   return _loadPagedRows(table,columns);
  }
  final canReadTasks=policy.allows(CodexPermission.viewTasks)||policy.allows(CodexPermission.manageTasks);
  final canReadProjects=policy.allows(CodexPermission.viewProjects)||policy.allows(CodexPermission.manageProjects);
  final canReadSales=policy.allows(CodexPermission.viewSales)||policy.allows(CodexPermission.manageSales);
  final canReadFinance=policy.allows(CodexPermission.viewFinance);
  final canReadSubscriptions=policy.allows(CodexPermission.viewSubscriptions)||policy.allows(CodexPermission.manageSubscriptions);
  final canReadAiLogs=policy.allows(CodexPermission.viewAi)||policy.allows(CodexPermission.manageAi);
  final canReadTargets=policy.allows(CodexPermission.viewTargets)||policy.allows(CodexPermission.manageTargets);
  Future<List<dynamic>> loadAiLogs() async {
   if(!canReadAiLogs) {
    final label=codexText(context,'سجل إجراءات الذكاء الاصطناعي');
    if(!restricted.contains(label))restricted.add(label);
    return <dynamic>[];
   }
   return await db.from('ai_action_logs').select()
    .order('created_at',ascending:false).limit(100);
  }
  final r=await Future.wait<dynamic>(<Future<dynamic>>[
   loadWhenAllowed(allowed:canReadTasks,label:'المهام',table:'tasks',columns:'id,status,due_at,priority'),
   loadWhenAllowed(allowed:canReadProjects,label:'المشروعات',table:'projects',columns:'id,status,due_date'),
   loadWhenAllowed(allowed:canReadSales,label:'فرص البيع',table:'sales_opportunities',columns:'id,stage,amount,currency,probability,expected_close_date'),
   loadAiLogs(),
   loadWhenAllowed(allowed:canReadFinance,label:'المؤشرات المالية',table:'client_payments',columns:'id,amount,currency,status,paid_at,due_date'),
   loadWhenAllowed(allowed:canReadFinance,label:'المؤشرات المالية',table:'operational_expenses',columns:'id,amount,currency,expense_date'),
   loadWhenAllowed(allowed:canReadSubscriptions,label:'الاشتراكات',table:'client_subscriptions',columns:'id,amount,currency,billing_interval,status,next_billing_date'),
   loadWhenAllowed(allowed:canReadTargets,label:'الأهداف المتاحة',table:'employee_targets',columns:'id,metric_label,target_value,actual_value,period_start,period_end,department_key'),
   loadWhenAllowed(allowed:canReadFinance,label:'المؤشرات المالية',table:'client_payment_reversals',columns:'id,amount,currency,status,created_at'),
  ]);
  final pages=[r[0] as _PagedAiRows,r[1] as _PagedAiRows,r[2] as _PagedAiRows,
   r[4] as _PagedAiRows,r[5] as _PagedAiRows,r[6] as _PagedAiRows,r[7] as _PagedAiRows,
   r[8] as _PagedAiRows];
  return _AiSnapshot(
   pages[0].rows,pages[1].rows,pages[2].rows,
   (r[3] as List).map((e)=>Map<String,dynamic>.from(e)).toList(),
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
   List<Map<String,String>> _availableServices(AccessPolicy policy) {
   final services=<Map<String,String>>[];
   void add(bool allowed,String id,String label) { if(allowed) services.add({'id':id,'label':label}); }
   add(policy.allows(CodexPermission.viewTasks)||policy.allows(CodexPermission.manageTasks),'task_delays','تحليل المهام المتأخرة');
   add(policy.allows(CodexPermission.viewProjects)||policy.allows(CodexPermission.manageProjects),'project_health','صحة المشروعات');
   add(policy.allows(CodexPermission.viewSales)||policy.allows(CodexPermission.manageSales)||policy.allows(CodexPermission.createOwnSales),'sales_pipeline','مسار المبيعات');
   add(policy.allows(CodexPermission.viewFinance),'cashflow','التدفقات النقدية');
   add(policy.allows(CodexPermission.viewTargets)||policy.allows(CodexPermission.manageTargets),'targets','أداء الأهداف');
   add(policy.allows(CodexPermission.viewSubscriptions)||policy.allows(CodexPermission.manageSubscriptions),'subscriptions','الاشتراكات');
   return services;
  }
  void _refresh(){if(!mounted)return;setState(()=>_future=_load());}
 Future<void> _ask() async{
  final prompt=_prompt.text.trim();
  if(prompt.length<3||_asking)return;
  final db=ref.read(supabaseClientProvider);if(db==null)return;
  setState(()=>_asking=true);
  try{
   final policy=await ref.read(accessPolicyProvider.future);
   final services=_availableServices(policy);
   final serviceId=services.any((service)=>service['id']==_selectedServiceId)
    ?_selectedServiceId
    :(services.isEmpty?null:services.first['id']);
   if(serviceId==null) {
    if(mounted)setState(()=>_lastAnswer=codexText(context,'لا توجد خدمة تحليل متاحة لحسابك أو أن صلاحياتك لا تسمح بها.'));
    return;
   }
   if(mounted&&_selectedServiceId!=serviceId)setState(()=>_selectedServiceId=serviceId);
   final result=await db.functions.invoke('codex-ai-assistant',body:{'service_id':serviceId,'prompt':prompt});
   if(result.status<200||result.status>=300)throw StateError('HTTP ${result.status}: ${result.data}');
   final data=Map<String,dynamic>.from(result.data as Map);
   if(mounted){
    setState(()=>_lastAnswer=data['response'] as String? ?? codexText(context, 'لم يصل رد من المساعد.'));
    _prompt.clear();
    _refresh();
   }
  }catch(e){
   if(mounted){
    final raw=e.toString();
    final message=raw.contains('No confirmed free AI provider is configured')
      ?'مفيش مزود ذكاء اصطناعي مجاني متجهز. راجع مفاتيح Supabase Edge Function Secrets وإقرار المجانية للمزودين.'
      :raw.contains('All configured free AI providers failed')
       ?'كل مزودي الذكاء الاصطناعي المجانيين المتجهزين فشلوا في الاستجابة. راجع حالة المزود وحاول لاحقًا.'
       :raw.contains('HTTP 429')
        ?'وصلنا لحد الاستخدام المؤقت للمزود. استنى شوية وجرب تاني.'
        :'تعذر تشغيل المساعد. تحقق من الاتصال والإعدادات ثم حاول مرة أخرى.';
    setState(()=>_lastAnswer=codexText(context,message));
   }
  }finally{
   if(mounted)setState(()=>_asking=false);
  }
 }
 Future<void> _execute(Map<String,dynamic> item) async{
  if(ref.read(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageAi)!=true)return;
  final db=ref.read(supabaseClientProvider);if(db==null)return;
  try{
   await db.rpc('execute_codex_ai_actions',params:{'p_log_id':item['id']});
   _refresh();
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(codexText(context, 'تم تنفيذ الإجراء المعتمد.'))));
  }catch(e){
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(codexText(context, 'تعذر تنفيذ الإجراء. تحقق من الموافقة والصلاحيات ثم حاول مرة أخرى.'))));
  }
 }
 Future<void> _review(Map<String,dynamic> item,String status)async{
  if(ref.read(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageAi)!=true)return;
  final db=ref.read(supabaseClientProvider);
  if(db==null)return;
  if(status!='approved'&&status!='rejected')return;
  try{
   await db.rpc('review_codex_ai_action',params:{
    'p_log_id':item['id'],
    'p_decision':status,
   });
   _refresh();
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content:Text(codexText(context, status=='approved'?'تم اعتماد الإجراء المقترح.':'تم رفض الإجراء المقترح.')),
   ));
  }catch(e){
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(codexText(context, 'تعذر تحديث القرار. تحقق من حالة الطلب والصلاحيات.'))));
  }
 }
 @override Widget build(BuildContext context){
  final currentPolicy=ref.watch(accessPolicyProvider).valueOrNull;
  final canManage=currentPolicy?.allows(CodexPermission.manageAi)??false;
  final availableServices=currentPolicy==null?<Map<String,String>>[]:_availableServices(currentPolicy);
  final selectedServiceId=availableServices.any((service)=>service['id']==_selectedServiceId)?_selectedServiceId:(availableServices.isEmpty?null:availableServices.first['id']);
  return Directionality(textDirection:Directionality.of(context),child:Scaffold(
   appBar:AppBar(title:Text(codexText(context, 'مساعد CODEX والتحليلات الذكية')),actions:[if(canManage) IconButton(onPressed:()=>showDialog<void>(context:context,builder:(_)=>const AiAgentConsoleDialog()),icon:const Icon(Icons.smart_toy_outlined),tooltip:codexText(context, 'إدارة AI Agents')),IconButton(onPressed:_refresh,icon:const Icon(Icons.refresh),tooltip:codexText(context, 'تحديث'))]),
   body:FutureBuilder<_AiSnapshot>(future:_future,builder:(context,snap){
    if(snap.connectionState==ConnectionState.waiting)return const CodexLoadingSkeleton();
    if(snap.hasError)return Center(child:Padding(
      padding:const EdgeInsets.all(24),
      child:Column(mainAxisSize:MainAxisSize.min,children:[
       const Icon(Icons.cloud_off_rounded,size:40),
       const SizedBox(height:10),
       Text(codexText(context, 'تعذر تحميل التحليلات الآن. تحقق من الاتصال وحاول مرة أخرى.'),textAlign:TextAlign.center),
       const SizedBox(height:12),
       FilledButton.icon(onPressed:_refresh,icon:const Icon(Icons.refresh),label:Text(codexText(context, 'إعادة المحاولة'))),
      ]),
     ));
    final d=snap.data!;final now=DateTime.now();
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
    final reversedCash=_sumByCurrency(d.reversals.where((r)=>r['status']=='completed'&&(DateTime.tryParse(r['created_at']?.toString()??'')?.isAfter(since30)??false)).toList(),(r)=>(r['amount'] as num?)?.toDouble()??0);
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
    final pending=d.actions.where((a)=>a['approval_status']=='pending' || (a['approval_status']=='approved' && (a['proposed_actions'] as List? ?? []).isNotEmpty)).toList();
    return ListView(padding:const EdgeInsets.all(16),children:[
     const _AiCommandHero(),
     const SizedBox(height:12),
     const AiWorkspaceVisual(),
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
      if(selectedServiceId!=null) DropdownButtonFormField<String>(
       value:selectedServiceId,
       decoration:InputDecoration(labelText:codexText(context,'نوع التحليل'),border:const OutlineInputBorder()),
       items:availableServices.map((service)=>DropdownMenuItem<String>(value:service['id'],child:Text(codexText(context,service['label']!)))).toList(),
       onChanged:_asking?null:(value){if(value!=null)setState(()=>_selectedServiceId=value);},
      ) else Padding(padding:const EdgeInsets.symmetric(vertical:8),child:Text(codexText(context,'لا توجد خدمات تحليل متاحة حسب صلاحيات حسابك.'))),
      const SizedBox(height:8),
      TextField(controller:_prompt,minLines:2,maxLines:5,maxLength:3000,decoration:InputDecoration(hintText:codexText(context, 'مثال: حلل أسباب تأخر المهام واقترح خطوات عملية...'),border:const OutlineInputBorder())),
      const SizedBox(height:8),
      Align(alignment:AlignmentDirectional.centerEnd,child:FilledButton.icon(onPressed:_asking||selectedServiceId==null?null:_ask,icon:_asking?const SizedBox(width:16,height:16,child:CircularProgressIndicator(strokeWidth:2)):const Icon(Icons.send),label:Text(codexText(context, _asking?'جاري التحليل':'إرسال السؤال')))),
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
     Text(codexText(context, 'سجل الإجراءات: ${d.actions.length}'),style:Theme.of(context).textTheme.bodySmall),
    ]);
   }),
  ));
 }
}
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
