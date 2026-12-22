import 'package:flutter/material.dart';
import '../../../core/widgets/codex_loading_skeleton.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';


class AutomationPage extends ConsumerStatefulWidget {
  const AutomationPage({super.key});
  @override
  ConsumerState<AutomationPage> createState()=>_AutomationPageState();
}
class _AutomationPageState extends ConsumerState<AutomationPage> with SingleTickerProviderStateMixin{
  late final TabController _tabs;
  late Future<_AutomationData> _future;
  static const triggers={
    'clients.created':'إضافة عميل جديد',
    'projects.created':'إنشاء مشروع',
    'tasks.created':'إنشاء مهمة',
    'tasks.completed':'إكمال مهمة',
    'payments.received':'استلام دفعة',
    'contracts.activated':'تفعيل عقد',
  };
  @override
  void initState(){super.initState();_tabs=TabController(length:2,vsync:this);_future=_load();}
  @override
  void dispose(){_tabs.dispose();super.dispose();}
  Future<_AutomationData> _load() async{
    final db=ref.read(supabaseClientProvider);
    if(db==null)throw StateError('Supabase غير متصل');
    final r=await Future.wait([
      db.from('automation_rules').select().order('created_at',ascending:false).limit(200),
      db.from('automation_runs').select().order('started_at',ascending:false).limit(100),
    ]);
    return _AutomationData((r[0] as List).map((e)=>Map<String,dynamic>.from(e)).toList(),(r[1] as List).map((e)=>Map<String,dynamic>.from(e)).toList());
  }
  String _statusLabel(dynamic status)=>switch(status){
    'queued'=>'في الانتظار',
    'running'=>'قيد التنفيذ',
    'succeeded'=>'نجح التنفيذ',
    'failed'=>'فشل التنفيذ',
    'skipped'=>'تم التخطي',
    'awaiting_approval'=>'بانتظار الموافقة',
    _=>'حالة غير معروفة',
  };
  void _refresh()=>setState(()=>_future=_load());
  Future<void> _create() async{
    final db=ref.read(supabaseClientProvider);
    final uid=db?.auth.currentUser?.id;
    if(db==null||uid==null)return;
    final values=await showDialog<Map<String,dynamic>>(context:context,builder:(_)=>const _AutomationRuleDialog());
    if(values==null||!mounted)return;
    try{
      await db.from('automation_rules').insert({...values,'created_by_uid':uid});
      _refresh();
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('تم حفظ قاعدة الأتمتة.')));
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تعذر حفظ القاعدة: $e')));}
  }
  Future<void> _toggle(Map<String,dynamic> rule,bool active) async{
    final db=ref.read(supabaseClientProvider);if(db==null)return;
    try{await db.from('automation_rules').update({'is_active':active,'updated_at':DateTime.now().toUtc().toIso8601String()}).eq('id',rule['id']);_refresh();}
    catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تعذر تحديث القاعدة: $e')));}
  }
  @override
  Widget build(BuildContext context){
    final policy=ref.watch(accessPolicyProvider).valueOrNull;
    final canManage=policy?.allows(CodexPermission.manageAutomation)??false;
    return Directionality(textDirection:Directionality.of(context),child:Scaffold(
      appBar:AppBar(title:const Text('الأتمتة وقواعد التشغيل'),actions:[IconButton(onPressed:_refresh,icon:const Icon(Icons.refresh),tooltip:'تحديث')],bottom:TabBar(controller:_tabs,tabs:const[Tab(text:'القواعد',icon:Icon(Icons.rule_folder_outlined)),Tab(text:'سجل التنفيذ',icon:Icon(Icons.history))])),
      floatingActionButton:canManage?FloatingActionButton.extended(onPressed:_create,icon:const Icon(Icons.add),label:const Text('قاعدة جديدة')):null,
      body:FutureBuilder<_AutomationData>(future:_future,builder:(context,snap){
        if(snap.connectionState==ConnectionState.waiting)return const CodexLoadingSkeleton();
        if(snap.hasError)return Center(child:Text('تعذر تحميل الأتمتة: ${snap.error}'));
        final data=snap.data!;
        return TabBarView(controller:_tabs,children:[
          ListView(padding:const EdgeInsets.all(16),children:[
            _ControlCenterHero(icon: Icons.auto_mode_rounded, eyebrow: 'CODEX WORKFLOW ENGINE', title: 'قواعد الأتمتة', subtitle: 'إدارة الأحداث والإجراءات الآلية المسموح بها داخل CODEX.'),
            const SizedBox(height:10),
            Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              const Text('محرك أتمتة داخلي',style:TextStyle(fontWeight:FontWeight.w900,fontSize:16)),
              const SizedBox(height:6),
              const Text('القواعد النشطة تعمل عند إضافة عميل أو مشروع أو مهمة، وإكمال مهمة، واستلام دفعة، أو تفعيل عقد. الإجراءات المسموحة حاليًا: إنشاء مهمة وإرسال إشعار للمالك أو مستخدم محدد.'),
              const SizedBox(height:8),
              Text('قواعد: ${data.rules.length} • عمليات: ${data.runs.length}',style:Theme.of(context).textTheme.bodySmall),
            ]))),
            if(data.rules.isEmpty)const Padding(padding:EdgeInsets.all(24),child:Center(child:Text('لا توجد قواعد أتمتة بعد.'))),
            for(final rule in data.rules)
              Card(child:SwitchListTile(
                value:rule['is_active']==true,
                onChanged:canManage?(v)=>_toggle(rule,v):null,
                title:Text(rule['name'] as String? ?? 'قاعدة بدون اسم',style:const TextStyle(fontWeight:FontWeight.w800)),
                subtitle:Text('${triggers[rule['trigger_event']]??rule['trigger_event']} • ${(rule['actions'] as List? ?? []).length} إجراء'),
                secondary:const Icon(Icons.bolt_outlined),
              )),
          ]),
          ListView(padding:const EdgeInsets.all(16),children:[
            _ControlCenterHero(icon: Icons.route_rounded, eyebrow: 'AUTOMATION ACTIVITY', title: 'سجل تنفيذ الأتمتة', subtitle: 'تابع العمليات المنتظرة والجارية والناجحة، وراجع الإخفاقات.'),
            const SizedBox(height:10),
            if(data.runs.isEmpty)const Padding(padding:EdgeInsets.all(24),child:Center(child:Text('لا توجد عمليات تنفيذ مسجلة بعد.'))),
            for(final run in data.runs)
              Card(child:ListTile(
                leading:CircleAvatar(child:Icon(switch(run['status']){'succeeded'=>Icons.check_circle_outline,'failed'=>Icons.error_outline,'running'=>Icons.sync,'queued'=>Icons.schedule_outlined,'skipped'=>Icons.remove_circle_outline,'awaiting_approval'=>Icons.pending_outlined,_=>Icons.history})),
                title:Text(_AutomationPageState.triggers[run['trigger_event']] ?? (run['trigger_event'] as String? ?? 'حدث')),
                subtitle:Text('${_statusLabel(run['status'])} • ${run['started_at']}\n${run['error_message']??''}'),
                isThreeLine:true,
              )),
          ]),
        ]);
      }),
    ));
  }
}
class _AutomationData{
  const _AutomationData(this.rules,this.runs);
  final List<Map<String,dynamic>> rules,runs;
}
class _AutomationRuleDialog extends StatefulWidget{
  const _AutomationRuleDialog();
  @override
  State<_AutomationRuleDialog> createState()=>_AutomationRuleDialogState();
}
class _AutomationRuleDialogState extends State<_AutomationRuleDialog>{
  final _name=TextEditingController();
  final _description=TextEditingController();
  final _actionTitle=TextEditingController();
  final _body=TextEditingController();
  String _trigger='clients.created';
  String _action='notify_owner';
  String _priority='medium';
  @override
  void dispose(){_name.dispose();_description.dispose();_actionTitle.dispose();_body.dispose();super.dispose();}
  @override
  Widget build(BuildContext context)=>Directionality(textDirection:Directionality.of(context),child:AlertDialog(
    title:const Text('إنشاء قاعدة أتمتة'),
    content:SizedBox(width: MediaQuery.sizeOf(context).width < 540 ? MediaQuery.sizeOf(context).width * .88 : 460,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
      TextField(controller:_name,decoration:const InputDecoration(labelText:'اسم القاعدة *')),
      const SizedBox(height:8),
      TextField(controller:_description,maxLines:2,decoration:const InputDecoration(labelText:'الوصف')),
      const SizedBox(height:8),
      DropdownButtonFormField<String>(initialValue:_trigger,decoration:const InputDecoration(labelText:'عند حدوث'),items:_AutomationPageState.triggers.entries.map((e)=>DropdownMenuItem(value:e.key,child:Text(e.value))).toList(),onChanged:(v)=>setState(()=>_trigger=v??_trigger)),
      const SizedBox(height:8),
      DropdownButtonFormField<String>(initialValue:_action,decoration:const InputDecoration(labelText:'نفّذ الإجراء'),items:const[
        DropdownMenuItem(value:'notify_owner',child:Text('إشعار المالك')),
        DropdownMenuItem(value:'notify_user',child:Text('إشعار منفذ الحدث')),
        DropdownMenuItem(value:'create_task',child:Text('إنشاء مهمة تلقائيًا')),
      ],onChanged:(v)=>setState(()=>_action=v??_action)),
      const SizedBox(height:8),
      TextField(controller:_actionTitle,decoration:InputDecoration(labelText:_action=='create_task'?'عنوان المهمة *':'عنوان الإشعار')),
      const SizedBox(height:8),
      TextField(controller:_body,maxLines:2,decoration:InputDecoration(labelText:_action=='create_task'?'وصف المهمة':'نص الإشعار')),
      if(_action=='create_task')...[
        const SizedBox(height:8),
        DropdownButtonFormField<String>(initialValue:_priority,decoration:const InputDecoration(labelText:'أولوية المهمة'),items:const[
          DropdownMenuItem(value:'low',child:Text('منخفضة')),
          DropdownMenuItem(value:'medium',child:Text('متوسطة')),
          DropdownMenuItem(value:'high',child:Text('عالية')),
          DropdownMenuItem(value:'urgent',child:Text('عاجلة')),
        ],onChanged:(v)=>setState(()=>_priority=v??_priority)),
      ],
    ]))),
    actions:[
      TextButton(onPressed:()=>Navigator.pop(context),child:const Text('إلغاء')),
      FilledButton(onPressed:(){
        if(_name.text.trim().length<2)return;
        if(_action=='create_task'&&_actionTitle.text.trim().length<2)return;
        final action=<String,dynamic>{'type':_action};
        if(_actionTitle.text.trim().isNotEmpty)action['title']=_actionTitle.text.trim();
        if(_body.text.trim().isNotEmpty)action[_action=='create_task'?'description':'body']=_body.text.trim();
        if(_action=='create_task')action['priority']=_priority;
        Navigator.pop(context,{
          'name':_name.text.trim(),'description':_description.text.trim().isEmpty?null:_description.text.trim(),
          'trigger_event':_trigger,'conditions':<String,dynamic>{},'actions':[action],'is_active':false,
        });
      },child:const Text('حفظ كمتوقفة')),
    ],
  ));
}


