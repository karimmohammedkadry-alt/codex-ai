import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import '../../../core/localization/codex_localization.dart';
import 'package:file_picker/file_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:storage_client/storage_client.dart';
import '../../../core/widgets/codex_loading_skeleton.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import '../../attendance/presentation/attendance_cairo_business_date_provider.dart';
import 'contract_draft_pdf_builder.dart';

class ClientContractsPage extends ConsumerStatefulWidget {
  const ClientContractsPage({super.key});
  @override
  ConsumerState<ClientContractsPage> createState() => _ClientContractsPageState();
}

class _ClientContractsPageState extends ConsumerState<ClientContractsPage> {
  late Future<_ContractsData> _future;
  String _filter = 'all';
  static const statuses = {
    'draft': 'مسودة', 'pending_review': 'قيد المراجعة',
    'active': 'نشط', 'expired': 'منتهي', 'terminated': 'موقوف',
  };

  @override
  void initState() { super.initState(); _future = _load(); }

  Future<_ContractsData> _load() async {
    final policy = await ref.read(accessPolicyProvider.future);
    if (policy?.allows(CodexPermission.viewContracts) != true &&
        policy?.allows(CodexPermission.manageContracts) != true) {
      throw StateError(codexText(context, 'ليس لديك صلاحية عرض العقود'));
    }
    final db = ref.read(supabaseClientProvider);
    if (db == null) throw StateError(codexText(context, 'تعذر الاتصال بالخدمة'));
    Future<List<Map<String, dynamic>>> loadPagedRows({
      required String table,
      required String columns,
      required String orderBy,
      required bool ascending,
    }) async {
      const pageSize = 500;
      final rows = <Map<String, dynamic>>[];
      for (var offset = 0;; offset += pageSize) {
        final page = await db
            .from(table)
            .select(columns)
            .order(orderBy, ascending: ascending)
            .order('id', ascending: true)
            .range(offset, offset + pageSize - 1);
        rows.addAll(page.map((row) => Map<String, dynamic>.from(row)));
        if (page.length < pageSize) break;
      }
      return rows;
    }

    final contracts = await loadPagedRows(
      table: 'client_contracts',
      columns: '*',
      orderBy: 'created_at',
      ascending: false,
    );
    // Client SELECT is governed by viewClients; manageClients alone does not grant reads.
    final canViewClients = policy?.allows(CodexPermission.viewClients) == true;
    final clients = canViewClients
        ? await loadPagedRows(
            table: 'clients',
            columns: 'id,full_name,company_name',
            orderBy: 'full_name',
            ascending: true,
          )
        : <Map<String, dynamic>>[];
    return _ContractsData(contracts, clients);
  }

  void _refresh() {
    if (!mounted) return;
    setState(() => _future = _load());
  }

