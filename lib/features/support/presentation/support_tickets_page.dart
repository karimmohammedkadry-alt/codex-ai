import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/localization/codex_localization.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';

class SupportTicketsPage extends ConsumerStatefulWidget {
  const SupportTicketsPage({super.key});
  @override
  ConsumerState<SupportTicketsPage> createState() => _SupportTicketsPageState();
}

class _SupportTicketsPageState extends ConsumerState<SupportTicketsPage> {
  late Future<List<Map<String, dynamic>>> _future;
  String _status = 'all';
  String _priority = 'all';
  static const statuses = {'open':'مفتوحة','in_progress':'قيد التنفيذ','waiting_client':'بانتظار العميل','resolved':'تم الحل','closed':'مغلقة'};
  static const priorities = {'low':'منخفضة','medium':'متوسطة','high':'عالية','urgent':'عاجلة'};
  static const categories = {'general':'عام','technical':'تقني','bug':'مشكلة تقنية','billing':'الفواتير','feature':'طلب تطوير'};

  @override
  void initState() { super.initState(); _future = _load(); }

  Future<List<Map<String,dynamic>>> _load() async {
    final db = ref.read(supabaseClientProvider);
    if (db == null) throw StateError('Supabase unavailable');
    final rows = await db.from('support_tickets')
      .select('id,ticket_number,title,description,category,priority,status,assigned_to_uid,created_by_uid,resolution_note,created_at,updated_at')
      .order('updated_at', ascending: false).limit(200);
    return rows.map((e) => Map<String,dynamic>.from(e)).toList();
  }

  void _refresh() { if (mounted) setState(() => _future = _load()); }
  void _toast(String message) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context,message)))); }

  Future<void> _create() async {
    final policy = ref.read(accessPolicyProvider).valueOrNull;
    if (!(policy?.allows(CodexPermission.createTickets) ?? false)) { _toast('مش مسموح لحسابك بفتح تذكرة.'); return; }
    final values = await showDialog<Map<String,dynamic>>(context: context, builder: (_) => const _NewTicketDialog());
    if (values == null || !mounted) return;
    final db = ref.read(supabaseClientProvider);
    final uid = db?.auth.currentUser?.id;
    if (db == null || uid == null) return;
    try {
      await db.from('support_tickets').insert({...values,'created_by_uid':uid});
      _refresh(); _toast('تم فتح تذكرة الدعم.');
    } catch (_) { _toast('تعذر فتح التذكرة. راجع البيانات والصلاحيات.'); }
  }

  Future<void> _setStatus(Map<String,dynamic> ticket, String status) async {
    final policy = ref.read(accessPolicyProvider).valueOrNull;
    final uid = ref.read(supabaseClientProvider)?.auth.currentUser?.id;
    final canManage = policy?.allows(CodexPermission.manageTickets) ?? false;
    if (!canManage && ticket['assigned_to_uid']?.toString() != uid) { _toast('تغيير الحالة متاح للمسؤول أو الموظف المعيّن فقط.'); return; }
    final db = ref.read(supabaseClientProvider);
    if (db == null) return;
    try {
      final resolved = status == 'resolved' || status == 'closed';
      final result = await db.from('support_tickets').update({
        'status':status,
        'resolved_at':resolved ? DateTime.now().toUtc().toIso8601String() : null,
      }).eq('id',ticket['id']).select('id').maybeSingle();
      if (result == null) throw StateError('No row updated');
      _refresh();
    } catch (_) { _toast('تعذر تحديث حالة التذكرة أو لا تملك الصلاحية.'); }
  }

  @override
  Widget build(BuildContext context) {
    final policy = ref.watch(accessPolicyProvider).valueOrNull;
    final canCreate = policy?.allows(CodexPermission.createTickets) ?? false;
    final canManage = policy?.allows(CodexPermission.manageTickets) ?? false;
    final uid = ref.watch(supabaseClientProvider)?.auth.currentUser?.id;
    return Directionality(
      textDirection: Directionality.of(context),
      child: Scaffold(
        appBar: AppBar(title: Text(codexText(context,'تذاكر الدعم')), actions:[IconButton(onPressed:_refresh,icon:const Icon(Icons.refresh),tooltip:codexText(context,'تحديث'))]),
        floatingActionButton: canCreate ? FloatingActionButton.extended(onPressed:_create,icon:const Icon(Icons.add),label:Text(codexText(context,'تذكرة جديدة'))) : null,
        body: FutureBuilder<List<Map<String,dynamic>>>(
          future:_future,
          builder:(context,snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) return const Center(child:CircularProgressIndicator());
            if (snapshot.hasError) return Center(child:Column(mainAxisSize:MainAxisSize.min,children:[const Icon(Icons.support_agent_outlined,size:44),Text(codexText(context,'تعذر تحميل تذاكر الدعم')),TextButton(onPressed:_refresh,child:Text(codexText(context,'إعادة المحاولة')))]));
            final all = snapshot.data ?? const <Map<String,dynamic>>[];
            final filtered = all.where((t)=>(_status=='all'||t['status']==_status)&&(_priority=='all'||t['priority']==_priority)).toList();
            final open = all.where((t)=>t['status']=='open'||t['status']=='in_progress').length;
            final urgent = all.where((t)=>t['priority']=='urgent'&&t['status']!='closed').length;
            return ListView(padding:const EdgeInsets.fromLTRB(16,12,16,96),children:[
              Container(padding:const EdgeInsets.all(20),decoration:BoxDecoration(color:Theme.of(context).colorScheme.primary,borderRadius:BorderRadius.circular(20)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                const Icon(Icons.support_agent_rounded,color:Colors.white,size:30),
                const SizedBox(height:8),
                Text(codexText(context,'إدارة طلبات الدعم'),style:Theme.of(context).textTheme.titleLarge?.copyWith(color:Colors.white,fontWeight:FontWeight.w900)),
                const SizedBox(height:12),
                Wrap(spacing:18,children:[_Metric(label:'إجمالي التذاكر',value:all.length),_Metric(label:'قيد العمل',value:open),_Metric(label:'عاجلة',value:urgent)]),
              ])),
              const SizedBox(height:14),
              Wrap(spacing:10,runSpacing:8,children:[
                SizedBox(width:190,child:DropdownButtonFormField<String>(value:_status,decoration:InputDecoration(labelText:codexText(context,'الحالة')),items:[const DropdownMenuItem(value:'all',child:Text('كل الحالات')),...statuses.entries.map((e)=>DropdownMenuItem(value:e.key,child:Text(codexText(context,e.value))))],onChanged:(v)=>setState(()=>_status=v??'all'))),
                SizedBox(width:190,child:DropdownButtonFormField<String>(value:_priority,decoration:InputDecoration(labelText:codexText(context,'الأولوية')),items:[const DropdownMenuItem(value:'all',child:Text('كل الأولويات')),...priorities.entries.map((e)=>DropdownMenuItem(value:e.key,child:Text(codexText(context,e.value))))],onChanged:(v)=>setState(()=>_priority=v??'all'))),
              ]),
              const SizedBox(height:12),
              if(filtered.isEmpty) Padding(padding:const EdgeInsets.all(32),child:Center(child:Text(codexText(context,'لا توجد تذاكر مطابقة للفلاتر.')))),
              for(final ticket in filtered) Card(margin:const EdgeInsets.only(bottom:10),child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                Row(children:[Expanded(child:Text('#${ticket['ticket_number']} • ${ticket['title']}',style:const TextStyle(fontWeight:FontWeight.w900),maxLines:2,overflow:TextOverflow.ellipsis)),Chip(label:Text(codexText(context,priorities[ticket['priority']]??'متوسطة')))]),
                const SizedBox(height:6),
                Text(ticket['description']?.toString()??'',maxLines:3,overflow:TextOverflow.ellipsis),
                const SizedBox(height:8),
                Wrap(spacing:8,children:[
                  Chip(label:Text(codexText(context,statuses[ticket['status']]??'مفتوحة'))),
                  Chip(label:Text(codexText(context,categories[ticket['category']]??'عام'))),
                  if(ticket['assigned_to_uid']!=null) Chip(avatar:const Icon(Icons.person_outline,size:16),label:Text(codexText(context,'تم التعيين'))),
                ]),
                if(canManage||ticket['assigned_to_uid']?.toString()==uid) Align(alignment:AlignmentDirectional.centerEnd,child:DropdownButton<String>(value:ticket['status'] as String,items:statuses.entries.map((e)=>DropdownMenuItem(value:e.key,child:Text(codexText(context,e.value)))).toList(),onChanged:(v){if(v!=null&&v!=ticket['status'])_setStatus(ticket,v);})),
                if((ticket['resolution_note'] as String? ?? '').trim().isNotEmpty) Text('${codexText(context,'ملاحظة الحل')}: ${ticket['resolution_note']}'),
              ]))),
            ]);
          },
        ),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label,required this.value});
  final String label; final int value;
  @override Widget build(BuildContext context)=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(codexText(context,label),style:const TextStyle(color:Colors.white70,fontSize:11)),Text('$value',style:const TextStyle(color:Colors.white,fontSize:19,fontWeight:FontWeight.w900))]);
}

