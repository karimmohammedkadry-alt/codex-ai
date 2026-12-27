import 'package:flutter/material.dart';
import '../../../core/localization/codex_localization.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';

class SocialCampaignsPage extends ConsumerStatefulWidget {
  const SocialCampaignsPage({required this.canView, required this.canManage, super.key});
  final bool canView;
  final bool canManage;
  @override
  ConsumerState<SocialCampaignsPage> createState() => _SocialCampaignsPageState();
}

class _SocialCampaignsPageState extends ConsumerState<SocialCampaignsPage> {
  late Future<_CampaignData> _future;
  @override
  void initState(){super.initState();_future=widget.canView?_load():Future.value(const _CampaignData([],[]));}
  @override
  void didUpdateWidget(covariant SocialCampaignsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.canView && widget.canView) {
      _future = _load();
    } else if (oldWidget.canView && !widget.canView) {
      _future = Future.value(const _CampaignData([], []));
    }
  }

  Future<_CampaignData> _load() async {
    if (!widget.canView) return const _CampaignData([], []);
    final db=ref.read(supabaseClientProvider);
    if(db==null)throw StateError('Supabase غير متصل');
    Future<List<Map<String, dynamic>>> loadAll(String table, String orderBy) async {
      const pageSize = 500;
      final output = <Map<String, dynamic>>[];
      var offset = 0;
      while (true) {
        final page = await db.from(table).select()
            .order(orderBy, ascending: false)
            .order('id', ascending: true)
            .range(offset, offset + pageSize - 1);
        output.addAll(page.map((row) => Map<String, dynamic>.from(row)));
        if (page.length < pageSize) break;
        offset += page.length;
      }
      return output;
    }

    final values=await Future.wait([
      loadAll('social_campaigns', 'created_at'),
      loadAll('social_campaign_metrics', 'metric_date'),
    ]);
    return _CampaignData(values[0], values[1]);
  }
  void _refresh(){if(!mounted||!widget.canView)return;setState(()=>_future=_load());}
  String _status(String? v)=>switch(v){'draft'=>'مسودة','planned'=>'مخططة','active'=>'نشطة','paused'=>'متوقفة','completed'=>'مكتملة','cancelled'=>'ملغاة',_=>'غير محدد'};
  String _platform(String? v)=>switch(v){'facebook'=>'Facebook','instagram'=>'Instagram','tiktok'=>'TikTok','linkedin'=>'LinkedIn','youtube'=>'YouTube',_=>'أخرى'};
  String _objective(String? v)=>switch(v){'awareness'=>'وعي بالعلامة','engagement'=>'تفاعل','traffic'=>'زيارات','leads'=>'عملاء محتملون','sales'=>'مبيعات',_=>'غير محدد'};

  List<Map<String,dynamic>> _metricsFor(_CampaignData d,String id)=>d.metrics.where((m)=>m['campaign_id']==id).toList();
  double _sum(List<Map<String,dynamic>> rows,String key)=>rows.fold<double>(0,(s,r)=>s+((r[key] as num?)?.toDouble()??0));
  Future<void> _addCampaign() async {
    if(!widget.canView||!widget.canManage)return;
    final db=ref.read(supabaseClientProvider);final uid=db?.auth.currentUser?.id;
    if(db==null||uid==null)return;
    final values=await showDialog<Map<String,dynamic>>(context:context,builder:(_)=>const _CampaignDialog());
    if(values==null)return;
    try {
      final inserted = await db.from('social_campaigns')
          .insert({...values,'created_by_uid':uid})
          .select('id')
          .maybeSingle();
      if (inserted == null) throw StateError('لم يتم إنشاء الحملة.');
      _refresh();
      _message('تم إنشاء الحملة.');
    } catch (e) {
      _message('تعذر إنشاء الحملة. راجع البيانات والصلاحيات وحاول مرة أخرى.');
    }
  }
  Future<void> _addMetric(Map<String,dynamic> campaign) async {
    if(!widget.canView||!widget.canManage)return;
    final db=ref.read(supabaseClientProvider);final uid=db?.auth.currentUser?.id;
    if(db==null||uid==null)return;
    final values=await showDialog<Map<String,dynamic>>(context:context,builder:(_)=>const _CampaignMetricDialog());
    if(values==null)return;
    try{
      final saved = await db.from('social_campaign_metrics').upsert({
        ...values,'campaign_id':campaign['id'],'recorded_by_uid':uid,
      },onConflict:'campaign_id,metric_date').select('id').maybeSingle();
      if (saved == null) throw StateError('لم يتم حفظ مؤشرات الحملة.');
      _refresh();
      _message('تم حفظ مؤشرات اليوم.');
    }catch(e){_message('تعذر حفظ المؤشرات. تحقق من القيم والصلاحيات وحاول مرة أخرى.');}
  }
  Future<void> _changeStatus(Map<String,dynamic> row,String status) async {
    if(!widget.canView||!widget.canManage)return;
    final db=ref.read(supabaseClientProvider);if(db==null)return;
    try {
      final updated = await db.from('social_campaigns')
          .update({'status':status,'updated_at':DateTime.now().toUtc().toIso8601String()})
          .eq('id',row['id'])
          .select('id')
          .maybeSingle();
      if (updated == null) {
        throw StateError('لم يتم تحديث الحملة؛ تحقق من الصلاحيات أو حالة السجل.');
      }
      _refresh();
    } catch (e) {
      _message('تعذر تحديث حالة الحملة. تحقق من الحالة الحالية والصلاحيات.');
    }
  }
  void _message(String v){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(codexText(context, v))));}

  @override
  Widget build(BuildContext context){
    if(!widget.canView)return Center(child:Text(codexText(context, 'ليس لديك صلاحية عرض الحملات.')));
    return FutureBuilder<_CampaignData>(
      future:_future,
      builder:(context,snapshot){
        if(snapshot.connectionState==ConnectionState.waiting)return Center(child:CircularProgressIndicator());
        if(snapshot.hasError)return Center(child:Padding(
          padding:const EdgeInsets.all(24),
          child:Column(mainAxisSize:MainAxisSize.min,children:[
            Text(codexText(context, 'تعذر تحميل الحملات. تحقق من الاتصال وحاول مرة أخرى.'),textAlign:TextAlign.center),
            const SizedBox(height:12),
            FilledButton.icon(onPressed:_refresh,icon:const Icon(Icons.refresh),label:Text(codexText(context, 'إعادة المحاولة'))),
          ]),
        ));
        final data=snapshot.data!;final campaigns=data.campaigns;
        return ListView(padding:const EdgeInsets.all(16),children:[
          _CampaignsHero(
            campaignCount: campaigns.length,
            metricCount: data.metrics.length,
            onRefresh: _refresh,
            onAdd: widget.canManage ? _addCampaign : null,
          ),
          if(campaigns.isEmpty)Padding(padding:EdgeInsets.all(24),child:Center(child:Text(codexText(context, 'لا توجد حملات مسجلة.')))),
          for(final campaign in campaigns)
            Builder(builder:(context){
              final metrics=_metricsFor(data,campaign['id'] as String);
              final spend=_sum(metrics,'spend');final revenue=_sum(metrics,'revenue');
              final leads=_sum(metrics,'leads');final clicks=_sum(metrics,'clicks');
              final currency=campaign['currency'] as String? ?? 'EGP';
              final roas=spend>0?revenue/spend:null;
              final cpl=leads>0?spend/leads:null;
              return Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                Row(children:[
                  Expanded(child:Text(campaign['name'] as String,style:const TextStyle(fontWeight:FontWeight.w900,fontSize:16))),
                  Chip(label:Text(codexText(context, _status(campaign['status'] as String?)))),
                  if(widget.canManage)PopupMenuButton<String>(
                    onSelected:(v)=>_changeStatus(campaign,v),
                    itemBuilder:(_)=>[
                      PopupMenuItem(value:'draft',child:Text(codexText(context, 'مسودة'))),
                      PopupMenuItem(value:'planned',child:Text(codexText(context, 'مخططة'))),
                      PopupMenuItem(value:'active',child:Text(codexText(context, 'نشطة'))),
                      PopupMenuItem(value:'paused',child:Text(codexText(context, 'إيقاف مؤقت'))),
                      PopupMenuItem(value:'completed',child:Text(codexText(context, 'مكتملة'))),
                      PopupMenuItem(value:'cancelled',child:Text(codexText(context, 'إلغاء'))),
                    ],
                  ),
                ]),
                const SizedBox(height:4),
                Text('${codexText(context, _platform(campaign['platform'] as String?))} • ${codexText(context, _objective(campaign['objective'] as String?))} • ${campaign['start_date']??'—'} → ${campaign['end_date']??'—'}'),
                const SizedBox(height:8),
                Wrap(spacing:8,runSpacing:6,children:[
                  Chip(label:Text('${codexText(context, 'الميزانية')}: $currency ${campaign['budget']}')),
                  Chip(label:Text('${codexText(context, 'الإنفاق')}: $currency ${spend.toStringAsFixed(2)}')),
                  Chip(label:Text('Leads: ${leads.toStringAsFixed(0)}')),
                  Chip(label:Text('Clicks: ${clicks.toStringAsFixed(0)}')),
                  if(roas!=null)Chip(label:Text('ROAS: ${roas.toStringAsFixed(2)}x')),
                  if(cpl!=null)Chip(label:Text('CPL: $currency ${cpl.toStringAsFixed(2)}')),
                ]),
                if((campaign['target_audience'] as String? ?? '').isNotEmpty)Padding(padding:const EdgeInsets.only(top:6),child:Text('${codexText(context, 'الجمهور')}: ${campaign['target_audience']}')),
                if((campaign['notes'] as String? ?? '').isNotEmpty)Padding(padding:const EdgeInsets.only(top:6),child:Text(campaign['notes'] as String)),
                if(widget.canManage)Align(alignment:AlignmentDirectional.centerEnd,child:TextButton.icon(onPressed:()=>_addMetric(campaign),icon:const Icon(Icons.add_chart),label:Text(codexText(context, 'إضافة نتائج يومية')))),
              ])));
            }),
        ]);
      },
    );
  }
}