  String _clientName(_ContractsData data, String? id) {
    for (final c in data.clients) {
      if (c['id'] == id) {
        final company = (c['company_name'] as String?)?.trim();
        return company?.isNotEmpty == true ? company! : c['full_name'] as String? ?? codexText(context, 'عميل');
      }
    }
    return codexText(context, 'عميل غير معروف');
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
      final inserted = await db.from('client_contracts').insert({...values, 'created_by_uid': uid}).select('id').maybeSingle();
      if (inserted == null) {
        throw StateError('لم يتم إنشاء العقد؛ تحقق من الصلاحيات وحاول مرة أخرى.');
      }
      _refresh();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تم إنشاء العقد كمسودة'))));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر إنشاء العقد. تحقق من بيانات العقد والصلاحيات وحاول مرة أخرى.'))));
    }
  }


  Future<void> _showDocuments(Map<String, dynamic> contract, {required bool canManage}) async {
    final db = ref.read(supabaseClientProvider);
    if (db == null) return;
    Future<List<Map<String, dynamic>>> load() async {
      Future<List<dynamic>> loadPagedDocuments(String columns) async {
        const pageSize = 500;
        final rows = <dynamic>[];
        for (var offset = 0;; offset += pageSize) {
          final page = await db.from('contract_documents')
              .select(columns)
              .eq('contract_id', contract['id'])
              .order('created_at', ascending: false)
              .order('id', ascending: true)
              .range(offset, offset + pageSize - 1);
          rows.addAll(page);
          if (page.length < pageSize) break;
        }
        return rows;
      }

      List<dynamic> rows;
      var versioningAvailable = true;
      try {
        rows = await loadPagedDocuments(
          'id,file_name,storage_path,mime_type,file_size_bytes,uploaded_by_uid,created_at,version_group_id,version_number,previous_version_id,is_current',
        );
      } catch (_) {
        // Keep legacy document access working when version columns are absent.
        versioningAvailable = false;
        rows = await loadPagedDocuments(
          'id,file_name,storage_path,mime_type,file_size_bytes,uploaded_by_uid,created_at',
        );
      }
      final documents = rows.map((row) {
        final document = Map<String, dynamic>.from(row);
        document['_versioning_enabled'] = versioningAvailable;
        document['version_number'] ??= 1;
        document['is_current'] ??= true;
        return document;
      }).toList();
      final canViewTeam = ref.read(accessPolicyProvider).valueOrNull
              ?.allows(CodexPermission.viewTeam) == true;
      if (canViewTeam && documents.isNotEmpty) {
        final uploaderIds = documents
            .map((document) => document['uploaded_by_uid'] as String?)
            .whereType<String>()
            .toSet()
            .toList();
        if (uploaderIds.isNotEmpty) {
          try {
            final names = <String, String>{};
            const batchSize = 200;
            for (var offset = 0; offset < uploaderIds.length; offset += batchSize) {
              final ids = uploaderIds.skip(offset).take(batchSize).toList();
              final people = await db
                  .from('chat_contacts')
                  .select('firebase_uid,full_name,username')
                  .inFilter('firebase_uid', ids);
              for (final person in people) {
                names[person['firebase_uid'] as String] =
                    (person['full_name'] as String?)?.trim().isNotEmpty == true
                        ? (person['full_name'] as String).trim()
                        : (person['username'] as String? ?? codexText(context, 'موظف'));
              }
            }
            for (final document in documents) {
              document['uploaded_by_name'] = names[document['uploaded_by_uid']];
            }
          } catch (_) {
            // Document access must not fail if the viewer cannot read the team directory.
          }
        }
      }
      return documents;
    }
    var future = load();

    Future<void> uploadDocument({
      required BuildContext dialogContext,
      required StateSetter setDialogState,
      Map<String, dynamic>? previousVersion,
    }) async {
      try {
        final file = await FilePicker.pickFile(
          type: FileType.custom,
          allowedExtensions: ['pdf', 'doc', 'docx', 'png', 'jpg', 'jpeg'],
        );
        if (file == null || !dialogContext.mounted) return;
        final bytes = await file.readAsBytes();
        if (!dialogContext.mounted) return;
        if (bytes.isEmpty || bytes.length > 25 * 1024 * 1024) {
          throw Exception(codexText(context, 'الملف فارغ أو يتجاوز الحد الأقصى لحجم 25 ميجابايت.'));
        }
        final ext = (file.extension ?? '').toLowerCase();
        final mime = switch (ext) {
          'pdf' => 'application/pdf',
          'doc' => 'application/msword',
          'docx' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
          'png' => 'image/png',
          _ => 'image/jpeg',
        };
        final safeName = file.name.split('/').last
            .split(String.fromCharCode(92)).last
            .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
        final path = '${contract['id']}/${DateTime.now().microsecondsSinceEpoch}_$safeName';
        await db.storage.from('codex-contract-documents').uploadBinary(
          path, bytes, fileOptions: FileOptions(contentType: mime, upsert: false),
        );
        if (!dialogContext.mounted) {
          await db.storage.from('codex-contract-documents').remove([path]);
          return;
        }
        try {
          final inserted = await db.from('contract_documents').insert({
            'contract_id': contract['id'],
            'file_name': file.name,
            'storage_path': path,
            'mime_type': mime,
            'file_size_bytes': bytes.length,
            'uploaded_by_uid': db.auth.currentUser!.id,
            if (previousVersion != null) 'previous_version_id': previousVersion['id'],
          }).select('id').maybeSingle();
          if (inserted == null) {
            throw StateError('لم يتم حفظ سجل مستند العقد.');
          }
        } catch (_) {
          await db.storage.from('codex-contract-documents').remove([path]);
          rethrow;
        }
        if (dialogContext.mounted) {
          setDialogState(() => future = load());
        }
      } catch (error) {
        if (mounted && dialogContext.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(codexText(context, 'تعذر رفع مستند العقد. تحقق من نوع الملف وحجمه والصلاحيات.'))),
          );
        }
      }
    }

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => Directionality(
          textDirection: Directionality.of(context),
          child: AlertDialog(
            title: Text(codexText(context, 'مستندات العقد: ${contract['title']}')),
            content: SizedBox(
              width: MediaQuery.sizeOf(context).width < 600 ? MediaQuery.sizeOf(context).width * .78 : 520,
              height: 420,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (canManage)
                  FilledButton.icon(
                    onPressed: () => uploadDocument(dialogContext: dialogContext, setDialogState: setDialogState),
                    icon: const Icon(Icons.upload_file),
                    label: Text(codexText(context, 'رفع مستند')),
                  ),
                const SizedBox(height: 10),
                Expanded(child: FutureBuilder<List<Map<String, dynamic>>>(
                  future: future,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
                    if (snapshot.hasError) return Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(codexText(context, 'تعذر تحميل المستندات. راجع اتصال الإنترنت وحاول مرة أخرى.')),
                          TextButton.icon(
                            onPressed: () => setDialogState(() => future = load()),
                            icon: const Icon(Icons.refresh),
                            label: Text(codexText(context, 'إعادة المحاولة')),
                          ),
                        ],
                      ),
                    );
                    final docs = snapshot.data ?? [];
                    if (docs.isEmpty) return Center(child: Text(codexText(context, 'لا توجد مستندات مرفقة بهذا العقد.')));
                    return ListView.separated(
                      itemCount: docs.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final doc = docs[index];
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.description_outlined),
                          title: Text(doc['file_name']?.toString() ?? codexText(context, 'مستند')),
                          subtitle: Text(
                            [
                              '${((doc['file_size_bytes'] as num?)?.toInt() ?? 0) ~/ 1024} KB',
                              codexText(context, 'الإصدار ${doc['version_number'] ?? 1}'),
                              codexText(context, doc['is_current'] == true ? 'الإصدار الحالي' : 'إصدار سابق'),
                              codexText(context, _documentTimestampLabel(doc['created_at'])),
                              if ((doc['uploaded_by_name'] as String?)?.isNotEmpty == true)
                                codexText(context, 'بواسطة: ${doc['uploaded_by_name']}'),
                            ].join(' • '),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: codexText(context, 'فتح المستند'),
                                icon: const Icon(Icons.open_in_new),
                                onPressed: () async {
                                  try {
                                    final url = await db.storage.from('codex-contract-documents')
                                        .createSignedUrl(doc['storage_path'].toString(), 300);
                                    await db.rpc('log_codex_contract_document_access', params: {
                                      'p_document_id': doc['id'],
                                    });
                                    final launched = await launchUrl(
                                      Uri.parse(url),
                                      mode: LaunchMode.externalApplication,
                                    );
                                    if (!launched) {
                                      throw StateError(codexText(context, 'تعذر فتح تطبيق عرض المستند.'));
                                    }
                                  } catch (error) {
                                    if (mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(content: Text(codexText(context, 'تعذر فتح المستند. تحقق من صلاحية الوصول وحاول مرة أخرى.'))),
                                      );
                                    }
                                  }
                                },
                              ),
                              if (canManage && doc['_versioning_enabled'] == true && doc['is_current'] == true)
                                IconButton(
                                  tooltip: codexText(context, 'رفع إصدار جديد'),
                                  icon: const Icon(Icons.upload_file),
                                  onPressed: () => uploadDocument(
                                    dialogContext: dialogContext,
                                    setDialogState: setDialogState,
                                    previousVersion: doc,
                                  ),
                                ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                )),
              ]),
            ),
            actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(codexText(context, 'إغلاق')))],
          ),
        ),
      ),
    );
  }

  Future<void> _shareContractDraftPdf(Map<String, dynamic> contract, _ContractsData data) async {
    Map<String, dynamic>? client;
    for (final row in data.clients) {
      if (row['id'] == contract['client_id']) { client = row; break; }
    }
    final clientName = client?['company_name']?.toString().trim().isNotEmpty == true
        ? client!['company_name'].toString()
        : client?['full_name']?.toString() ?? 'عميل غير معروف';
    try {
      final businessDate = await ref.read(attendanceCairoBusinessDateProvider.future);
      final bytes = await buildCodexContractDraftPdf(
        contract: contract,
        clientName: clientName,
        issueDate: businessDate.toIso8601String().substring(0, 10),
      );
      final rawName = contract['contract_number']?.toString().trim().isNotEmpty == true
          ? contract['contract_number'].toString()
          : contract['id']?.toString() ?? 'draft';
      final safeName = rawName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
      await Printing.sharePdf(bytes: bytes, filename: 'CODEX-CONTRACT-$safeName.pdf');
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(codexText(context, 'تعذر إنشاء أو مشاركة مسودة العقد. حاول مرة أخرى.'))),
        );
      }
    }
  }

  Future<void> _createProjectFromContract(Map<String,dynamic> contract) async {
    final policy = ref.read(accessPolicyProvider).valueOrNull;
    if (policy?.allows(CodexPermission.manageContracts) != true ||
        policy?.allows(CodexPermission.manageProjects) != true) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: Directionality.of(context),
        child: AlertDialog(
          title: Text(codexText(context, 'تحويل العقد إلى مشروع؟')),
          content: Text(codexText(context, 'سيتم إنشاء مشروع داخلي باسم «${contract['title']}» وربطه بالعقد، مع إنشاء مراحل المشروع الافتراضية.')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(codexText(context, 'إلغاء'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(codexText(context, 'إنشاء المشروع'))),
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
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تم إنشاء المشروع وربطه بالعقد.'))));
      context.go('/projects');
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر تحويل العقد إلى مشروع. تأكد من تفعيل العقد وصلاحيات العقود والمشروعات، وصلاحية إدارة المالية إذا كانت هناك فاتورة مسودة مرتبطة به.'))));
    }
  }

  Future<void> _setStatus(Map<String,dynamic> contract) async {
    if (ref.read(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageContracts) != true) return;
    final current = contract['status'] as String? ?? 'draft';
    final allowedNext = switch (current) {
      'draft' => const ['pending_review', 'terminated'],
      'pending_review' => const ['draft', 'active', 'terminated'],
      'active' => const ['expired', 'terminated'],
      _ => const <String>[],
    };
    if (allowedNext.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(codexText(context, 'لا توجد انتقالات متاحة لحالة العقد الحالية.'))),
      );
      return;
    }
    String? selectedStatus;
    final next = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => Directionality(
          textDirection: Directionality.of(context),
          child: AlertDialog(
            title: Text(codexText(context, 'تغيير حالة العقد')),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: allowedNext.map((status) => RadioListTile<String>(
                value: status,
                groupValue: selectedStatus,
                title: Text(statuses[status] ?? status),
                onChanged: (value) => setDialogState(() => selectedStatus = value),
              )).toList(),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: Text(codexText(context, 'إلغاء'))),
              FilledButton(
                onPressed: selectedStatus == null ? null : () => Navigator.pop(ctx, selectedStatus),
                child: Text(codexText(context, 'تأكيد التغيير')),
              ),
            ],
          ),
        ),
      ),
    );
    if (next == null || !mounted) return;
    try {
      final updated = await ref.read(supabaseClientProvider)!.from('client_contracts').update({
        'status': next, 'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', contract['id']).select('id').maybeSingle();
      if (updated == null) {
        throw StateError('لم يتم تحديث حالة العقد؛ قد لا تملك الصلاحية أو أن العقد لم يعد موجودًا.');
      }
      if (!mounted) return;
      _refresh();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر تحديث العقد. تحقق من البيانات والصلاحيات وحاول مرة أخرى.'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final access = ref.watch(accessPolicyProvider).valueOrNull;
    final canManage = access?.allows(CodexPermission.manageContracts) ?? false;
    // The contract form needs a readable client directory, not merely client-management rights.
    final canCreate = canManage && (access?.allows(CodexPermission.viewClients) ?? false);
    final canViewDocuments = access?.allows(CodexPermission.viewContracts) ?? false;
    final canCreateProject = canManage &&
        (access?.allows(CodexPermission.manageProjects) ?? false);
    return Directionality(
      textDirection: Directionality.of(context),
      child: Scaffold(
        appBar: AppBar(title: Text(codexText(context, 'عقود العملاء')), actions: [
          IconButton(onPressed: _refresh, tooltip: codexText(context, 'تحديث'), icon: const Icon(Icons.refresh)),
        ]),
        floatingActionButton: canCreate ? FloatingActionButton.extended(
          onPressed: () async {
            try {
              final data = await _future;
              if (mounted) _create(data);
            } catch (_) {
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(codexText(context, 'تعذر تحميل بيانات العملاء اللازمة لإنشاء العقد. أعد تحميل الصفحة وحاول مرة أخرى.'))),
                );
              }
            }
          },
          icon: const Icon(Icons.add), label: Text(codexText(context, 'عقد جديد')),
        ) : null,
        body: FutureBuilder<_ContractsData>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting) return const CodexLoadingSkeleton();
            if (snap.hasError) return Center(child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.description_outlined, size: 42),
                Text(codexText(context, 'تعذر تحميل العقود')),
                Text(codexText(context, 'تحقق من اتصالك بالإنترنت وحاول تحميل العقود مرة أخرى.'), textAlign: TextAlign.center),
                TextButton(onPressed: _refresh, child: Text(codexText(context, 'إعادة المحاولة'))),
              ]),
            ));
            final data = snap.data!;
            final all = data.contracts;
            final rows = _filter == 'all' ? all : all.where((e) => e['status'] == _filter).toList();
            final active = all.where((e) => e['status'] == 'active').length;
            return ListView(padding: const EdgeInsets.fromLTRB(16,16,16,96), children: [
              const _ContractsHero(),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: _Metric(codexText(context, 'كل العقود'),all.length)),
                const SizedBox(width: 8),
                Expanded(child: _Metric(codexText(context, 'نشطة'),active)),
                ]),
              const SizedBox(height: 14),
              SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
                _chip('all',codexText(context, 'الكل')),
                for (final e in statuses.entries) _chip(e.key,codexText(context, e.value)),
              ])),
              const SizedBox(height: 8),
              if (rows.isEmpty) Padding(
                padding: const EdgeInsets.symmetric(vertical: 40),
                child: Center(child: Text(codexText(context, 'لا توجد عقود مسجلة حتى الآن'))),
              ),
              for (final c in rows) _card(c,data,canManage,canViewDocuments,canCreateProject),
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

  Widget _card(Map<String,dynamic> c,_ContractsData data,bool canManage,bool canViewDocuments,bool canCreateProject) {
    final status = c['status'] as String? ?? 'draft';
    final color = status == 'active' ? Colors.green : status == 'pending_review' ? Colors.orange :
      (status == 'expired' || status == 'terminated') ? Colors.red : Colors.blueGrey;
    final value = c['contract_value'];
    return Card(
      margin: const EdgeInsets.only(bottom: 11),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(width: 40, height: 40, decoration: BoxDecoration(color: color.withOpacity(.09), borderRadius: BorderRadius.circular(12)), child: Icon(Icons.description_outlined, color: color)),
            const SizedBox(width: 11),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c['title'] as String? ?? codexText(context, 'بدون عنوان'), maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
              const SizedBox(height: 4),
              Text(_clientName(data,c['client_id'] as String?), style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ])),
            const SizedBox(width: 8),
            Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5), decoration: BoxDecoration(color: color.withOpacity(.09), borderRadius: BorderRadius.circular(20)), child: Text(codexText(context, statuses[status] ?? status), style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w900))),
          ]),
          const SizedBox(height: 13),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if ((c['contract_number'] as String?)?.isNotEmpty == true) _ContractInfoPill(label: codexText(context, 'رقم العقد'), value: c['contract_number'].toString()),
            if (value != null) _ContractInfoPill(label: codexText(context, 'قيمة العقد'), value: '$value ${c['currency'] ?? 'EGP'}'),
          ]),
          if ((c['description'] as String?)?.isNotEmpty == true) ...[
            const SizedBox(height: 10),
            Text(c['description'] as String, maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.45)),
          ],
          if (canManage || canViewDocuments || canCreateProject || c['project_id'] != null) ...[
            const SizedBox(height: 12),
            Divider(height: 1, color: Theme.of(context).dividerColor),
            const SizedBox(height: 8),
            Wrap(alignment: WrapAlignment.start, spacing: 7, runSpacing: 6, children: [
              if (canManage || canViewDocuments)
                TextButton.icon(
                  onPressed: () => _shareContractDraftPdf(c, data),
                  icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                  label: Text(codexText(context, 'تصدير مسودة PDF')),
                ),
              if (canManage || canViewDocuments)
                TextButton.icon(
                  onPressed: () => _showDocuments(c, canManage: canManage),
                  icon: const Icon(Icons.folder_open_outlined, size: 18),
                  label: Text(codexText(context, 'المستندات')),
                ),
              if (canManage)
                TextButton.icon(onPressed: () => _setStatus(c), icon: const Icon(Icons.sync_alt,size:18), label: Text(codexText(context, 'تغيير الحالة'))),
              if (canCreateProject && status == 'active' && c['project_id'] == null)
                FilledButton.tonalIcon(onPressed: () => _createProjectFromContract(c), icon: const Icon(Icons.account_tree_outlined,size:18), label: Text(codexText(context, 'إنشاء مشروع'))),
              if (c['project_id'] != null)
                TextButton.icon(onPressed: () => context.go('/projects'), icon: const Icon(Icons.open_in_new,size:18), label: Text(codexText(context, 'عرض المشروع'))),
            ]),
          ],
        ]),
      ),
    );
  }
}