class _ControlCenterHero extends StatelessWidget {
  const _ControlCenterHero({required this.icon, required this.eyebrow, required this.title, required this.subtitle});
  final IconData icon;
  final String eyebrow;
  final String title;
  final String subtitle;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(24),
      gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF2563EB), Color(0xFF173B86), Color(0xFF080A0F)]),
      boxShadow: [BoxShadow(color: const Color(0xFF2563EB).withOpacity(.14), blurRadius: 22, offset: const Offset(0, 9))],
    ),
    child: Row(children: [
      Container(width: 48, height: 48, decoration: BoxDecoration(color: Colors.white.withOpacity(.14), borderRadius: BorderRadius.circular(15), border: Border.all(color: Colors.white.withOpacity(.18))), child: Icon(icon, color: Colors.white, size: 25)),
      const SizedBox(width: 13),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(eyebrow, style: const TextStyle(color: Color(0xFFDCE8FF), fontSize: 9, letterSpacing: 1.3, fontWeight: FontWeight.w900)),
        const SizedBox(height: 4),
        Text(title, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
        const SizedBox(height: 4),
        Text(subtitle, style: const TextStyle(color: Color(0xFFDCE8FF), fontSize: 10, height: 1.4)),
      ])),
      const SizedBox(width: 6),
      const Icon(Icons.auto_awesome_rounded, color: Color(0xFFBBD0FF), size: 22),
    ]),
  );
}
