import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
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
    const pageSize = 500;
    final output = <Map<String, dynamic>>[];
    for (var offset = 0;; offset += pageSize) {
      final rows = await db.from('support_tickets')
        .select('id,ticket_number,title,description,category,priority,status,assigned_to_uid,created_by_uid,client_id,project_id,resolution_note,created_at,updated_at')
        .order('updated_at', ascending: false)
        .order('id', ascending: true)
        .range(offset, offset + pageSize - 1);
      output.addAll(rows.map((row) => Map<String, dynamic>.from(row)));
      if (rows.length < pageSize) break;
    }
    return output;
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

  List<MapEntry<String, String>> _statusOptions(
    Map<String, dynamic> ticket,
    bool canManage,
  ) {
    if (canManage) return statuses.entries.toList(growable: false);
    final current = ticket['status']?.toString() ?? 'open';
    final allowed = <String>{current};
    if (current != 'resolved' && current != 'closed') {
      allowed.addAll({'in_progress', 'waiting_client', 'resolved'});
    }
    return statuses.entries
        .where((entry) => allowed.contains(entry.key))
        .toList(growable: false);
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

  Future<void> _editRelations(Map<String,dynamic> ticket) async {
    final policy = ref.read(accessPolicyProvider).valueOrNull;
    if (!(policy?.allows(CodexPermission.manageTickets) ?? false)) {
      _toast('تعديل التعيين والارتباطات متاح لمسؤول التذاكر فقط.');
      return;
    }
    final db = ref.read(supabaseClientProvider);
    if (db == null) return;
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) => _TicketRelationsDialog(ticket: ticket, db: db),
    );
    if (changed == true) _refresh();
  }

  Future<void> _openDetails(Map<String,dynamic> ticket) async {
    final db = ref.read(supabaseClientProvider);
    if (db == null) return;
    await showDialog<void>(
      context: context,
      builder: (_) => _TicketDetailsDialog(ticket: ticket, db: db),
    );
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
                if (canManage) Align(alignment:AlignmentDirectional.centerStart,child:TextButton.icon(
                  onPressed:()=>_editRelations(ticket),
                  icon:const Icon(Icons.tune_rounded,size:18),
                  label:Text(codexText(context,'التعيين وربط العميل والمشروع')),
                )),
                Align(alignment:AlignmentDirectional.centerStart,child:TextButton.icon(
                  onPressed:()=>_openDetails(ticket),
                  icon:const Icon(Icons.forum_outlined,size:18),
                  label:Text(codexText(context,'التفاصيل والتعليقات')),
                )),
                Wrap(spacing:8,children:[
                  Chip(label:Text(codexText(context,statuses[ticket['status']]??'مفتوحة'))),
                  Chip(label:Text(codexText(context,categories[ticket['category']]??'عام'))),
                  if(ticket['assigned_to_uid']!=null) Chip(avatar:const Icon(Icons.person_outline,size:16),label:Text(codexText(context,'تم التعيين'))),
                ]),
                if(canManage||ticket['assigned_to_uid']?.toString()==uid) Align(alignment:AlignmentDirectional.centerEnd,child:DropdownButton<String>(value:ticket['status'] as String,items:_statusOptions(ticket,canManage).map((e)=>DropdownMenuItem(value:e.key,child:Text(codexText(context,e.value)))).toList(),onChanged:(v){if(v!=null&&v!=ticket['status'])_setStatus(ticket,v);})),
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

class _TicketDetailsDialog extends StatefulWidget {
  const _TicketDetailsDialog({required this.ticket, required this.db});
  final Map<String,dynamic> ticket;
  final SupabaseClient db;

  @override
  State<_TicketDetailsDialog> createState() => _TicketDetailsDialogState();
}

class _TicketDetailsDialogState extends State<_TicketDetailsDialog> {
  final _comment = TextEditingController();
  late Future<List<Map<String,dynamic>>> _comments;
  late Future<List<Map<String,dynamic>>> _events;
  bool _saving = false;

  String get _ticketId => widget.ticket['id'].toString();

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  void _reload() {
    _comments = _loadComments();
    _events = _loadEvents();
  }

  Future<List<Map<String, dynamic>>> _loadTicketHistory({
    required String table,
    required String columns,
  }) async {
    const pageSize = 500;
    final output = <Map<String, dynamic>>[];
    for (var offset = 0;; offset += pageSize) {
      final rows = await widget.db.from(table)
          .select(columns)
          .eq('ticket_id', _ticketId)
          .order('created_at', ascending: false)
          .order('id', ascending: false)
          .range(offset, offset + pageSize - 1);
      output.addAll(rows.map((row) => Map<String, dynamic>.from(row)));
      if (rows.length < pageSize) break;
    }
    return output;
  }

  Future<List<Map<String,dynamic>>> _loadComments() => _loadTicketHistory(
    table: 'support_ticket_comments',
    columns: 'id,body,author_uid,created_at',
  );

  Future<List<Map<String,dynamic>>> _loadEvents() => _loadTicketHistory(
    table: 'support_ticket_events',
    columns: 'id,event_type,payload,actor_uid,created_at',
  );

  Future<void> _sendComment() async {
    final body = _comment.text.trim();
    final uid = widget.db.auth.currentUser?.id;
    if (body.isEmpty || uid == null || _saving) return;
    setState(() => _saving = true);
    try {
      await widget.db.from('support_ticket_comments').insert({
        'ticket_id': _ticketId,
        'author_uid': uid,
        'body': body,
      });
      if (!mounted) return;
      _comment.clear();
      setState(_reload);
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(codexText(context,'تعذر إرسال التعليق. راجع صلاحيات التذكرة وحاول مرة أخرى.'))),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _dateLabel(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (date == null) return '';
    return '${date.day}/${date.month}/${date.year} • ${date.hour.toString().padLeft(2,'0')}:${date.minute.toString().padLeft(2,'0')}';
  }

  @override
  Widget build(BuildContext context) {
    final ticket = widget.ticket;
    return AlertDialog(
      title: Text('#${ticket['ticket_number']} • ${ticket['title']}'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(ticket['description']?.toString() ?? ''),
              const SizedBox(height: 18),
              Text(codexText(context,'سجل التحديثات'),style:const TextStyle(fontWeight:FontWeight.w900)),
              const SizedBox(height: 8),
              FutureBuilder<List<Map<String,dynamic>>>(
                future: _events,
                builder: (context,snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) return const LinearProgressIndicator();
                  if (snapshot.hasError) return Text(codexText(context,'تعذر تحميل سجل التحديثات.'));
                  final rows = snapshot.data ?? const <Map<String,dynamic>>[];
                  if (rows.isEmpty) return Text(codexText(context,'لا توجد تحديثات مسجلة بعد.'));
                  return Column(children: rows.map((event) {
                    final payload = event['payload'];
                    final summary = payload is Map ? payload.toString() : '';
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.history_rounded),
                      title: Text(codexText(context,event['event_type']?.toString() ?? 'تحديث')),
                      subtitle: Text('${_dateLabel(event['created_at'])}${summary.isEmpty ? '' : '\n$summary'}'),
                    );
                  }).toList());
                },
              ),
              const Divider(height: 28),
              Text(codexText(context,'التعليقات'),style:const TextStyle(fontWeight:FontWeight.w900)),
              const SizedBox(height: 8),
              FutureBuilder<List<Map<String,dynamic>>>(
                future: _comments,
                builder: (context,snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) return const LinearProgressIndicator();
                  if (snapshot.hasError) return Text(codexText(context,'تعذر تحميل التعليقات.'));
                  final rows = snapshot.data ?? const <Map<String,dynamic>>[];
                  if (rows.isEmpty) return Text(codexText(context,'لسه مفيش تعليقات على التذكرة.'));
                  return Column(children: rows.map((comment) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const CircleAvatar(child:Icon(Icons.person_outline,size:18)),
                    title: Text(comment['body']?.toString() ?? ''),
                    subtitle: Text(_dateLabel(comment['created_at'])),
                  )).toList());
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _comment,
                minLines: 2,
                maxLines: 4,
                maxLength: 4000,
                decoration: InputDecoration(
                  labelText: codexText(context,'اكتب تعليق أو تحديث'),
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed:()=>Navigator.pop(context),child:Text(codexText(context,'إغلاق'))),
        FilledButton.icon(
          onPressed:_saving ? null : _sendComment,
          icon:_saving ? const SizedBox(width:16,height:16,child:CircularProgressIndicator(strokeWidth:2)) : const Icon(Icons.send_rounded),
          label:Text(codexText(context,'إرسال التعليق')),
        ),
      ],
    );
  }
}