class _NewTicketDialog extends StatefulWidget {
  const _NewTicketDialog();
  @override State<_NewTicketDialog> createState()=>_NewTicketDialogState();
}
class _NewTicketDialogState extends State<_NewTicketDialog> {
  final _title=TextEditingController(); final _description=TextEditingController();
  String _category='general'; String _priority='medium';
  @override void dispose(){_title.dispose();_description.dispose();super.dispose();}
  @override Widget build(BuildContext context)=>AlertDialog(
    title:Text(codexText(context,'فتح تذكرة دعم')),
    content:SizedBox(width:460,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
      TextField(controller:_title,maxLength:180,decoration:InputDecoration(labelText:codexText(context,'عنوان المشكلة *'))),
      const SizedBox(height:8),
      TextField(controller:_description,maxLines:4,decoration:InputDecoration(labelText:codexText(context,'وصف المشكلة *'))),
      const SizedBox(height:8),
      DropdownButtonFormField<String>(value:_category,decoration:InputDecoration(labelText:codexText(context,'التصنيف')),items:_SupportTicketsPageState.categories.entries.map((e)=>DropdownMenuItem(value:e.key,child:Text(codexText(context,e.value)))).toList(),onChanged:(v)=>setState(()=>_category=v??_category)),
      const SizedBox(height:8),
      DropdownButtonFormField<String>(value:_priority,decoration:InputDecoration(labelText:codexText(context,'الأولوية')),items:_SupportTicketsPageState.priorities.entries.map((e)=>DropdownMenuItem(value:e.key,child:Text(codexText(context,e.value)))).toList(),onChanged:(v)=>setState(()=>_priority=v??_priority)),
    ]))),
    actions:[TextButton(onPressed:()=>Navigator.pop(context),child:Text(codexText(context,'إلغاء'))),FilledButton(onPressed:(){
      final title=_title.text.trim(), description=_description.text.trim();
      if(title.length<3||description.length<5)return;
      Navigator.pop(context,{'title':title,'description':description,'category':_category,'priority':_priority});
    },child:Text(codexText(context,'إنشاء التذكرة')))],
  );
}