class _CampaignData{
 const _CampaignData(this.campaigns,this.metrics);
 final List<Map<String,dynamic>> campaigns,metrics;
}

class _CampaignDialog extends StatefulWidget{
 const _CampaignDialog();
 @override State<_CampaignDialog> createState()=>_CampaignDialogState();
}
class _CampaignDialogState extends State<_CampaignDialog>{
 final _name=TextEditingController();final _budget=TextEditingController(text:'0');
 final _audience=TextEditingController();final _notes=TextEditingController();
 String _platform='instagram',_objective='leads',_currency='EGP';
 DateTime? _start,_end;
 @override void dispose(){_name.dispose();_budget.dispose();_audience.dispose();_notes.dispose();super.dispose();}
 Future<DateTime?> _pick(DateTime? value) async=>showDatePicker(context:context,initialDate:value??DateTime.now(),firstDate:DateTime(2020),lastDate:DateTime.now().add(const Duration(days:730)));
 @override Widget build(BuildContext context)=>Directionality(textDirection:Directionality.of(context),child:AlertDialog(
  title:Text(codexText(context, 'إنشاء حملة')),
  content:SizedBox(width:(MediaQuery.sizeOf(context).width-64).clamp(0.0,460.0).toDouble(),child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
   TextField(controller:_name,decoration:InputDecoration(labelText: codexText(context, 'اسم الحملة *'))),
   const SizedBox(height:8),
   DropdownButtonFormField<String>(value:_platform,decoration:InputDecoration(labelText: codexText(context, 'المنصة')),items:[
    DropdownMenuItem(value:'facebook',child:Text('Facebook')),DropdownMenuItem(value:'instagram',child:Text('Instagram')),
    DropdownMenuItem(value:'tiktok',child:Text('TikTok')),DropdownMenuItem(value:'linkedin',child:Text('LinkedIn')),
    DropdownMenuItem(value:'youtube',child:Text('YouTube')),DropdownMenuItem(value:'other',child:Text(codexText(context, 'أخرى'))),
   ],onChanged:(v)=>setState(()=>_platform=v??_platform)),
   const SizedBox(height:8),
   DropdownButtonFormField<String>(value:_objective,decoration:InputDecoration(labelText: codexText(context, 'الهدف')),items:[
    DropdownMenuItem(value:'awareness',child:Text(codexText(context, 'وعي بالعلامة'))),DropdownMenuItem(value:'engagement',child:Text(codexText(context, 'تفاعل'))),
    DropdownMenuItem(value:'traffic',child:Text(codexText(context, 'زيارات'))),DropdownMenuItem(value:'leads',child:Text(codexText(context, 'عملاء محتملون'))),
    DropdownMenuItem(value:'sales',child:Text(codexText(context, 'مبيعات'))),
   ],onChanged:(v)=>setState(()=>_objective=v??_objective)),
   const SizedBox(height:8),
   Row(children:[
    Expanded(child:TextField(controller:_budget,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:InputDecoration(labelText: codexText(context, 'الميزانية')))),
    const SizedBox(width:8),
    SizedBox(width:100,child:DropdownButtonFormField<String>(value:_currency,items:[
      DropdownMenuItem(value:'EGP',child:Text('EGP')),DropdownMenuItem(value:'USD',child:Text('USD')),DropdownMenuItem(value:'SAR',child:Text('SAR')),
    ],onChanged:(v)=>setState(()=>_currency=v??_currency))),
   ]),
   ListTile(contentPadding:EdgeInsets.zero,title:Text(codexText(context, 'تاريخ البداية')),subtitle:Text(_start?.toString().substring(0,10)??'غير محدد'),trailing:TextButton(onPressed:()async{final d=await _pick(_start);if(d!=null)setState(()=>_start=d);},child:Text(codexText(context, 'تحديد')))),
   ListTile(contentPadding:EdgeInsets.zero,title:Text(codexText(context, 'تاريخ النهاية')),subtitle:Text(_end?.toString().substring(0,10)??'غير محدد'),trailing:TextButton(onPressed:()async{final d=await _pick(_end);if(d!=null)setState(()=>_end=d);},child:Text(codexText(context, 'تحديد')))),
   TextField(controller:_audience,decoration:InputDecoration(labelText: codexText(context, 'الجمهور المستهدف'))),
   const SizedBox(height:8),
   TextField(controller:_notes,maxLines:2,decoration:InputDecoration(labelText: codexText(context, 'ملاحظات'))),
  ]))),
  actions:[
   TextButton(onPressed:()=>Navigator.pop(context),child:Text(codexText(context, 'إلغاء'))),
   FilledButton(onPressed:(){
    final budget=double.tryParse(_budget.text.trim())??-1;
    if(_name.text.trim().length<2||budget<0||(_start!=null&&_end!=null&&_end!.isBefore(_start!)))return;
    Navigator.pop(context,{
     'name':_name.text.trim(),'platform':_platform,'objective':_objective,'budget':budget,'currency':_currency,
     'start_date':_start?.toIso8601String().substring(0,10),'end_date':_end?.toIso8601String().substring(0,10),
     'status':'draft','target_audience':_audience.text.trim().isEmpty?null:_audience.text.trim(),
     'notes':_notes.text.trim().isEmpty?null:_notes.text.trim(),
    });
   },child:Text(codexText(context, 'حفظ الحملة'))),
  ],
 ));
}