class _TicketRelationsDialog extends StatefulWidget {
  const _TicketRelationsDialog({required this.ticket, required this.db});
  final Map<String,dynamic> ticket;
  final SupabaseClient db;

  @override
  State<_TicketRelationsDialog> createState() => _TicketRelationsDialogState();
}

class _TicketRelationsDialogState extends State<_TicketRelationsDialog> {
  late Future<_TicketRelationOptions> _options;
  String? _assignee;
  String? _client;
  String? _project;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _assignee = widget.ticket['assigned_to_uid']?.toString();
    _client = widget.ticket['client_id']?.toString();
    _project = widget.ticket['project_id']?.toString();
    _options = _loadOptions();
  }

  Future<_TicketRelationOptions> _loadOptions() async {
    List<Map<String,dynamic>> rows(dynamic value) =>
        (value as List).map((e) => Map<String,dynamic>.from(e as Map)).toList();

    // Assignee lookup is permission-gated by the dedicated RPC.
    final assignees = rows(await widget.db.rpc('list_support_ticket_assignees'));

    // Client/project visibility is independently governed by their existing
    // RLS policies. A missing permission must not block staff assignment.
    Future<List<Map<String,dynamic>>> safeRows(Future<dynamic> request) async {
      try {
        return rows(await request);
      } catch (_) {
        return <Map<String,dynamic>>[];
      }
    }

    final results = await Future.wait<List<Map<String,dynamic>>>([
      safeRows(widget.db.from('clients').select('id,full_name,company_name')
          .eq('is_archived', false).order('full_name').limit(300)),
      safeRows(widget.db.from('projects').select('id,name').order('name').limit(300)),
    ]);
    return _TicketRelationOptions(
      assignees: assignees,
      clients: results[0],
      projects: results[1],
    );
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final result = await widget.db.from('support_tickets').update({
        'assigned_to_uid': _assignee,
        'client_id': _client,
        'project_id': _project,
      }).eq('id', widget.ticket['id']).select('id').maybeSingle();
      if (result == null) throw StateError('No ticket row updated');
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(codexText(context,'تعذر حفظ التعيين أو الربط. تأكد من صلاحية الوصول للموظف والعميل والمشروع.'))),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(codexText(context,'تعيين وربط التذكرة')),
    content: SizedBox(
      width: 520,
      child: FutureBuilder<_TicketRelationOptions>(
        future: _options,
        builder: (context,snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const SizedBox(height:120,child:Center(child:CircularProgressIndicator()));
          }
          if (snapshot.hasError || !snapshot.hasData) {
            return Text(codexText(context,'تعذر تحميل قوائم الموظفين والعملاء والمشاريع. راجع الصلاحيات وحاول مرة أخرى.'));
          }
          final data = snapshot.data!;
          final assignees = [...data.assignees];
          if (_assignee != null && !assignees.any((e)=>e['firebase_uid']?.toString()==_assignee)) {
            assignees.add({'firebase_uid':_assignee,'full_name':'الموظف المعيّن حاليًا'});
          }
          final clients = [...data.clients];
          if (_client != null && !clients.any((e)=>e['id']?.toString()==_client)) {
            clients.add({'id':_client,'full_name':'العميل المرتبط حاليًا','company_name':null});
          }
          final projects = [...data.projects];
          if (_project != null && !projects.any((e)=>e['id']?.toString()==_project)) {
            projects.add({'id':_project,'name':'المشروع المرتبط حاليًا'});
          }
          return SingleChildScrollView(
            child: Column(mainAxisSize:MainAxisSize.min,children:[
              DropdownButtonFormField<String?>(
                value:_assignee,
                isExpanded:true,
                decoration:InputDecoration(labelText:codexText(context,'الموظف المسؤول')),
                items:[
                  DropdownMenuItem<String?>(value:null,child:Text(codexText(context,'بدون تعيين'))),
                  ...assignees.map((e)=>DropdownMenuItem<String?>(
                    value:e['firebase_uid'].toString(),
                    child:Text(e['full_name']?.toString() ?? e['firebase_uid'].toString(),overflow:TextOverflow.ellipsis),
                  )),
                ],
                onChanged:(v)=>setState(()=>_assignee=v),
              ),
              const SizedBox(height:14),
              DropdownButtonFormField<String?>(
                value:_client,
                isExpanded:true,
                decoration:InputDecoration(labelText:codexText(context,'العميل المرتبط')),
                items:[
                  DropdownMenuItem<String?>(value:null,child:Text(codexText(context,'بدون عميل'))),
                  ...clients.map((e)=>DropdownMenuItem<String?>(
                    value:e['id'].toString(),
                    child:Text((e['company_name']?.toString().trim().isNotEmpty==true)
                      ? '${e['company_name']} • ${e['full_name']}'
                      : e['full_name']?.toString() ?? e['id'].toString(),overflow:TextOverflow.ellipsis),
                  )),
                ],
                onChanged:(v)=>setState(()=>_client=v),
              ),
              const SizedBox(height:14),
              DropdownButtonFormField<String?>(
                value:_project,
                isExpanded:true,
                decoration:InputDecoration(labelText:codexText(context,'المشروع المرتبط')),
                items:[
                  DropdownMenuItem<String?>(value:null,child:Text(codexText(context,'بدون مشروع'))),
                  ...projects.map((e)=>DropdownMenuItem<String?>(
                    value:e['id'].toString(),
                    child:Text(e['name']?.toString() ?? e['id'].toString(),overflow:TextOverflow.ellipsis),
                  )),
                ],
                onChanged:(v)=>setState(()=>_project=v),
              ),
              const SizedBox(height:10),
              Text(codexText(context,'القوائم المعروضة تلتزم بصلاحيات الوصول الحالية؛ وقد لا تظهر بعض السجلات إذا لم يكن لديك حق رؤيتها.'),style:Theme.of(context).textTheme.bodySmall),
            ]),
          );
        },
      ),
    ),
    actions:[
      TextButton(onPressed:_saving?null:()=>Navigator.pop(context,false),child:Text(codexText(context,'إلغاء'))),
      FilledButton.icon(
        onPressed:_saving?null:_save,
        icon:_saving?const SizedBox(width:16,height:16,child:CircularProgressIndicator(strokeWidth:2)):const Icon(Icons.save_outlined),
        label:Text(codexText(context,'حفظ')),
      ),
    ],
  );
}

class _TicketRelationOptions {
  const _TicketRelationOptions({required this.assignees,required this.clients,required this.projects});
  final List<Map<String,dynamic>> assignees;
  final List<Map<String,dynamic>> clients;
  final List<Map<String,dynamic>> projects;
}
