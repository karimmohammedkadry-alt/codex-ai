import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';

class ClientContractsPage extends ConsumerStatefulWidget {
  const ClientContractsPage({super.key});
  @override
  ConsumerState<ClientContractsPage> createState() => _ClientContractsPageState();
}

class _ClientContractsPageState extends ConsumerState<ClientContractsPage> {
  late Future<_ContractsData> _future;
  String _filter = 'all';
  static const statuses = {
    'draft': 'مسودة', 'pending_signature': 'بانتظار التوقيع',
    'active': 'نشط', 'expired': 'منتهي', 'terminated': 'موقوف',
  };

  @override
  void initState() { super.initState(); _future = _load(); }

  Future<_ContractsData> _load() async {
    final db = ref.read(supabaseClientProvider);
    if (db == null) throw StateError('Supabase غير متصل');
    final result = await Future.wait([
      db.from('client_contracts').select().order('created_at', ascending: false).limit(200),
      db.from('clients').select('id,full_name,company_name').order('full_name'),
    ]);
    return _ContractsData(
      result[0].map((e) => Map<String,dynamic>.from(e)).toList(),
      result[1].map((e) => Map<String,dynamic>.from(e)).toList(),
    );
  }

  void _refresh() => setState(() => _future = _load());

  String _clientName(_ContractsData data, String? id) {
    for (final c in data.clients) {
      if (c['id'] == id) {
        final company = (c['company_name'] as String?)?.trim();
        return company?.isNotEmpty == true ? company! : c['full_name'] as String? ?? 'عميل';
      }
    }
    return 'عميل غير معروف';
  }

