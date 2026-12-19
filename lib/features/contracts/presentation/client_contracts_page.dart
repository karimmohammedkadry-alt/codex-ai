import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:storage_client/storage_client.dart';
import '../../../core/widgets/codex_loading_skeleton.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import '../../../core/widgets/codex_page_header.dart';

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
    final policy = ref.read(accessPolicyProvider).valueOrNull;
    if (policy?.allows(CodexPermission.viewContracts) != true &&
        policy?.allows(CodexPermission.manageContracts) != true) {
      throw StateError('ليس لديك صلاحية عرض العقود');
    }
    final db = ref.read(supabaseClientProvider);
    if (db == null) throw StateError('Supabase غير متصل');
    final contracts = await db.from('client_contracts').select().order('created_at', ascending: false).limit(200);
    final canViewClients = policy?.allows(CodexPermission.viewClients) == true ||
        policy?.allows(CodexPermission.manageClients) == true;
    final clients = canViewClients
        ? await db.from('clients').select('id,full_name,company_name').order('full_name')
        : <Map<String, dynamic>>[];
    return _ContractsData(
      contracts.map((e) => Map<String,dynamic>.from(e)).toList(),
      clients.map((e) => Map<String,dynamic>.from(e)).toList(),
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
    final policy = ref.read(accessPolicyProvider).valueOrNull;
    if (policy?.allows(CodexPermission.manageContracts) != true || data.clients.isEmpty) return;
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


  Future<void> _showDocuments(Map<String, dynamic> contract, {required bool canManage}) async {
    final db = ref.read(supabaseClientProvider);
    if (db == null) return;
    Future<List<Map<String, dynamic>>> load() async {
      final rows = await db.from('contract_documents')
          .select('id,file_name,storage_path,mime_type,file_size_bytes,created_at')
          .eq('contract_id', contract['id'])
          .order('created_at', ascending: false);
      return rows.map((row) => Map<String, dynamic>.from(row)).toList();
    }
    var future = load();
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: Text('مستندات العقد: ${contract['title']}'),
            content: SizedBox(
              width: 520,
              height: 420,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (canManage)
                  FilledButton.icon(
                    onPressed: () async {
                      try {
                        final file = await FilePicker.pickFile(
                          type: FileType.custom,
                          allowedExtensions: ['pdf', 'doc', 'docx', 'png', 'jpg', 'jpeg'],
                        );
                        if (file == null) return;
                        final bytes = await file.readAsBytes();
                        if (bytes.length > 25 * 1024 * 1024) throw Exception('الحد الأقصى لحجم الملف 25 ميجابايت.');
                        final ext = (file.extension ?? '').toLowerCase();
                        final mime = switch (ext) {
                          'pdf' => 'application/pdf',
                          'doc' => 'application/msword',
                          'docx' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
                          'png' => 'image/png',
                          _ => 'image/jpeg',
                        };
                        final safeName = file.name.split('/').last.split(String.fromCharCode(92)).last.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
                        final path = '${contract['id']}/${DateTime.now().microsecondsSinceEpoch}_$safeName';
                        await db.storage.from('codex-contract-documents').uploadBinary(
                          path, bytes, fileOptions: FileOptions(contentType: mime, upsert: false),
                        );
                        try {
                          await db.from('contract_documents').insert({
                            'contract_id': contract['id'],
                            'file_name': file.name,
                            'storage_path': path,
                            'mime_type': mime,
                            'file_size_bytes': bytes.length,
                            'uploaded_by_uid': db.auth.currentUser!.id,
                          });
                        } catch (_) {
                          await db.storage.from('codex-contract-documents').remove([path]);
                          rethrow;
                        }
                        setDialogState(() => future = load());
                      } catch (error) {
                        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر رفع مستند العقد: $error')));
                      }
                    },
                    icon: const Icon(Icons.upload_file),
                    label: const Text('رفع مستند'),
                  ),
                const SizedBox(height: 10),
                Expanded(child: FutureBuilder<List<Map<String, dynamic>>>(
                  future: future,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
                    if (snapshot.hasError) return Text('تعذر تحميل المستندات: ${snapshot.error}');
                    final docs = snapshot.data ?? [];
                    if (docs.isEmpty) return const Center(child: Text('لا توجد مستندات مرفقة بهذا العقد.'));
                    return ListView.separated(
                      itemCount: docs.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final doc = docs[index];
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.description_outlined),
                          title: Text(doc['file_name']?.toString() ?? 'مستند'),
                          subtitle: Text('${((doc['file_size_bytes'] as num?)?.toInt() ?? 0) ~/ 1024} KB'),
                          trailing: IconButton(
                            tooltip: 'فتح المستند',
                            icon: const Icon(Icons.open_in_new),
                            onPressed: () async {
                              try {
                                final url = await db.storage.from('codex-contract-documents').createSignedUrl(doc['storage_path'].toString(), 300);
                                await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
                              } catch (error) {
                                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر فتح المستند: $error')));
                              }
                            },
                          ),
                        );
                      },
                    );
                  },
                )),
              ]),
            ),
            actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إغلاق'))],
          ),
        ),
      ),
    );
  }

  Future<void> _showSignatures(Map<String,dynamic> contract, {required bool canManage}) async {
    final policy = ref.read(accessPolicyProvider).valueOrNull;
    if (policy?.allows(CodexPermission.viewSignatures) != true &&
        policy?.allows(CodexPermission.manageSignatures) != true) return;
    final db = ref.read(supabaseClientProvider);
    if (db == null) return;
    List<Map<String,dynamic>> signatures;
    try {
      final rows = await db.from('contract_signatures')
          .select('id,signer_name,signer_email,signer_role,status,signature_method,provider_name,provider_reference,evidence_path,signed_at,created_at')
          .eq('contract_id', contract['id'])
          .order('created_at', ascending: false);
      signatures = rows.map((row) => Map<String,dynamic>.from(row)).toList();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر تحميل التوقيعات: $error')),
      );
      return;
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: Text('توقيعات العقد: ${contract['title']}'),
            content: SizedBox(
              width: 520,
              height: 420,
              child: Column(
                children: [
                  if (canManage) Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton.icon(
                      onPressed: () async {
                        final draft = await showDialog<Map<String,dynamic>>(
                          context: dialogContext,
                          builder: (_) => const _SignatureFormDialog(),
                        );
                        if (draft == null) return;
                        if (ref.read(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageSignatures) != true) return;
                        final uid = db.auth.currentUser?.id;
                        if (uid == null) return;
                        try {
                          final now = DateTime.now().toUtc().toIso8601String();
                          final saved = await db.from('contract_signatures').insert({
                            ...draft,
                            'contract_id': contract['id'],
                            'created_by_uid': uid,
                            'signed_at': draft['status'] == 'signed' ? now : null,
                          }).select('id,signer_name,signer_email,signer_role,status,signature_method,provider_name,provider_reference,evidence_path,signed_at,created_at').single();
                          setDialogState(() => signatures.insert(0, Map<String,dynamic>.from(saved)));
                        } catch (error) {
                          if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('تعذر حفظ سجل التوقيع: $error')),
                          );
                        }
                      },
                      icon: const Icon(Icons.draw_outlined),
                      label: const Text('تسجيل توقيع'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'هذا سجل متابعة وتوثيق داخلي. لا ينشئ توقيعًا إلكترونيًا معتمدًا ولا يغني عن مزود توقيع قانوني.',
                    style: TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: signatures.isEmpty
                        ? const Center(child: Text('لا توجد سجلات توقيع لهذا العقد.'))
                        : ListView.separated(
                            itemCount: signatures.length,
                            separatorBuilder: (_, __) => const Divider(height: 1),
                            itemBuilder: (context, index) {
                              final item = signatures[index];
                              final signedAt = DateTime.tryParse(item['signed_at']?.toString() ?? '')?.toLocal();
                              final date = signedAt == null ? 'لم يوقّع بعد' : '${signedAt.day}/${signedAt.month}/${signedAt.year}';
                              final status = item['status'] == 'signed' ? 'تم التوقيع' : item['status'] == 'declined' ? 'مرفوض' : 'قيد الانتظار';
                              final provider = (item['provider_name'] as String?)?.trim() ?? '';
                              final reference = (item['provider_reference'] as String?)?.trim() ?? '';
                              return ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: Icon(item['status'] == 'signed' ? Icons.verified_outlined : Icons.pending_outlined),
                                title: Text(item['signer_name']?.toString() ?? 'موقّع'),
                                subtitle: Text([
                                  '${item['signer_role'] ?? '—'} • $status • $date',
                                  if (provider.isNotEmpty) 'المزوّد: $provider',
                                  if (reference.isNotEmpty) 'المرجع: $reference',
                                  if ((item['evidence_path'] as String?)?.isNotEmpty == true) 'مسار الإثبات محفوظ',
                                ].join('\n')),
                                isThreeLine: true,
                                trailing: canManage ? IconButton(
                                  tooltip: 'تحديث حالة التوقيع',
                                  icon: const Icon(Icons.edit_outlined),
                                  onPressed: () async {
                                    final draft = await showDialog<Map<String,dynamic>>(
                                      context: dialogContext,
                                      builder: (_) => _SignatureFormDialog(initial: item),
                                    );
                                    if (draft == null) return;
                                    if (ref.read(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageSignatures) != true) return;
                                    try {
                                      final signedAt = draft['status'] == 'signed'
                                          ? (item['signed_at'] ?? DateTime.now().toUtc().toIso8601String())
                                          : null;
                                      await db.from('contract_signatures').update({
                                        ...draft,
                                        'signed_at': signedAt,
                                      }).eq('id', item['id']);
                                      setDialogState(() {
                                        signatures[index] = {...item, ...draft, 'signed_at': signedAt};
                                      });
                                    } catch (error) {
                                      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(content: Text('تعذر تحديث سجل التوقيع: $error')),
                                      );
                                    }
                                  },
                                ) : null,
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
            actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إغلاق'))],
          ),
        ),
      ),
    );
  }

  Future<void> _createProjectFromContract(Map<String,dynamic> contract) async {
    final policy = ref.read(accessPolicyProvider).valueOrNull;
    if (policy?.allows(CodexPermission.manageContracts) != true ||
        policy?.allows(CodexPermission.manageProjects) != true) return;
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
      await ref.read(supabaseClientProvider)!.rpc(
        'create_project_from_contract',
        params: {'p_contract_id': contract['id']},
      );
      if (!mounted) return;
      _refresh();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم إنشاء المشروع وربطه بالعقد.')));
      context.go('/projects');
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر تحويل العقد إلى مشروع: $error')));
    }
  }

  Future<void> _setStatus(Map<String,dynamic> contract) async {
    if (ref.read(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageContracts) != true) return;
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
    final access = ref.watch(accessPolicyProvider).valueOrNull;
    final canManage = access?.allows(CodexPermission.manageContracts) ?? false;
    final canCreate = canManage && (access?.allows(CodexPermission.viewClients) == true || access?.allows(CodexPermission.manageClients) == true);
    final canViewSignatures = access?.allows(CodexPermission.viewSignatures) ?? false;
    final canManageSignatures = access?.allows(CodexPermission.manageSignatures) ?? false;
    final canViewDocuments = access?.allows(CodexPermission.viewContracts) ?? false;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('عقود العملاء'), actions: [
          IconButton(onPressed: _refresh, tooltip: 'تحديث', icon: const Icon(Icons.refresh)),
        ]),
        floatingActionButton: canCreate ? FloatingActionButton.extended(
          onPressed: () async { final data = await _future; if (mounted) _create(data); },
          icon: const Icon(Icons.add), label: const Text('عقد جديد'),
        ) : null,
        body: FutureBuilder<_ContractsData>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting) return const CodexLoadingSkeleton();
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
              const CodexPageHeader(
                icon: Icons.description_outlined,
                title: 'إدارة اتفاقيات العملاء',
                subtitle: 'العقود وقيمتها وحالتها والعميل المرتبط بها.',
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
              for (final c in rows) _card(c,data,canManage,canViewSignatures,canManageSignatures,canViewDocuments),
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

  Widget _card(Map<String,dynamic> c,_ContractsData data,bool canManage,bool canViewSignatures,bool canManageSignatures,bool canViewDocuments) {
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
        if (canManage || canViewDocuments)
          TextButton.icon(
            onPressed: () => _showDocuments(c, canManage: canManage),
            icon: const Icon(Icons.folder_open_outlined, size: 18),
            label: const Text('المستندات'),
          ),
        if (canViewSignatures || canManageSignatures)
          TextButton.icon(
            onPressed: () => _showSignatures(c, canManage: canManageSignatures),
            icon: const Icon(Icons.draw_outlined,size:18),
            label: const Text('التوقيعات'),
          ),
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


class _SignatureFormDialog extends StatefulWidget {
  const _SignatureFormDialog({this.initial});
  final Map<String,dynamic>? initial;
  @override
  State<_SignatureFormDialog> createState() => _SignatureFormDialogState();
}

class _SignatureFormDialogState extends State<_SignatureFormDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _role = TextEditingController(text: 'ممثل العميل');
  final _provider = TextEditingController();
  final _reference = TextEditingController();
  final _evidence = TextEditingController();
  late String _status;
  late String _method;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _name.text = initial?['signer_name']?.toString() ?? '';
    _email.text = initial?['signer_email']?.toString() ?? '';
    _role.text = initial?['signer_role']?.toString() ?? 'ممثل العميل';
    _provider.text = initial?['provider_name']?.toString() ?? '';
    _reference.text = initial?['provider_reference']?.toString() ?? '';
    _evidence.text = initial?['evidence_path']?.toString() ?? '';
    _status = initial?['status']?.toString() ?? 'pending';
    _method = initial?['signature_method']?.toString() ?? 'manual';
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _role.dispose();
    _provider.dispose();
    _reference.dispose();
    _evidence.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        title: Text(widget.initial == null ? 'تسجيل حالة توقيع' : 'تحديث سجل التوقيع'),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: _name,
                    decoration: const InputDecoration(labelText: 'اسم الموقّع'),
                    validator: (value) => value == null || value.trim().length < 2 ? 'أدخل اسم الموقّع' : null,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(labelText: 'البريد الإلكتروني (اختياري)'),
                    validator: (value) {
                      final email = value?.trim() ?? '';
                      if (email.isNotEmpty && !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
                        return 'أدخل بريدًا إلكترونيًا صحيحًا';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _role,
                    decoration: const InputDecoration(labelText: 'صفة الموقّع'),
                    validator: (value) => value == null || value.trim().length < 2 ? 'أدخل صفة الموقّع' : null,
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: _status,
                    decoration: const InputDecoration(labelText: 'حالة التوقيع'),
                    items: const [
                      DropdownMenuItem(value: 'pending', child: Text('بانتظار التوقيع')),
                      DropdownMenuItem(value: 'signed', child: Text('تم التوقيع')),
                      DropdownMenuItem(value: 'declined', child: Text('رفض التوقيع')),
                    ],
                    onChanged: (value) => setState(() => _status = value ?? 'pending'),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: _method,
                    decoration: const InputDecoration(labelText: 'طريقة التوقيع'),
                    items: const [
                      DropdownMenuItem(value: 'manual', child: Text('يدوي / ورقي')),
                      DropdownMenuItem(value: 'external_provider', child: Text('منصة توقيع خارجية')),
                    ],
                    onChanged: (value) => setState(() => _method = value ?? 'manual'),
                  ),
                  if (_method == 'external_provider') ...[
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _provider,
                      decoration: const InputDecoration(labelText: 'اسم منصة التوقيع'),
                      validator: (value) => _method == 'external_provider' && (value == null || value.trim().isEmpty) ? 'اكتب اسم المنصة' : null,
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _reference,
                      decoration: const InputDecoration(labelText: 'رقم / مرجع العملية'),
                      validator: (value) => _method == 'external_provider' && (value == null || value.trim().isEmpty) ? 'اكتب مرجع العملية' : null,
                    ),
                  ],
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _evidence,
                    decoration: const InputDecoration(labelText: 'مسار ملف الإثبات (اختياري)'),
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () {
              if (!_formKey.currentState!.validate()) return;
              Navigator.pop(context, <String,dynamic>{
                'signer_name': _name.text.trim(),
                'signer_email': _email.text.trim().isEmpty ? null : _email.text.trim(),
                'signer_role': _role.text.trim(),
                'status': _status,
                'signature_method': _method,
                'provider_name': _provider.text.trim().isEmpty ? null : _provider.text.trim(),
                'provider_reference': _reference.text.trim().isEmpty ? null : _reference.text.trim(),
                'evidence_path': _evidence.text.trim().isEmpty ? null : _evidence.text.trim(),
              });
            },
            child: Text(widget.initial == null ? 'حفظ سجل التوقيع' : 'حفظ التعديلات'),
          ),
        ],
      ),
    );
  }
}
