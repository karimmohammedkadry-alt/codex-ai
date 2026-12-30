import 'package:flutter/material.dart';
import '../../../core/widgets/codex_loading_skeleton.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import '../../../core/widgets/codex_page_header.dart';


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
      db.from('automation_rules').select('id,name,description,trigger_event,actions,is_active,created_at').order('created_at',ascending:false).limit(200),
      db.from('automation_runs').select('id,trigger_event,status,attempt_count,started_at,completed_at,next_attempt_at,error_message').order('started_at',ascending:false).limit(100),
    ]);
    return _AutomationData((r[0] as List).map((e)=>Map<String,dynamic>.from(e)).toList(),(r[1] as List).map((e)=>Map<String,dynamic>.from(e)).toList());
  }
  void _refresh()=>setState(()=>_future=_load());
  String _runStatusLabel(dynamic status)=>switch(status){
    'queued'=>'في قائمة الانتظار',
    'running'=>'قيد التنفيذ',
    'succeeded'=>'اكتمل بنجاح',
    'failed'=>'فشل نهائي',
    _=>'حالة غير معروفة',
  };
  String _formatRunTime(dynamic value){
    if(value==null)return '—';
    final parsed=DateTime.tryParse(value.toString());
    if(parsed==null)return '—';
    final local=parsed.toLocal();
    final date='${local.year}-${local.month.toString().padLeft(2,'0')}-${local.day.toString().padLeft(2,'0')}';
    final time='${local.hour.toString().padLeft(2,'0')}:${local.minute.toString().padLeft(2,'0')}';
    return '$date $time';
  }
  String _runSubtitle(Map<String,dynamic> run){
    final parts=<String>[
      'الحالة: ${_runStatusLabel(run['status'])}',
      'المحاولات: ${run['attempt_count']??0} من 5',
      'بدأت: ${_formatRunTime(run['started_at'])}',
    ];
    if(run['completed_at']!=null)parts.add('انتهت: ${_formatRunTime(run['completed_at'])}');
    if(run['status']=='queued'&&run['next_attempt_at']!=null){
      parts.add('إعادة المحاولة: ${_formatRunTime(run['next_attempt_at'])}');
    }
    final error=run['error_message'];
    if(error!=null&&error.toString().trim().isNotEmpty)parts.add('الخطأ: ${error.toString()}');
    return parts.join(' • ');
  }
  Future<void> _create() async{
    final db=ref.read(supabaseClientProvider);
    final uid=db?.auth.currentUser?.id;
    if(db==null||uid==null)return;
    final policy = ref.read(accessPolicyProvider).valueOrNull;
    final values=await showDialog<Map<String,dynamic>>(
      context:context,
      builder:(_)=>_AutomationRuleDialog(
        allowCreateTask: policy?.role == CodexRole.owner,
      ),
    );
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
  Future<void> _editRule(Map<String,dynamic> rule) async{
    final db=ref.read(supabaseClientProvider);if(db==null)return;
    final values=await showDialog<Map<String,dynamic>>(
      context:context,
      builder:(_)=>_EditAutomationRuleDialog(rule:rule),
    );
    if(values==null||!mounted)return;
    try{
      await db.from('automation_rules').update({
        'name':values['name'],
        'description':values['description'],
        'updated_at':DateTime.now().toUtc().toIso8601String(),
      }).eq('id',rule['id']);
      _refresh();
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content:Text('تم تحديث بيانات القاعدة مع الحفاظ على إجراءاتها وشروطها.')),
      );
    }catch(e){
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content:Text('تعذر تعديل القاعدة: $e')),
      );
    }
  }
  @override
  Widget build(BuildContext context){
    final policy=ref.watch(accessPolicyProvider).valueOrNull;
    final canManage=policy?.allows(CodexPermission.manageAutomation)??false;
    return Directionality(textDirection:TextDirection.rtl,child:Scaffold(
      appBar:AppBar(title:const Text('الأتمتة وقواعد التشغيل'),actions:[IconButton(onPressed:_refresh,icon:const Icon(Icons.refresh),tooltip:'تحديث')],bottom:TabBar(controller:_tabs,tabs:const[Tab(text:'القواعد',icon:Icon(Icons.rule_folder_outlined)),Tab(text:'سجل التنفيذ',icon:Icon(Icons.history))])),
      floatingActionButton:canManage?FloatingActionButton.extended(onPressed:_create,icon:const Icon(Icons.add),label:const Text('قاعدة جديدة')):null,
      body:FutureBuilder<_AutomationData>(future:_future,builder:(context,snap){
        if(snap.connectionState==ConnectionState.waiting)return const CodexLoadingSkeleton();
        if(snap.hasError)return Center(child:Text('تعذر تحميل الأتمتة: ${snap.error}'));
        final data=snap.data!;
        return TabBarView(controller:_tabs,children:[
          ListView(padding:const EdgeInsets.all(16),children:[
            const CodexPageHeader(
              icon: Icons.auto_mode_outlined,
              title: 'قواعد الأتمتة',
              subtitle: 'إدارة الأحداث والإجراءات الآلية المسموح بها داخل CODEX.',
            ),
            const SizedBox(height:10),
            Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              const Text('محرك أتمتة داخلي',style:TextStyle(fontWeight:FontWeight.w900,fontSize:16)),
              const SizedBox(height:6),
              const Text('القواعد النشطة بتتعامل مع العملاء والمشروعات والمهام والعقود. الأحداث المالية خارج نطاق التطوير الحالي.'),
              const SizedBox(height:8),
              Text('قواعد: ${data.rules.length} • عمليات: ${data.runs.length}',style:Theme.of(context).textTheme.bodySmall),
            ]))),
            if(data.rules.isEmpty)const Padding(padding:EdgeInsets.all(24),child:Center(child:Text('لا توجد قواعد أتمتة بعد.'))),
            for(final rule in data.rules)
              Card(child:ListTile(
                leading:const Icon(Icons.bolt_outlined),
                title:Text(rule['name'] as String? ?? 'قاعدة بدون اسم',style:const TextStyle(fontWeight:FontWeight.w800)),
                subtitle:Text('${triggers[rule['trigger_event']]??(rule['trigger_event']=='payments.received'?'حدث مالي — خارج النطاق':rule['trigger_event'])} • ${(rule['actions'] as List? ?? []).length} إجراء'),
                trailing:Wrap(
                  spacing:0,
                  crossAxisAlignment:WrapCrossAlignment.center,
                  children:[
                    IconButton(
                      tooltip:'تعديل بيانات القاعدة',
                      onPressed:canManage&&rule['trigger_event']!='payments.received'?()=>_editRule(rule):null,
                      icon:const Icon(Icons.edit_outlined),
                    ),
                    Switch(
                      value:rule['is_active']==true,
                      onChanged:canManage&&rule['trigger_event']!='payments.received'?(v)=>_toggle(rule,v):null,
                    ),
                  ],
                ),
              )),
          ]),
          ListView(padding:const EdgeInsets.all(16),children:[
            const CodexPageHeader(
              icon: Icons.history_rounded,
              title: 'سجل تنفيذ الأتمتة',
              subtitle: 'راجع نتائج التشغيل والأخطاء والمحاولات القادمة بعد الفشل.',
            ),
            const SizedBox(height:10),
            if(data.runs.isEmpty)const Padding(padding:EdgeInsets.all(24),child:Center(child:Text('لا توجد عمليات تنفيذ مسجلة بعد.'))),
            for(final run in data.runs)
              Card(child:ListTile(
                leading:CircleAvatar(child:Icon(switch(run['status']){'succeeded'=>Icons.check,'failed'=>Icons.error_outline,'running'=>Icons.sync,_=>Icons.history})),
                title:Text(_AutomationPageState.triggers[run['trigger_event']] ?? (run['trigger_event'] as String? ?? 'حدث')),
                subtitle:Text(_runSubtitle(run)),
                isThreeLine:true,
              )),
          ]),
        ]);
      }),
    ));
  }
}
class _EditAutomationRuleDialog extends StatefulWidget{
  const _EditAutomationRuleDialog({required this.rule});
  final Map<String,dynamic> rule;
  @override
  State<_EditAutomationRuleDialog> createState()=>_EditAutomationRuleDialogState();
}
class _EditAutomationRuleDialogState extends State<_EditAutomationRuleDialog>{
  late final TextEditingController _name;
  late final TextEditingController _description;
  @override
  void initState(){
    super.initState();
    _name=TextEditingController(text:widget.rule['name'] as String? ?? '');
    _description=TextEditingController(text:widget.rule['description'] as String? ?? '');
  }
  @override
  void dispose(){_name.dispose();_description.dispose();super.dispose();}
  @override
  Widget build(BuildContext context)=>Directionality(
    textDirection:TextDirection.rtl,
    child:AlertDialog(
      title:const Text('تعديل بيانات القاعدة'),
      content:SizedBox(
        width:420,
        child:Column(
          mainAxisSize:MainAxisSize.min,
          children:[
            TextField(controller:_name,onChanged:(_)=>setState(()=>{}),decoration:const InputDecoration(labelText:'اسم القاعدة *')),
            const SizedBox(height:10),
            TextField(controller:_description,maxLines:3,decoration:const InputDecoration(labelText:'الوصف')),
            const SizedBox(height:10),
            InputDecorator(
              decoration:const InputDecoration(labelText:'حدث التشغيل',border:OutlineInputBorder()),
              child:Text(
                _AutomationPageState.triggers[widget.rule['trigger_event']] ??
                    (widget.rule['trigger_event'] as String? ?? 'حدث غير معروف'),
              ),
            ),
            const SizedBox(height:8),
            const Text(
              'تقدر تعدل الاسم والوصف فقط هنا؛ الحدث والإجراءات والشروط بتفضل زي ما هي لتجنب تغيير سلوك القاعدة بالخطأ.',
              style:TextStyle(fontSize:12),
            ),
          ],
        ),
      ),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(context),child:const Text('إلغاء')),
        FilledButton(
          onPressed:_name.text.trim().length<2?null:()=>Navigator.pop(context,{
            'name':_name.text.trim(),
            'description':_description.text.trim().isEmpty?null:_description.text.trim(),
          }),
          child:const Text('حفظ التعديلات'),
        ),
      ],
    ),
  );
}

