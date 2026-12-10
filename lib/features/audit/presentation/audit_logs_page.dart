import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';

class AuditLogsPage extends ConsumerStatefulWidget {
  const AuditLogsPage({super.key});
  @override
  ConsumerState<AuditLogsPage> createState() => _AuditLogsPageState();
}
class _AuditLogsPageState extends ConsumerState<AuditLogsPage> {
  late Future<List<Map<String,dynamic>>> _future;
  String _filter='all';
  @override
  void initState(){super.initState();_future=_load();}
  Future<List<Map<String,dynamic>>> _load() async {
    final db=ref.read(supabaseClientProvider);
    if(db==null) throw StateError('Supabase غير متصل');
    final rows=await db.from('audit_logs').select('id,actor_uid,action,entity_type,entity_id,before_data,after_data,created_at').order('created_at',ascending:false).limit(300);
    return rows.map((e)=>Map<String,dynamic>.from(e)).toList();
  }
  void _refresh()=>setState(()=>_future=_load());
  Future<void> _details(Map<String,dynamic> row) async {
    final before=row['before_data'];
    final after=row['after_data'];
    await showDialog<void>(context:context,builder:(ctx)=>Directionality(
      textDirection:TextDirection.rtl,
      child:AlertDialog(
        title:Text('تفاصيل التغيير • ${row['entity_type']}'),
        content:SizedBox(width:620,child:SingleChildScrollView(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text('الإجراء: ${row['action']}'),
          Text('المعرف: ${row['entity_id']??'—'}'),
          Text('المنفذ: ${row['actor_uid']??'غير محدد'}'),
          const SizedBox(height:12),
          const Text('قبل التعديل',style:TextStyle(fontWeight:FontWeight.w900)),
          SelectableText(before==null?'—':const JsonEncoder.withIndent('  ').convert(before)),
          const SizedBox(height:12),
          const Text('بعد التعديل',style:TextStyle(fontWeight:FontWeight.w900)),
          SelectableText(after==null?'—':const JsonEncoder.withIndent('  ').convert(after)),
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
          if(snap.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());
          if(snap.hasError)return Center(child:Padding(padding:const EdgeInsets.all(24),child:Column(mainAxisSize:MainAxisSize.min,children:[const Icon(Icons.shield_outlined,size:42),const Text('تعذر تحميل سجل المراجعة'),Text('${snap.error}',textAlign:TextAlign.center),TextButton(onPressed:_refresh,child:const Text('إعادة المحاولة'))])));
          final all=snap.data??[];
          final rows=_filter=='all'?all:all.where((e)=>e['action']==_filter).toList();
          return ListView(padding:const EdgeInsets.all(16),children:[
            Card(child:Padding(padding:const EdgeInsets.all(16),child:Row(children:[
              const Icon(Icons.security_outlined,size:30),
              const SizedBox(width:12),
              Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                const Text('سجل مركزي للعمليات الحساسة',style:TextStyle(fontWeight:FontWeight.w900)),
                Text('آخر ${all.length} عملية مسجلة • العرض متاح للمالك فقط',style:Theme.of(context).textTheme.bodySmall),
              ])),
            ]))),
            const SizedBox(height:10),
            Wrap(spacing:6,children:[
              _chip('all','الكل'),
              _chip('insert','إضافة'),
              _chip('update','تعديل'),
              _chip('delete','حذف'),
            ]),
            const SizedBox(height:10),
            if(rows.isEmpty) const Padding(padding:EdgeInsets.all(30),child:Center(child:Text('لا توجد عمليات مسجلة في هذا النطاق.'))),
            for(final row in rows)
              Card(child:ListTile(
                leading:CircleAvatar(child:Icon(switch(row['action']){'insert'=>Icons.add,'update'=>Icons.edit_outlined,'delete'=>Icons.delete_outline,_=>Icons.history})),
                title:Text('${row['entity_type']} • ${row['action']}',style:const TextStyle(fontWeight:FontWeight.w800)),
                subtitle:Text('UID: ${row['actor_uid']??'غير محدد'}\n${row['created_at']}'),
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
