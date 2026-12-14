import 'dart:convert';
import '../../../core/widgets/codex_loading_skeleton.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/widgets/codex_page_header.dart';


class AuditLogsPage extends ConsumerStatefulWidget {
  const AuditLogsPage({super.key});
  @override
  ConsumerState<AuditLogsPage> createState() => _AuditLogsPageState();
}
class _AuditLogsPageState extends ConsumerState<AuditLogsPage> {
  late Future<List<Map<String,dynamic>>> _future;
  String _filter='all';
  String _entityFilter='all';
  bool _includeMonitorEvents = false;
  final TextEditingController _search=TextEditingController();
  @override
  void initState(){super.initState();_future=_load();}
  @override
  void dispose(){_search.dispose();super.dispose();}
  Future<List<Map<String,dynamic>>> _load() async {
    final db=ref.read(supabaseClientProvider);
    if(db==null) throw StateError('Supabase غير متصل');
    final columns = 'id,actor_uid,action,entity_type,entity_id,before_data,after_data,created_at';
    final rows = _includeMonitorEvents
        ? await db.from('audit_logs').select(columns)
            .order('created_at', ascending: false).limit(300)
        : await db.from('audit_logs').select(columns)
            .neq('entity_type', 'infrastructure_monitors')
            .order('created_at', ascending: false).limit(300);
    return rows.map((e)=>Map<String,dynamic>.from(e)).toList();
  }
  void _refresh()=>setState(()=>_future=_load());
  String _actionLabel(dynamic action) {
    switch (action) {
      case 'insert': return 'إضافة';
      case 'update': return 'تعديل';
      case 'delete': return 'حذف';
      case 'user.provisioning.reconciliation_required': return 'حساب يحتاج مراجعة';
      default: return action?.toString() ?? 'عملية غير محددة';
    }
  }
  dynamic _redact(dynamic value){
    const sensitive=['password','secret','token','authorization','api_key','apikey','refresh_token','access_token'];
    if(value is Map){
      final result=<String,dynamic>{};
      for(final entry in value.entries){
        final key=entry.key.toString();
        result[key]=sensitive.any((word)=>key.toLowerCase().contains(word))
          ? '[REDACTED]'
          : _redact(entry.value);
      }
      return result;
    }
    if(value is List)return value.map(_redact).toList();
    return value;
  }
  Future<void> _details(Map<String,dynamic> row) async {
    final before=row['before_data'];
    final after=row['after_data'];
    await showDialog<void>(context:context,builder:(ctx)=>Directionality(
      textDirection:TextDirection.rtl,
      child:AlertDialog(
        title:Text('تفاصيل التغيير • ${row['entity_type']}'),
        content:SizedBox(width:MediaQuery.sizeOf(ctx).width<684?MediaQuery.sizeOf(ctx).width-64:620,child:SingleChildScrollView(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text('الإجراء: ${_actionLabel(row['action'])}'),
          Text('المعرف: ${row['entity_id']??'—'}'),
          Text('المنفذ: ${row['actor_uid']??'النظام / عملية آلية'}'),
          const SizedBox(height:12),
          const Text('قبل التعديل',style:TextStyle(fontWeight:FontWeight.w900)),
          SelectableText(before==null?'—':const JsonEncoder.withIndent('  ').convert(_redact(before))),
          const SizedBox(height:12),
          const Text('بعد التعديل',style:TextStyle(fontWeight:FontWeight.w900)),
          SelectableText(after==null?'—':const JsonEncoder.withIndent('  ').convert(_redact(after))),
        ]))),
        actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('إغلاق'))],
      ),
    ));
  }
  @override
  Widget build(BuildContext context)=>Directionality(
    textDirection:TextDirection.rtl,
    child:Scaffold(
      appBar:AppBar(title:const Text('سجل المراجعة والتغييرات'),actions:[IconButton(onPressed:_refresh,tooltip:'تحديث',icon:const Icon(Icons.refresh))]),
      body:FutureBuilder<List<Map<String,dynamic>>>(
        future:_future,
        builder:(context,snap){
          if(snap.connectionState==ConnectionState.waiting)return const CodexLoadingSkeleton();
          if(snap.hasError)return Center(child:Padding(padding:const EdgeInsets.all(24),child:Column(mainAxisSize:MainAxisSize.min,children:[const Icon(Icons.shield_outlined,size:42),const Text('تعذر تحميل سجل المراجعة'),const Text('تحقق من الاتصال وصلاحية عرض سجل المراجعة، ثم حاول مرة أخرى.',textAlign:TextAlign.center),TextButton(onPressed:_refresh,child:const Text('إعادة المحاولة'))])));
          final all=snap.data??[];
          final query=_search.text.trim().toLowerCase();
          final rows=all.where((e){
            final actionOk=_filter=='all'||e['action']==_filter;
            final entityOk=_entityFilter=='all'||e['entity_type']==_entityFilter;
            final haystack='${e['actor_uid']??'النظام آلي'} ${e['entity_id']??''} ${e['entity_type']} ${e['action']}'.toLowerCase();
            return actionOk&&entityOk&&(query.isEmpty||haystack.contains(query));
          }).toList();
          final entityTypes=<String>{'all',...all.map((e)=>e['entity_type'] as String? ?? 'unknown')}.toList()..sort();
          return ListView(padding:const EdgeInsets.all(16),children:[
            const CodexPageHeader(
              icon: Icons.shield_outlined,
              title: 'سجل المراجعة والتغييرات',
              subtitle: 'تتبع العمليات الحساسة والتعديلات المسجلة داخل النظام.',
            ),
            const SizedBox(height:10),
            Card(child:Padding(padding:const EdgeInsets.all(16),child:Row(children:[
              const Icon(Icons.security_outlined,size:30),
              const SizedBox(width:12),
              Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                const Text('سجل مركزي للعمليات الحساسة',style:TextStyle(fontWeight:FontWeight.w900)),
                Text('آخر ${all.length} عملية مسجلة • فحوصات المراقبة الروتينية مخفية افتراضيًا',style:Theme.of(context).textTheme.bodySmall),
              ])),
            ]))),
            const SizedBox(height:10),
            TextField(
              controller:_search,
              onChanged:(_)=>setState(()=>{}),
              decoration:const InputDecoration(
                prefixIcon:Icon(Icons.search),
                hintText:'بحث بالمنفذ أو نوع السجل أو المعرف أو الإجراء',
                border:OutlineInputBorder(),
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _includeMonitorEvents,
              title: const Text('إظهار فحوصات البنية التحتية'),
              subtitle: const Text('تشمل تحديثات المراقبة الآلية المتكررة.'),
              onChanged: (value) {
                setState(() => _includeMonitorEvents = value);
                _refresh();
              },
            ),
            const SizedBox(height:8),
            DropdownButtonFormField<String>(
              value:_entityFilter,
              decoration:const InputDecoration(labelText:'نوع السجل',border:OutlineInputBorder()),
              items:entityTypes.map((e)=>DropdownMenuItem(
                value:e,
                child:Text(e=='all'?'كل أنواع السجلات':e),
              )).toList(),
              onChanged:(v)=>setState(()=>_entityFilter=v??'all'),
            ),
            const SizedBox(height:8),
            Wrap(spacing:6,children:[
              _chip('all','كل الإجراءات'),
              _chip('insert','إضافة'),
              _chip('update','تعديل'),
              _chip('delete','حذف'),
              _chip('user.provisioning.reconciliation_required','حسابات تحتاج مراجعة'),
            ]),
            const SizedBox(height:6),
            Text('نتائج البحث: ${rows.length} من ${all.length}',style:Theme.of(context).textTheme.bodySmall),
            const SizedBox(height:10),
            if(rows.isEmpty) const Padding(padding:EdgeInsets.all(30),child:Center(child:Text('لا توجد عمليات مسجلة في هذا النطاق.'))),
            for(final row in rows)
              Card(child:ListTile(
                leading:CircleAvatar(child:Icon(switch(row['action']){'insert'=>Icons.add,'update'=>Icons.edit_outlined,'delete'=>Icons.delete_outline,_=>Icons.history})),
                title:Text('${row['entity_type']} • ${_actionLabel(row['action'])}',style:const TextStyle(fontWeight:FontWeight.w800)),
                subtitle:Text('المنفذ: ${row['actor_uid']??'النظام / عملية آلية'}\n${row['created_at']}'),
                isThreeLine:true,
                trailing:const Icon(Icons.chevron_left),
                onTap:()=>_details(row),
              )),
          ]);
        },
      ),
    ),
  );
  Widget _chip(String value,String label)=>FilterChip(label:Text(label),selected:_filter==value,onSelected:(_)=>setState(()=>_filter=value));
}
