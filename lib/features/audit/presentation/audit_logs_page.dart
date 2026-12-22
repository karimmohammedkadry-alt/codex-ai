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
  static const int _pageSize=100;
  late Future<List<Map<String,dynamic>>> _future;
  List<Map<String,dynamic>> _rows=[];
  String _filter='all';
  String _entityFilter='all';
  bool _includeMonitorEvents = false;
  bool _hasMore=false;
  bool _loadingMore=false;
  final TextEditingController _search=TextEditingController();

  @override
  void initState(){super.initState();_future=_load();}
  @override
  void dispose(){_search.dispose();super.dispose();}

  Future<List<Map<String,dynamic>>> _fetchPage(int offset) async {
    final db=ref.read(supabaseClientProvider);
    if(db==null) throw StateError('Supabase غير متصل');
    final columns='id,actor_uid,action,entity_type,entity_id,before_data,after_data,created_at';
    var query=db.from('audit_logs').select(columns);
    if(!_includeMonitorEvents)query=query.neq('entity_type','infrastructure_monitors');
    if(_filter!='all')query=query.eq('action',_filter);
    if(_entityFilter!='all')query=query.eq('entity_type',_entityFilter);
    final search=_search.text.trim();
    if(search.isNotEmpty){
      final safe=search
        .replaceAll(',', ' ')
        .replaceAll('(', ' ')
        .replaceAll(')', ' ')
        .replaceAll('"', '')
        .replaceAll(String.fromCharCode(92), '')
        .replaceAll('%', '')
        .replaceAll('_', '')
        .replaceAll(RegExp(r'\\s+'), ' ')
        .trim();
      if(safe.isNotEmpty){
        var searchFilter='actor_uid.ilike."%$safe%",entity_type.ilike."%$safe%",action.ilike."%$safe%"';
        if(RegExp(r'^[0-9a-fA-F-]{36}
    }
    final result=await query
      .order('created_at',ascending:false)
      .order('id',ascending:false)
      .range(offset,offset+_pageSize);
    return result.map((row)=>Map<String,dynamic>.from(row)).toList();
  }

  Future<List<Map<String,dynamic>>> _load() async {
    final page=await _fetchPage(0);
    _hasMore=page.length>_pageSize;
    _rows=page.take(_pageSize).toList();
    return _rows;
  }

  void _refresh()=>setState((){
    _rows=[];
    _hasMore=false;
    _future=_load();
  });

  Future<void> _loadMore() async {
    if(_loadingMore||!_hasMore)return;
    setState(()=>_loadingMore=true);
    try{
      final page=await _fetchPage(_rows.length);
      if(!mounted)return;
      setState((){
        _rows.addAll(page.take(_pageSize));
        _hasMore=page.length>_pageSize;
        _loadingMore=false;
      });
    }catch(error){
      if(!mounted)return;
      setState(()=>_loadingMore=false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content:Text('تعذر تحميل السجلات الأقدم: $error')),
      );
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
      textDirection:Directionality.of(context),
      child:AlertDialog(
        title:Text('تفاصيل التغيير • ${row['entity_type']}'),
        content:SizedBox(width:MediaQuery.sizeOf(ctx).width < 680 ? MediaQuery.sizeOf(ctx).width * .9 : 620,child:SingleChildScrollView(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text('الإجراء: ${row['action']}'),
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
    textDirection:Directionality.of(context),
    child:Scaffold(
      appBar:AppBar(title:const Text('سجل المراجعة والتغييرات'),actions:[IconButton(onPressed:_refresh,tooltip:'تحديث',icon:const Icon(Icons.refresh))]),
      body:FutureBuilder<List<Map<String,dynamic>>>(
        future:_future,
        builder:(context,snap){
          if(snap.connectionState==ConnectionState.waiting)return const CodexLoadingSkeleton();
          if(snap.hasError)return Center(child:Padding(padding:const EdgeInsets.all(24),child:Column(mainAxisSize:MainAxisSize.min,children:[const Icon(Icons.shield_outlined,size:42),const Text('تعذر تحميل سجل المراجعة'),Text('${snap.error}',textAlign:TextAlign.center),TextButton(onPressed:_refresh,child:const Text('إعادة المحاولة'))])));
          final all=_rows;
          final rows=all;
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
                Text('المعروض ${all.length} عملية • فحوصات المراقبة الروتينية مخفية افتراضيًا',style:Theme.of(context).textTheme.bodySmall),
              ])),
            ]))),
            const SizedBox(height:10),
            TextField(
              controller:_search,
              onSubmitted:(_)=>_refresh(),
              textDirection:Directionality.of(context),
              decoration:const InputDecoration(
                prefixIcon:Icon(Icons.search),
                hintText:'بحث بالمنفذ أو نوع السجل أو الإجراء أو UUID',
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
              onChanged:(v){setState(()=>_entityFilter=v??'all');_refresh();},
            ),
            const SizedBox(height:8),
            Wrap(spacing:6,children:[
              _chip('all','كل الإجراءات'),
              _chip('insert','إضافة'),
              _chip('update','تعديل'),
              _chip('delete','حذف'),
            ]),
            const SizedBox(height:6),
            Text('السجلات المحمّلة: ${rows.length}',style:Theme.of(context).textTheme.bodySmall),
            const SizedBox(height:10),
            if(rows.isEmpty) const Padding(padding:EdgeInsets.all(30),child:Center(child:Text('لا توجد عمليات مسجلة في هذا النطاق.'))),
            for(final row in rows)
              Card(child:ListTile(
                leading:CircleAvatar(child:Icon(switch(row['action']){'insert'=>Icons.add,'update'=>Icons.edit_outlined,'delete'=>Icons.delete_outline,_=>Icons.history})),
                title:Text('${row['entity_type']} • ${row['action']}',maxLines:2,overflow:TextOverflow.ellipsis,style:const TextStyle(fontWeight:FontWeight.w800)),
                subtitle:Text('المنفذ: ${row['actor_uid']??'النظام / عملية آلية'}\n${row['created_at']}',maxLines:2,overflow:TextOverflow.ellipsis),
                isThreeLine:true,
                trailing:const Icon(Icons.chevron_left),
                onTap:()=>_details(row),
              )),
            if(_hasMore)Padding(padding:const EdgeInsets.symmetric(vertical:14),child:Center(child:OutlinedButton.icon(onPressed:_loadingMore?null:_loadMore,icon:_loadingMore?const SizedBox(width:16,height:16,child:CircularProgressIndicator(strokeWidth:2)):const Icon(Icons.history),label:Text(_loadingMore?'جاري تحميل السجلات':'تحميل سجلات أقدم')))),
          ]);
        },
      ),
    ),
  );
  Widget _chip(String value,String label)=>FilterChip(label:Text(label),selected:_filter==value,onSelected:(_){setState(()=>_filter=value);_refresh();});
}
).hasMatch(safe)){
          searchFilter+=',entity_id.eq.$safe';
        }
        query=query.or(searchFilter);
      }
    }
    final result=await query
      .order('created_at',ascending:false)
      .order('id',ascending:false)
      .range(offset,offset+_pageSize);
    return result.map((row)=>Map<String,dynamic>.from(row)).toList();
  }

  Future<List<Map<String,dynamic>>> _load() async {
    final page=await _fetchPage(0);
    _hasMore=page.length>_pageSize;
    _rows=page.take(_pageSize).toList();
    return _rows;
  }

  void _refresh()=>setState((){
    _rows=[];
    _hasMore=false;
    _future=_load();
  });

  Future<void> _loadMore() async {
    if(_loadingMore||!_hasMore)return;
    setState(()=>_loadingMore=true);
    try{
      final page=await _fetchPage(_rows.length);
      if(!mounted)return;
      setState((){
        _rows.addAll(page.take(_pageSize));
        _hasMore=page.length>_pageSize;
        _loadingMore=false;
      });
    }catch(error){
      if(!mounted)return;
      setState(()=>_loadingMore=false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content:Text('تعذر تحميل السجلات الأقدم: $error')),
      );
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
      textDirection:Directionality.of(context),
      child:AlertDialog(
        title:Text('تفاصيل التغيير • ${row['entity_type']}'),
        content:SizedBox(width:MediaQuery.sizeOf(ctx).width < 680 ? MediaQuery.sizeOf(ctx).width * .9 : 620,child:SingleChildScrollView(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text('الإجراء: ${row['action']}'),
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
    textDirection:Directionality.of(context),
    child:Scaffold(
      appBar:AppBar(title:const Text('سجل المراجعة والتغييرات'),actions:[IconButton(onPressed:_refresh,tooltip:'تحديث',icon:const Icon(Icons.refresh))]),
      body:FutureBuilder<List<Map<String,dynamic>>>(
        future:_future,
        builder:(context,snap){
          if(snap.connectionState==ConnectionState.waiting)return const CodexLoadingSkeleton();
          if(snap.hasError)return Center(child:Padding(padding:const EdgeInsets.all(24),child:Column(mainAxisSize:MainAxisSize.min,children:[const Icon(Icons.shield_outlined,size:42),const Text('تعذر تحميل سجل المراجعة'),Text('${snap.error}',textAlign:TextAlign.center),TextButton(onPressed:_refresh,child:const Text('إعادة المحاولة'))])));
          final all=_rows;
          final rows=all;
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
                Text('المعروض ${all.length} عملية • فحوصات المراقبة الروتينية مخفية افتراضيًا',style:Theme.of(context).textTheme.bodySmall),
              ])),
            ]))),
            const SizedBox(height:10),
            TextField(
              controller:_search,
              onSubmitted:(_)=>_refresh(),
              textDirection:Directionality.of(context),
              decoration:const InputDecoration(
                prefixIcon:Icon(Icons.search),
                hintText:'بحث بالمنفذ أو نوع السجل أو الإجراء',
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
              onChanged:(v){setState(()=>_entityFilter=v??'all');_refresh();},
            ),
            const SizedBox(height:8),
            Wrap(spacing:6,children:[
              _chip('all','كل الإجراءات'),
              _chip('insert','إضافة'),
              _chip('update','تعديل'),
              _chip('delete','حذف'),
            ]),
            const SizedBox(height:6),
            Text('السجلات المحمّلة: ${rows.length}',style:Theme.of(context).textTheme.bodySmall),
            const SizedBox(height:10),
            if(rows.isEmpty) const Padding(padding:EdgeInsets.all(30),child:Center(child:Text('لا توجد عمليات مسجلة في هذا النطاق.'))),
            for(final row in rows)
              Card(child:ListTile(
                leading:CircleAvatar(child:Icon(switch(row['action']){'insert'=>Icons.add,'update'=>Icons.edit_outlined,'delete'=>Icons.delete_outline,_=>Icons.history})),
                title:Text('${row['entity_type']} • ${row['action']}',maxLines:2,overflow:TextOverflow.ellipsis,style:const TextStyle(fontWeight:FontWeight.w800)),
                subtitle:Text('المنفذ: ${row['actor_uid']??'النظام / عملية آلية'}\n${row['created_at']}',maxLines:2,overflow:TextOverflow.ellipsis),
                isThreeLine:true,
                trailing:const Icon(Icons.chevron_left),
                onTap:()=>_details(row),
              )),
            if(_hasMore)Padding(padding:const EdgeInsets.symmetric(vertical:14),child:Center(child:OutlinedButton.icon(onPressed:_loadingMore?null:_loadMore,icon:_loadingMore?const SizedBox(width:16,height:16,child:CircularProgressIndicator(strokeWidth:2)):const Icon(Icons.history),label:Text(_loadingMore?'جاري تحميل السجلات':'تحميل سجلات أقدم')))),
          ]);
        },
      ),
    ),
  );
  Widget _chip(String value,String label)=>FilterChip(label:Text(label),selected:_filter==value,onSelected:(_){setState(()=>_filter=value);_refresh();});
}
