import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';

class SocialAnalyticsPage extends ConsumerStatefulWidget {
  const SocialAnalyticsPage({required this.canView, super.key});
  final bool canView;
  @override
  ConsumerState<SocialAnalyticsPage> createState()=>_SocialAnalyticsPageState();
}

class _SocialAnalyticsPageState extends ConsumerState<SocialAnalyticsPage>{
 late Future<_SocialAnalyticsData> _future;
 @override void initState(){super.initState();_future=_load();}
 Future<_SocialAnalyticsData> _load() async {
  final db=ref.read(supabaseClientProvider);if(db==null)throw StateError('Supabase غير متصل');
  final from=DateTime.now().subtract(const Duration(days:60)).toIso8601String().substring(0,10);
  final values=await Future.wait([
   db.from('social_accounts').select('id,platform,display_name,connection_status').eq('is_active',true),
   db.from('social_account_metrics').select().gte('metric_date',from).order('metric_date',ascending:false).limit(5000),
   db.from('social_campaigns').select('id,name,platform,currency,status,budget').limit(1000),
   db.from('social_campaign_metrics').select().limit(5000),
  ]);
  return _SocialAnalyticsData(
   (values[0] as List).map((e)=>Map<String,dynamic>.from(e)).toList(),
   (values[1] as List).map((e)=>Map<String,dynamic>.from(e)).toList(),
   (values[2] as List).map((e)=>Map<String,dynamic>.from(e)).toList(),
   (values[3] as List).map((e)=>Map<String,dynamic>.from(e)).toList(),
  );
 }
 void _refresh()=>setState(()=>_future=_load());
 double _number(Map<String,dynamic>? row,String key)=>(row?[key] as num?)?.toDouble()??0;
 Map<String,double> _sumCurrency(List<Map<String,dynamic>> campaigns,List<Map<String,dynamic>> metrics,String key){
  final result=<String,double>{};
  for(final campaign in campaigns){
   final rows=metrics.where((m)=>m['campaign_id']==campaign['id']);
   final amount=rows.fold<double>(0,(s,m)=>s+_number(m,key));
   final currency=campaign['currency'] as String? ?? 'غير محدد';
   result[currency]=(result[currency]??0)+amount;
  }
  return result;
 }
 String _format(Map<String,double> values){
  if(values.isEmpty)return 'لا توجد بيانات';
  final entries=values.entries.toList()..sort((a,b)=>a.key.compareTo(b.key));
  return entries.map((e)=>'${e.key} ${e.value.toStringAsFixed(0)}').join(' • ');
 }
 @override Widget build(BuildContext context){
  if(!widget.canView)return const Center(child:Text('ليس لديك صلاحية عرض تحليلات السوشيال.'));
  return FutureBuilder<_SocialAnalyticsData>(
   future:_future,
   builder:(context,snapshot){
    if(snapshot.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());
    if(snapshot.hasError)return Center(child:Text('تعذر تحميل التحليلات: ${snapshot.error}'));
    final d=snapshot.data!;
    final latestByAccount=<String,Map<String,dynamic>>{};
    final previousByAccount=<String,Map<String,dynamic>>{};
    for(final account in d.accounts){
     final rows=d.accountMetrics.where((m)=>m['social_account_id']==account['id']).toList()
      ..sort((a,b)=>(b['metric_date'] as String).compareTo(a['metric_date'] as String));
     if(rows.isNotEmpty){
      latestByAccount[account['id'] as String]=rows.first;
      if(rows.length>1)previousByAccount[account['id'] as String]=rows[1];
     }
    }
    final platformTotals=<String,Map<String,double>>{};
    for(final account in d.accounts){
     final platform=account['platform'] as String? ?? 'other';
     final latest=latestByAccount[account['id']];
     final totals=platformTotals.putIfAbsent(platform,()=>{'accounts':0,'followers':0,'reach':0,'engagements':0,'leads':0});
     totals['accounts']=totals['accounts']!+1;
     totals['followers']=totals['followers']!+_number(latest,'followers');
     totals['reach']=totals['reach']!+_number(latest,'reach');
     totals['engagements']=totals['engagements']!+_number(latest,'engagements');
     totals['leads']=totals['leads']!+_number(latest,'leads_generated');
    }
    final spend=_sumCurrency(d.campaigns,d.campaignMetrics,'spend');
    final revenue=_sumCurrency(d.campaigns,d.campaignMetrics,'revenue');
    final leads=_sumCurrency(d.campaigns,d.campaignMetrics,'leads');
    final roas=<String,double>{};
    for(final currency in {...spend.keys,...revenue.keys}){
     if((spend[currency]??0)>0)roas[currency]=(revenue[currency]??0)/spend[currency]!;
    }
    final growth=<String,int>{};
    for(final entry in latestByAccount.entries){
     final previous=previousByAccount[entry.key];
     growth[entry.key]=(_number(entry.value,'followers')-_number(previous,'followers')).round();
    }
    final totalAccounts=d.accounts.length;
    final linked=d.accounts.where((a)=>a['connection_status']=='oauth_connected').length;
    final manualMetrics=d.accountMetrics.where((m)=>m['source']=='manual').length;
    return ListView(padding:const EdgeInsets.all(16),children:[
     Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Text('ملخص أداء السوشيال',style:TextStyle(fontWeight:FontWeight.w900,fontSize:16)),
      const SizedBox(height:6),
      Wrap(spacing:8,children:[
       Chip(label:Text('الحسابات: $totalAccounts')),
       Chip(label:Text('OAuth متصل: $linked')),
       Chip(label:Text('قياسات يدوية: $manualMetrics')),
      ]),
      const Text('البيانات مبنية على آخر قياس مسجل لكل حساب. لا يوجد سحب تلقائي من Meta أو TikTok حتى الآن.',style:TextStyle(fontSize:12,color:Colors.grey)),
      Align(alignment:AlignmentDirectional.centerEnd,child:TextButton.icon(onPressed:_refresh,icon:const Icon(Icons.refresh),label:const Text('تحديث'))),
     ]))),
     Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Text('مقارنة المنصات',style:TextStyle(fontWeight:FontWeight.w900,fontSize:16)),
      const SizedBox(height:8),
      if(platformTotals.isEmpty)const Text('لا توجد قياسات للمقارنة.'),
      for(final entry in platformTotals.entries)
       Padding(padding:const EdgeInsets.symmetric(vertical:8),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(entry.key.toUpperCase(),style:const TextStyle(fontWeight:FontWeight.w800)),
        Wrap(spacing:8,children:[
         Chip(label:Text('حسابات ${entry.value['accounts']!.toInt()}')),
         Chip(label:Text('متابعون ${entry.value['followers']!.toInt()}')),
         Chip(label:Text('وصول ${entry.value['reach']!.toInt()}')),
         Chip(label:Text('تفاعل ${entry.value['engagements']!.toInt()}')),
         Chip(label:Text('Leads ${entry.value['leads']!.toInt()}')),
         Chip(label:Text('ER ${entry.value['reach']!>0?(entry.value['engagements']!/entry.value['reach']!*100).toStringAsFixed(2):'0.00'}%')),
        ]),
       ])),
     ]))),
     Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Text('أداء الحملات',style:TextStyle(fontWeight:FontWeight.w900,fontSize:16)),
      const SizedBox(height:8),
      _MetricLine('إجمالي الإنفاق',_format(spend)),
      _MetricLine('الإيراد المنسوب',_format(revenue)),
      _MetricLine('Leads حسب عملة الحملة',_format(leads)),
      _MetricLine('ROAS حسب العملة',roas.isEmpty?'لا توجد بيانات':roas.entries.map((e)=>'${e.key} ${e.value.toStringAsFixed(2)}x').join(' • ')),
      const Text('كل حملة تستخدم عملتها المسجلة؛ لا يتم جمع ميزانيات أو إيرادات بعملات مختلفة.',style:TextStyle(fontSize:11,color:Colors.grey)),
     ]))),
     Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Text('تغير المتابعين بين آخر قياسين',style:TextStyle(fontWeight:FontWeight.w900,fontSize:16)),
      const SizedBox(height:8),
      if(growth.isEmpty)const Text('أدخل قياسين على الأقل لكل حساب لعرض التغير.'),
      for(final account in d.accounts.where((a)=>growth.containsKey(a['id'])))
       _MetricLine(account['display_name'] as String? ?? 'حساب', '${growth[account['id']]!>=0?'+':''}${growth[account['id']]}'),
     ]))),
    ]);
   },
  );
 }
}

class _SocialAnalyticsData{
 const _SocialAnalyticsData(this.accounts,this.accountMetrics,this.campaigns,this.campaignMetrics);
 final List<Map<String,dynamic>> accounts,accountMetrics,campaigns,campaignMetrics;
}
class _MetricLine extends StatelessWidget{
 const _MetricLine(this.label,this.value);final String label,value;
 @override Widget build(BuildContext context)=>Padding(padding:const EdgeInsets.symmetric(vertical:6),child:Row(children:[Expanded(child:Text(label)),Text(value,style:const TextStyle(fontWeight:FontWeight.w800))]));
}