class _CampaignMetricDialog extends StatefulWidget{
 const _CampaignMetricDialog();
 @override State<_CampaignMetricDialog> createState()=>_CampaignMetricDialogState();
}
class _CampaignMetricDialogState extends State<_CampaignMetricDialog>{
 final _spend=TextEditingController(text:'0'),_impressions=TextEditingController(text:'0'),_reach=TextEditingController(text:'0');
 final _clicks=TextEditingController(text:'0'),_leads=TextEditingController(text:'0'),_conversions=TextEditingController(text:'0'),_revenue=TextEditingController(text:'0'),_notes=TextEditingController();
 DateTime _date=DateTime.now();
 @override void dispose(){for(final c in [_spend,_impressions,_reach,_clicks,_leads,_conversions,_revenue,_notes]){c.dispose();}super.dispose();}
 int _int(TextEditingController c)=>int.tryParse(c.text.trim())??0;
 double _double(TextEditingController c)=>double.tryParse(c.text.trim())??0;
 Widget _field(TextEditingController c,String label,{bool decimal=false})=>Padding(padding:const EdgeInsets.only(top:7),child:TextField(controller:c,keyboardType:TextInputType.numberWithOptions(decimal:decimal),decoration:InputDecoration(labelText:label,border:const OutlineInputBorder())));
 @override Widget build(BuildContext context)=>Directionality(textDirection:Directionality.of(context),child:AlertDialog(
  title:Text(codexText(context, 'إضافة نتائج الحملة لليوم')),
  content:SizedBox(width:(MediaQuery.sizeOf(context).width-64).clamp(0.0,440.0).toDouble(),child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
   ListTile(contentPadding:EdgeInsets.zero,title:Text(codexText(context, 'التاريخ')),subtitle:Text(_date.toIso8601String().substring(0,10)),trailing:TextButton(onPressed:()async{final d=await showDatePicker(context:context,initialDate:_date,firstDate:DateTime(2020),lastDate:DateTime.now().add(const Duration(days:1)));if(d!=null)setState(()=>_date=d);},child:Text(codexText(context, 'تغيير')))),
   _field(_spend,'الإنفاق',decimal:true),_field(_impressions,'مرات الظهور'),_field(_reach,'الوصول'),
   _field(_clicks,'النقرات'),_field(_leads,'Leads'),_field(_conversions,'Conversions'),
   _field(_revenue,'الإيراد المنسوب للحملة',decimal:true),_field(_notes,'ملاحظات'),
  ]))),
  actions:[
   TextButton(onPressed:()=>Navigator.pop(context),child:Text(codexText(context, 'إلغاء'))),
   FilledButton(onPressed:(){
    final amounts=[_spend,_revenue];
    final counts=[_impressions,_reach,_clicks,_leads,_conversions];
    if(amounts.any((c)=>double.tryParse(c.text.trim())==null||double.parse(c.text.trim())<0))return;
    if(counts.any((c)=>int.tryParse(c.text.trim())==null||int.parse(c.text.trim())<0))return;
    Navigator.pop(context,{
     'metric_date':_date.toIso8601String().substring(0,10),'spend':_double(_spend),
     'impressions':_int(_impressions),'reach':_int(_reach),'clicks':_int(_clicks),
     'leads':_int(_leads),'conversions':_int(_conversions),'revenue':_double(_revenue),
     'notes':_notes.text.trim().isEmpty?null:_notes.text.trim(),
    });
   },child:Text(codexText(context, 'حفظ النتائج'))),
  ],
 ));
}