String _documentTimestampLabel(dynamic value) {
  final date = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
  if (date == null) return 'تاريخ الرفع غير متاح';
  final day = date.day.toString().padLeft(2, '0');
  final month = date.month.toString().padLeft(2, '0');
  final hour = date.hour.toString().padLeft(2, '0');
  final minute = date.minute.toString().padLeft(2, '0');
  return 'رُفع $day/$month/${date.year} • $hour:$minute';
}


class _ContractInfoPill extends StatelessWidget {
  const _ContractInfoPill({required this.label, required this.value});
  final String label, value;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest.withOpacity(.42), borderRadius: BorderRadius.circular(10)),
    child: Text('$label: $value', style: Theme.of(context).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w700)),
  );
}

class _ContractsData {
  const _ContractsData(this.contracts,this.clients);
  final List<Map<String,dynamic>> contracts,clients;
}
class _Metric extends StatelessWidget {
  const _Metric(this.label, this.value);
  final String label;
  final int value;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(13),
    decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(15), border: Border.all(color: Theme.of(context).dividerColor.withOpacity(.7))),
    child: Row(children: [
      Container(width: 36, height: 36, decoration: BoxDecoration(color: Theme.of(context).colorScheme.primary.withOpacity(.09), borderRadius: BorderRadius.circular(11)), child: Icon(Icons.description_outlined, color: Theme.of(context).colorScheme.primary, size: 19)),
      const SizedBox(width: 10),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('$value', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
      ])),
    ]),
  );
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
    return Directionality(textDirection:Directionality.of(context),child:AlertDialog(
      title: Text(codexText(context, 'إنشاء عقد عميل')),
      content: SizedBox(width: MediaQuery.sizeOf(context).width < 540 ? MediaQuery.sizeOf(context).width * .78 : 460,child:SingleChildScrollView(child:Form(
        key:_form,child:Column(mainAxisSize:MainAxisSize.min,children:[
          TextFormField(controller:_title,decoration:InputDecoration(labelText:codexText(context, 'عنوان العقد')),
            validator:(v)=>v == null || v.trim().isEmpty ? codexText(context, 'اكتب عنوان العقد') : null),
          const SizedBox(height:10),
          DropdownButtonFormField<String>(initialValue:_clientId,isExpanded:true,
            decoration:InputDecoration(labelText:codexText(context, 'العميل')),
            items:widget.clients.map((c){
              final company=(c['company_name'] as String?)?.trim();
              final name=company?.isNotEmpty == true ? company! : c['full_name'] as String;
              return DropdownMenuItem(value:c['id'] as String,child:Text(name,overflow:TextOverflow.ellipsis));
            }).toList(),
            onChanged:(v)=>setState(() { _clientId=v; }),
            validator:(v)=>v == null ? codexText(context, 'اختر العميل') : null),
          const SizedBox(height:10),
          TextFormField(controller:_number,decoration:InputDecoration(labelText:codexText(context, 'رقم العقد (اختياري)'))),
          const SizedBox(height:10),
          TextFormField(controller:_description,minLines:2,maxLines:4,decoration:InputDecoration(labelText:codexText(context, 'وصف ونطاق الاتفاق'),border:const OutlineInputBorder())),
          const SizedBox(height:10),
          TextFormField(controller:_value,keyboardType:const TextInputType.numberWithOptions(decimal:true),
            decoration:InputDecoration(labelText:codexText(context, 'قيمة العقد (اختياري)')),
            validator:(v){if(v == null || v.trim().isEmpty)return null;final n=num.tryParse(v.trim());return n == null || n < 0 ? codexText(context, 'أدخل قيمة صحيحة') : null;}),
          const SizedBox(height:10),
          DropdownButtonFormField<String>(initialValue:_currency,decoration:InputDecoration(labelText:codexText(context, 'العملة')),
            items:[DropdownMenuItem(value:'EGP',child:Text(codexText(context, 'جنيه مصري EGP'))),DropdownMenuItem(value:'USD',child:Text(codexText(context, 'دولار USD'))),DropdownMenuItem(value:'SAR',child:Text(codexText(context, 'ريال سعودي SAR')))],
            onChanged:(v)=>setState(()=>_currency=v ?? 'EGP')),
        ]),
      ))),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(context),child:Text(codexText(context, 'إلغاء'))),
        FilledButton(onPressed:(){
          if(!_form.currentState!.validate())return;
          Navigator.pop(context,{
            'title':_title.text.trim(),'client_id':_clientId,
            'contract_number':_number.text.trim().isEmpty ? null : _number.text.trim(),
            'description':_description.text.trim().isEmpty ? null : _description.text.trim(),
            'contract_value':_value.text.trim().isEmpty ? null : num.parse(_value.text.trim()),
            'currency':_currency,'status':'draft',
          });
        },child:Text(codexText(context, 'حفظ كمسودة'))),
      ],
    ));
  }
}


class _ContractsHero extends StatelessWidget {
  const _ContractsHero();
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: theme.colorScheme.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: theme.dividerColor.withOpacity(.7))),
      child: Row(children: [
        Container(width: 48, height: 48, decoration: BoxDecoration(color: theme.colorScheme.primary.withOpacity(.09), borderRadius: BorderRadius.circular(14)), child: Icon(Icons.verified_user_outlined, color: theme.colorScheme.primary, size: 24)),
        const SizedBox(width: 13),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(codexText(context, 'مركز العمليات / الاتفاقيات'), style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.primary, fontWeight: FontWeight.w900, letterSpacing: .5)),
          const SizedBox(height: 4),
          Text(codexText(context, 'عقود واتفاقيات العملاء'), style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
          const SizedBox(height: 4),
          Text(codexText(context, 'تابع حالة الاتفاقيات وقيمتها ومستنداتها، من المسودة والمراجعة وحتى التفعيل والإغلاق.'), style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant, height: 1.5)),
        ])),
      ]),
    );
  }
}