class _AutomationData{
  const _AutomationData(this.rules,this.runs);
  final List<Map<String,dynamic>> rules,runs;
}
class _AutomationRuleDialog extends StatefulWidget{
  const _AutomationRuleDialog({required this.allowCreateTask});
  final bool allowCreateTask;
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
  Widget build(BuildContext context)=>Directionality(textDirection:TextDirection.rtl,child:AlertDialog(
    title:const Text('إنشاء قاعدة أتمتة'),
    content:SizedBox(width:460,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
      TextField(controller:_name,decoration:const InputDecoration(labelText:'اسم القاعدة *')),
      const SizedBox(height:8),
      TextField(controller:_description,maxLines:2,decoration:const InputDecoration(labelText:'الوصف')),
      const SizedBox(height:8),
      DropdownButtonFormField<String>(initialValue:_trigger,decoration:const InputDecoration(labelText:'عند حدوث'),items:_AutomationPageState.triggers.entries.map((e)=>DropdownMenuItem(value:e.key,child:Text(e.value))).toList(),onChanged:(v)=>setState(()=>_trigger=v??_trigger)),
      const SizedBox(height:8),
      DropdownButtonFormField<String>(initialValue:_action,decoration:const InputDecoration(labelText:'نفّذ الإجراء'),items:[
        const DropdownMenuItem(value:'notify_owner',child:Text('إشعار المالك')),
        const DropdownMenuItem(value:'notify_user',child:Text('إشعار منفذ الحدث')),
        if(widget.allowCreateTask)
          const DropdownMenuItem(value:'create_task',child:Text('إنشاء مهمة تلقائيًا')),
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