class _CampaignsHero extends StatelessWidget {
  const _CampaignsHero({
    required this.campaignCount,
    required this.metricCount,
    required this.onRefresh,
    required this.onAdd,
  });

  final int campaignCount;
  final int metricCount;
  final VoidCallback onRefresh;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [Color(0xFF2563EB), Color(0xFF173B86), Color(0xFF1C2A3D)],
      ),
      borderRadius: BorderRadius.circular(24),
      boxShadow: [
        BoxShadow(color: const Color(0xFF2563EB).withValues(alpha: .14), blurRadius: 22, offset: const Offset(0, 10)),
      ],
    ),
    child: Stack(
      children: [
        PositionedDirectional(
          end: -32,
          top: -48,
          child: Icon(Icons.campaign_rounded, size: 185, color: Colors.white.withValues(alpha: .055)),
        ),
        Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.ads_click_rounded, color: Color(0xFFBFD4FF), size: 19),
                  const SizedBox(width: 8),
                  const Expanded(child: Text('CODEX CAMPAIGN INTELLIGENCE', style: TextStyle(color: Color(0xFFEAF1FF), fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: 1.0))),
                  IconButton(onPressed: onRefresh, tooltip: codexText(context, 'تحديث'), icon: const Icon(Icons.refresh_rounded, color: Colors.white)),
                ],
              ),
              const SizedBox(height: 10),
              Text(codexText(context, 'إدارة الحملات'), style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
              const SizedBox(height: 6),
              Text(codexText(context, 'تابع أهداف الحملات والميزانيات والنتائج المسجلة في لوحة واحدة.'), style: TextStyle(color: Color(0xFFDCE8FF), fontSize: 11, height: 1.6)),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _CampaignMetric(label: 'الحملات', value: campaignCount.toString()),
                  _CampaignMetric(label: 'المؤشرات اليومية', value: metricCount.toString()),
                ],
              ),
              const SizedBox(height: 10),
              Text(codexText(context, 'الميزانيات والإنفاق تُسجّل يدويًا؛ لا يتم تشغيل الإعلانات أو الدفع من داخل CODEX.'), style: TextStyle(color: Color(0xFFDCE8FF), fontSize: 10, height: 1.5)),
              if (onAdd != null) ...[
                const SizedBox(height: 14),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: FilledButton.icon(
                    onPressed: onAdd,
                    style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: const Color(0xFF173B86)),
                    icon: const Icon(Icons.add_rounded),
                    label: Text(codexText(context, 'حملة جديدة')),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

class _CampaignMetric extends StatelessWidget {
  const _CampaignMetric({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
    decoration: BoxDecoration(color: Colors.white.withValues(alpha: .12), borderRadius: BorderRadius.circular(13), border: Border.all(color: Colors.white.withValues(alpha: .10))),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(value, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w900)),
        const SizedBox(width: 7),
        Text(label, style: const TextStyle(color: Color(0xFFDCE8FF), fontSize: 10, fontWeight: FontWeight.w700)),
      ],
    ),
  );
}