  Future<void> _create(_ContractsData data) async {
    final db = ref.read(supabaseClientProvider);
    final uid = db?.auth.currentUser?.id;
    if (db == null || uid == null) return;
    final values = await showDialog<Map<String,dynamic>>(
      context: context,
      builder: (_) => _ContractDialog(clients: data.clients),
    );
    if (values == null || !mounted) return;
    try {
      await db.from('client_contracts').insert({...values, 'created_by_uid': uid});
      _refresh();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم إنشاء العقد كمسودة')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر إنشاء العقد: $e')));
    }
  }

  Future<void> _createProjectFromContract(Map<String,dynamic> contract) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('تحويل العقد إلى مشروع؟'),
          content: Text('سيتم إنشاء مشروع داخلي باسم «${contract['title']}» وربطه بالعقد، مع إنشاء مراحل المشروع الافتراضية.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('إنشاء المشروع')),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final result = await ref.read(supabaseClientProvider)!.rpc(
        'create_project_from_contract',
        params: {'p_contract_id': contract['id']},
      );
      if (!mounted) return;
      _refresh();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم إنشاء المشروع وربطه بالعقد.')));
      context.go('/projects');
      debugPrint('Created project from contract: $result');
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر تحويل العقد إلى مشروع: $error')));
    }
  }

  Future<void> _setStatus(Map<String,dynamic> contract) async {
    final current = contract['status'] as String? ?? 'draft';
    final next = await showDialog<String>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('تغيير حالة العقد'),
          content: Column(mainAxisSize: MainAxisSize.min, children: statuses.entries.map((e) =>
            RadioListTile<String>(value: e.key, groupValue: current, title: Text(e.value),
              onChanged: (v) => Navigator.pop(ctx, v))).toList()),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء'))],
        ),
      ),
    );
    if (next == null) return;
    try {
      await ref.read(supabaseClientProvider)!.from('client_contracts').update({
        'status': next, 'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', contract['id']);
      _refresh();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر تحديث العقد: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final canManage = ref.watch(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageContracts) ?? false;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('عقود العملاء'), actions: [
          IconButton(onPressed: _refresh, tooltip: 'تحديث', icon: const Icon(Icons.refresh)),
        ]),
        floatingActionButton: canManage ? FloatingActionButton.extended(
          onPressed: () async { final data = await _future; if (mounted) _create(data); },
          icon: const Icon(Icons.add), label: const Text('عقد جديد'),
        ) : null,
        body: FutureBuilder<_ContractsData>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
            if (snap.hasError) return Center(child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.description_outlined, size: 42),
                const Text('تعذر تحميل العقود'),
                Text('${snap.error}', textAlign: TextAlign.center),
                TextButton(onPressed: _refresh, child: const Text('إعادة المحاولة')),
              ]),
            ));
            final data = snap.data!;
            final all = data.contracts;
            final rows = _filter == 'all' ? all : all.where((e) => e['status'] == _filter).toList();
            final active = all.where((e) => e['status'] == 'active').length;
            final pending = all.where((e) => e['status'] == 'pending_signature').length;
            return ListView(padding: const EdgeInsets.fromLTRB(16,16,16,96), children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(begin: Alignment.topRight,end: Alignment.bottomLeft,
                    colors: [Color(0xFF08172E),Color(0xFF174987),Color(0xFF087FC3)]),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Row(children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('إدارة اتفاقيات العملاء',style: TextStyle(color: Colors.white,fontSize: 19,fontWeight: FontWeight.w900)),
                    SizedBox(height: 5),
                    Text('العقود وقيمتها وحالتها والعميل المرتبط بها.',style: TextStyle(color: Color(0xFFDCEBFF),fontSize: 11)),
                  ])),
                  Icon(Icons.description_rounded,color: Colors.white,size: 38),
                ]),
              ),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: _Metric('كل العقود',all.length)),
                const SizedBox(width: 8),
                Expanded(child: _Metric('نشطة',active)),
                const SizedBox(width: 8),
                Expanded(child: _Metric('بانتظار التوقيع',pending)),
              ]),
              const SizedBox(height: 14),
              SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
                _chip('all','الكل'),
                for (final e in statuses.entries) _chip(e.key,e.value),
              ])),
              const SizedBox(height: 8),
              if (rows.isEmpty) const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Center(child: Text('لا توجد عقود مسجلة حتى الآن')),
              ),
              for (final c in rows) _card(c,data,canManage),
            ]);
          },
        ),
      ),
    );
  }

  Widget _chip(String value,String label) => Padding(
    padding: const EdgeInsets.only(left: 7),
    child: ChoiceChip(label: Text(label),selected: _filter == value,onSelected: (_) => setState(() => _filter = value)),
  );

  Widget _card(Map<String,dynamic> c,_ContractsData data,bool canManage) {
    final status = c['status'] as String? ?? 'draft';
    final color = status == 'active' ? Colors.green : status == 'pending_signature' ? Colors.orange :
      (status == 'expired' || status == 'terminated') ? Colors.red : Colors.blueGrey;
    return Card(margin: const EdgeInsets.only(bottom: 10), child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text(c['title'] as String? ?? 'بدون عنوان',style: const TextStyle(fontWeight: FontWeight.w900,fontSize: 15))),
          Container(padding: const EdgeInsets.symmetric(horizontal: 9,vertical: 5),
            decoration: BoxDecoration(color: color.withValues(alpha:.10),borderRadius: BorderRadius.circular(20)),
            child: Text(statuses[status] ?? status,style: TextStyle(color: color,fontSize: 10,fontWeight: FontWeight.w800))),
        ]),
        const SizedBox(height: 8),
        Text(_clientName(data,c['client_id'] as String?)),
        if ((c['contract_number'] as String?)?.isNotEmpty == true) Text('رقم العقد: ${c['contract_number']}'),
        if (c['contract_value'] != null) Text('القيمة: ${c['contract_value']} ${c['currency'] ?? 'EGP'}',style: const TextStyle(fontWeight: FontWeight.w800)),
        if ((c['description'] as String?)?.isNotEmpty == true) Text(c['description'] as String,maxLines: 2,overflow: TextOverflow.ellipsis),
        if (canManage) Wrap(alignment: WrapAlignment.start, spacing: 8, children: [
          TextButton.icon(
            onPressed: () => _setStatus(c), icon: const Icon(Icons.sync_alt,size:18), label: const Text('تغيير الحالة'),
          ),
          if (status == 'active' && c['project_id'] == null)
            FilledButton.tonalIcon(
              onPressed: () => _createProjectFromContract(c),
              icon: const Icon(Icons.account_tree_outlined,size:18),
              label: const Text('إنشاء مشروع'),
            ),
          if (c['project_id'] != null)
            TextButton.icon(
              onPressed: () => context.go('/projects'),
              icon: const Icon(Icons.open_in_new,size:18),
              label: const Text('عرض المشروع'),
            ),
        ]),
      ]),
    ));
  }
}

class _ContractsData {
  const _ContractsData(this.contracts,this.clients);
  final List<Map<String,dynamic>> contracts,clients;
}
class _Metric extends StatelessWidget {
  const _Metric(this.label,this.value);
  final String label; final int value;
  @override Widget build(BuildContext context) => Card(child: Padding(
    padding: const EdgeInsets.symmetric(vertical:13,horizontal:8),
    child: Column(children: [
      Text('$value',style: const TextStyle(fontSize:21,fontWeight:FontWeight.w900)),
      const SizedBox(height:3), Text(label,textAlign:TextAlign.center,style:Theme.of(context).textTheme.bodySmall),
    ]),
  ));
}

class _ContractDialog extends StatefulWidget {
  const _ContractDialog({required this.clients});
  final List<Map<String,dynamic>> clients;
  @override State<_ContractDialog> createState() => _ContractDialogState();
}
class _ContractDialogState extends State<_ContractDialog> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController(), _number = TextEditingController(),
    _description = TextEditingController(), _value = TextEditingController();
  String? _clientId;
  String _currency = 'EGP';
  @override void dispose() { _title.dispose();_number.dispose();_description.dispose();_value.dispose();super.dispose(); }

  @override Widget build(BuildContext context) {
    return Directionality(textDirection:TextDirection.rtl,child:AlertDialog(
      title: const Text('إنشاء عقد عميل'),
      content: SizedBox(width:460,child:SingleChildScrollView(child:Form(
        key:_form,child:Column(mainAxisSize:MainAxisSize.min,children:[
          TextFormField(controller:_title,decoration:const InputDecoration(labelText:'عنوان العقد'),
            validator:(v)=>v == null || v.trim().isEmpty ? 'اكتب عنوان العقد' : null),
          const SizedBox(height:10),
          DropdownButtonFormField<String>(initialValue:_clientId,isExpanded:true,
            decoration:const InputDecoration(labelText:'العميل'),
            items:widget.clients.map((c){
              final company=(c['company_name'] as String?)?.trim();
              final name=company?.isNotEmpty == true ? company! : c['full_name'] as String;
              return DropdownMenuItem(value:c['id'] as String,child:Text(name,overflow:TextOverflow.ellipsis));
            }).toList(),
            onChanged:(v)=>setState(() { _clientId=v; }),
            validator:(v)=>v == null ? 'اختر العميل' : null),
          const SizedBox(height:10),
          TextFormField(controller:_number,decoration:const InputDecoration(labelText:'رقم العقد (اختياري)')),
          const SizedBox(height:10),
          TextFormField(controller:_description,minLines:2,maxLines:4,decoration:const InputDecoration(labelText:'وصف ونطاق الاتفاق',border:OutlineInputBorder())),
          const SizedBox(height:10),
          TextFormField(controller:_value,keyboardType:const TextInputType.numberWithOptions(decimal:true),
            decoration:const InputDecoration(labelText:'قيمة العقد (اختياري)'),
            validator:(v){if(v == null || v.trim().isEmpty)return null;final n=num.tryParse(v.trim());return n == null || n < 0 ? 'أدخل قيمة صحيحة' : null;}),
          const SizedBox(height:10),
          DropdownButtonFormField<String>(initialValue:_currency,decoration:const InputDecoration(labelText:'العملة'),
            items:const [DropdownMenuItem(value:'EGP',child:Text('جنيه مصري EGP')),DropdownMenuItem(value:'USD',child:Text('دولار USD')),DropdownMenuItem(value:'SAR',child:Text('ريال سعودي SAR'))],
            onChanged:(v)=>setState(()=>_currency=v ?? 'EGP')),
        ]),
      ))),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(context),child:const Text('إلغاء')),
        FilledButton(onPressed:(){
          if(!_form.currentState!.validate())return;
          Navigator.pop(context,{
            'title':_title.text.trim(),'client_id':_clientId,
            'contract_number':_number.text.trim().isEmpty ? null : _number.text.trim(),
            'description':_description.text.trim().isEmpty ? null : _description.text.trim(),
            'contract_value':_value.text.trim().isEmpty ? null : num.parse(_value.text.trim()),
            'currency':_currency,'status':'draft',
          });
        },child:const Text('حفظ كمسودة')),
      ],
    ));
  }
}
