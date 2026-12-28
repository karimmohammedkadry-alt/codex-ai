import '../../../core/localization/codex_localization.dart';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import '../../../core/theme/codex_theme.dart';
import '../../../core/widgets/codex_loading_skeleton.dart';
import '../../../core/widgets/codex_page_header.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import '../../../core/utils/uuid.dart';
import '../../attendance/presentation/attendance_cairo_business_date_provider.dart';
import 'sales_activity_page.dart';
import 'quotation_pdf_builder.dart';

class SalesPipelinePage extends ConsumerStatefulWidget {
  const SalesPipelinePage({super.key});
  @override
  ConsumerState<SalesPipelinePage> createState() => _SalesPipelinePageState();
}

class _SalesPipelinePageState extends ConsumerState<SalesPipelinePage> with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  late Future<_SalesSnapshot> _future;
  final TextEditingController _opportunitySearch = TextEditingController();
  static const _stages = {
    'lead': 'عميل محتمل', 'qualified': 'مؤهل', 'proposal': 'عرض سعر',
    'negotiation': 'تفاوض', 'won': 'تم البيع', 'lost': 'خسارة',
  };
  static const _quoteStatuses = {
    'draft': 'مسودة', 'sent': 'مرسل', 'accepted': 'مقبول',
    'rejected': 'مرفوض', 'expired': 'منتهي',
  };

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _future = _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    _opportunitySearch.dispose();
    super.dispose();
  }

  Future<_SalesSnapshot> _load() async {
    final policy = await ref.read(accessPolicyProvider.future);
    if (policy?.allows(CodexPermission.viewSales) != true &&
        policy?.allows(CodexPermission.manageSales) != true &&
        policy?.allows(CodexPermission.createOwnSales) != true) {
      throw StateError('لا تملك صلاحية عرض بيانات المبيعات');
    }
    final db = ref.read(supabaseClientProvider);
    if (db == null) throw StateError('تعذر الاتصال بالخدمة');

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

    final opportunities = await loadPagedRows(
      table: 'sales_opportunities',
      columns: '*',
      orderBy: 'updated_at',
      ascending: false,
    );
    final quotations = await loadPagedRows(
      table: 'sales_quotations',
      columns: '*',
      orderBy: 'created_at',
      ascending: false,
    );
    final quotationItems = <String, List<Map<String, dynamic>>>{};
    if (quotations.isNotEmpty) {
      try {
        for (var offset = 0; offset < quotations.length; offset += 100) {
          final quoteIds = quotations
              .skip(offset)
              .take(100)
              .map((quote) => quote['id'])
              .toList();
          final itemRows = await db
              .from('sales_quotation_items')
              .select('id,quotation_id,description,quantity,unit_price,line_total')
              .inFilter('quotation_id', quoteIds)
              .order('created_at', ascending: true);
          for (final raw in itemRows) {
            final item = Map<String, dynamic>.from(raw);
            final quoteId = item['quotation_id']?.toString();
            if (quoteId != null) {
              quotationItems.putIfAbsent(quoteId, () => []).add(item);
            }
          }
        }
      } catch (_) {
        // Keep the sales pipeline available if PDF-only item enrichment fails.
      }
    }
    // Client names and selectors enrich the pipeline but are not its core data.
    // A client-directory query failure must not hide opportunities or quotations.
    List<Map<String, dynamic>> clients = [];
    if (policy?.allows(CodexPermission.viewClients) == true) {
      try {
        clients = await loadPagedRows(
          table: 'clients',
          columns: 'id,full_name,company_name',
          orderBy: 'full_name',
          ascending: true,
        );
      } catch (_) {
        // Keep the sales workspace available without client-name enrichment.
      }
    }
    final canViewEmployeeDirectory =
        policy?.allows(CodexPermission.viewChat) == true ||
        policy?.allows(CodexPermission.assignClients) == true;
    // Employee names are optional enrichment for assignment controls.
    // A chat-directory RLS/network failure must not block the sales pipeline.
    List<Map<String, dynamic>> employees = [];
    if (canViewEmployeeDirectory) {
      try {
        const pageSize = 500;
        var offset = 0;
        while (true) {
          final page = await db.from('chat_contacts')
              .select('firebase_uid,full_name,username,role,job_title,department')
              .order('firebase_uid')
              .range(offset, offset + pageSize - 1);
          employees.addAll(page.map((row) => Map<String, dynamic>.from(row)));
          if (page.length < pageSize) break;
          offset += page.length;
        }
      } catch (_) {
        // Keep opportunities and quotations available without employee labels.
      }
    }

    return _SalesSnapshot(opportunities, quotations, clients, employees, quotationItems);
  }

  Future<bool> _allows(CodexPermission permission) async {
    final policy = await ref.read(accessPolicyProvider.future);
    return policy?.allows(permission) == true;
  }

  void _refresh() {
    if (!mounted) return;
    setState(() => _future = _load());
  }

  String _clientName(_SalesSnapshot data, String? id) {
    for (final c in data.clients) {
      if (c['id'] == id) {
        final company = (c['company_name'] as String? ?? '').trim();
        return company.isNotEmpty ? company : (c['full_name'] as String? ?? 'عميل');
      }
    }
    return 'عميل غير معروف';
  }

  String _employeeName(_SalesSnapshot data, String? uid) {
    for (final employee in data.employees) {
      if (employee['firebase_uid'] == uid) {
        return (employee['full_name'] as String?) ??
            (employee['username'] as String?) ??
            'موظف';
      }
    }
    return 'غير محدد';
  }

  Future<void> _addOpportunity(_SalesSnapshot data) async {
    final canManage = await _allows(CodexPermission.manageSales);
    final canCreateOwn = await _allows(CodexPermission.createOwnSales);
    if (!mounted) return;
    if (!canManage && !canCreateOwn) {
      if (mounted) _message('لا تملك صلاحية إنشاء فرص البيع.');
      return;
    }
    final db = ref.read(supabaseClientProvider);
    final uid = db?.auth.currentUser?.id;
    if (db == null || uid == null || data.clients.isEmpty) return;
    DateTime businessDate;
    try {
      businessDate = await ref.read(attendanceCairoBusinessDateProvider.future);
    } catch (_) {
      if (mounted) _message('تعذر تحديد تاريخ القاهرة من الخادم. لم يتم فتح نموذج الفرصة.');
      return;
    }
    if (!mounted) return;
    final values = await showDialog<Map<String,dynamic>>(
      context: context,
      builder: (_) => _OpportunityDialog(
        clients: data.clients,
        employees: data.employees,
        defaultOwnerUid: uid,
        allowOwnerAssignment: canManage,
        businessDate: businessDate,
      ),
    );
    if (values == null || !mounted) return;
    if (!canManage) {
      values['owner_uid'] = uid;
      values['stage'] = 'lead';
      values['probability'] = 10;
    }
    try {
      final inserted = await db.from('sales_opportunities').insert({...values, 'created_by_uid': uid}).select('id').maybeSingle();
      if (inserted == null) {
        throw StateError('لم يتم إنشاء فرصة البيع؛ تحقق من الصلاحيات وحاول مرة أخرى.');
      }
      _refresh();
      if (mounted) _message('تمت إضافة الفرصة البيعية');
    } catch (e) {
      if (mounted) _message('تعذر حفظ الفرصة. راجع البيانات والصلاحيات وحاول مرة أخرى.');
    }
  }

  Future<void> _changeOwner(Map<String,dynamic> opportunity, String ownerUid) async {
    final canManage = await _allows(CodexPermission.manageSales);
    if (!mounted) return;
    if (!canManage) {
      if (mounted) _message('لا تملك صلاحية تغيير مسؤول الفرصة.');
      return;
    }
    final db = ref.read(supabaseClientProvider);
    if (db == null || ownerUid.isEmpty) return;
    try {
      await db.rpc('update_codex_sales_opportunity', params: {
        'p_opportunity_id': opportunity['id'],
        'p_owner_uid': ownerUid,
      });
      _refresh();
    } catch (e) {
      if (mounted) _message('تعذر تغيير مسؤول الفرصة. تحقق من الصلاحيات وحاول مرة أخرى.');
    }
  }

  Future<void> _changeStage(Map<String,dynamic> opportunity, String stage) async {
    // Opportunity stages and quotation statuses are separate state machines.
    // Validate the requested opportunity stage here; the database RPC remains
    // the authoritative permission and transition guard.
    if (!_stages.containsKey(stage)) {
      if (mounted) _message('مرحلة فرصة البيع المطلوبة غير صالحة.');
      return;
    }
    final policy = await ref.read(accessPolicyProvider.future);
    if (!mounted) return;
    final uid = ref.read(supabaseClientProvider)?.auth.currentUser?.id;
    final canManage = policy?.allows(CodexPermission.manageSales) == true;
    final canUpdateOwn = policy?.allows(CodexPermission.createOwnSales) == true &&
        uid != null && opportunity['owner_uid'] == uid;
    if (!canManage && !canUpdateOwn) {
      if (mounted) _message('لا تملك صلاحية تحديث مرحلة الفرصة.');
      return;
    }
    final db = ref.read(supabaseClientProvider);
    if (db == null) return;
    try {
      await db.rpc('update_codex_sales_opportunity', params: {
        'p_opportunity_id': opportunity['id'],
        'p_stage': stage,
      });
      _refresh();
    } catch (e) {
      if (mounted) _message('تعذر تحديث مرحلة الفرصة. ربما تغيرت البيانات أو لا تملك الصلاحية.');
    }
  }

  Future<void> _addQuotation(_SalesSnapshot data) async {
    if (!await _allows(CodexPermission.manageSales) &&
        !await _allows(CodexPermission.createOwnSales)) {
      if (mounted) _message('لا تملك صلاحية إنشاء عروض الأسعار.');
      return;
    }
    if (!mounted) return;
    final db = ref.read(supabaseClientProvider);
    final uid = db?.auth.currentUser?.id;
    if (db == null || uid == null || data.clients.isEmpty) return;
    final values = await showDialog<Map<String,dynamic>>(
      context: context,
      builder: (_) => _QuotationDialog(clients: data.clients, opportunities: data.opportunities),
    );
    if (values == null || !mounted) return;
    final items = (values.remove('items') as List)
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList(growable: false);
    try {
      await db.rpc('create_codex_sales_quotation', params: {
        'p_quote': values,
        'p_items': items,
      });
      _refresh();
      if (mounted) _message('تم إنشاء عرض السعر كمسودة داخل عملية حفظ واحدة');
    } catch (e) {
      if (mounted) _message('تعذر إنشاء عرض السعر. راجع البيانات والصلاحيات وحاول مرة أخرى.');
    }
  }

  Future<void> _createContractFromQuote(Map<String,dynamic> quote) async {
    if (ref.read(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageContracts) != true) {
      if (mounted) _message('تحتاج إلى صلاحية إدارة العقود لإنشاء عقد من عرض السعر.');
      return;
    }
    final db = ref.read(supabaseClientProvider);
    if (db == null || db.auth.currentUser == null) return;
    try {
      await db.rpc('create_codex_contract_from_quotation', params: {
        'p_quotation_id': quote['id'],
      });
      _refresh();
      if (mounted) _message('تم إنشاء مسودة العقد أو استرجاع العقد المرتبط بعرض السعر.');
    } catch (e) {
      if (mounted) _message('تعذر إنشاء العقد. تأكد من قبول عرض السعر وصحة البيانات والصلاحيات.');
    }
  }

  Future<void> _createInvoiceFromQuote(Map<String,dynamic> quote) async {
    final policy = await ref.read(accessPolicyProvider.future);
    if (!mounted) return;
    if (policy?.allows(CodexPermission.manageFinance) != true ||
        policy?.allows(CodexPermission.viewFinance) != true) {
      if (mounted) _message('تحتاج إلى صلاحية عرض وإدارة المالية لإنشاء الفاتورة.');
      return;
    }
    final db=ref.read(supabaseClientProvider);
    final uid=db?.auth.currentUser?.id;
    if(db==null||uid==null)return;
    try{
      final businessDate = await ref.read(attendanceCairoBusinessDateProvider.future);
      final dueDate = businessDate.add(const Duration(days: 14));
      await db.rpc('create_codex_invoice_from_quotation', params: {
        'p_quotation_id': quote['id'],
        'p_invoice': {
          'invoice_number': 'INV-${generateUuidV4()}',
          'issue_date': businessDate.toIso8601String().substring(0,10),
          'due_date': dueDate.toIso8601String().substring(0,10),
          'notes': 'تم إنشاء الفاتورة من عرض السعر ${quote['quote_number']}.',
        },
      });
      _refresh();
      if(mounted)_message('تم إنشاء مسودة الفاتورة وبنودها داخل عملية حفظ واحدة.');
    }catch(e){
      if(mounted)_message('تعذر إنشاء الفاتورة. راجع البيانات والصلاحيات وحاول مرة أخرى.');
    }
  }

  Future<void> _shareQuotationPdf(Map<String, dynamic> quote, _SalesSnapshot data) async {
    Map<String, dynamic>? client;
    for (final row in data.clients) {
      if (row['id'] == quote['client_id']) { client = row; break; }
    }
    final items = data.quotationItems[quote['id']?.toString()] ?? const <Map<String, dynamic>>[];
    try {
      final businessDate = await ref.read(attendanceCairoBusinessDateProvider.future);
      final bytes = await buildCodexQuotationPdf(
        quote: quote,
        clientName: client?['company_name']?.toString().trim().isNotEmpty == true
            ? client!['company_name'].toString()
            : client?['full_name']?.toString() ?? 'عميل غير معروف',
        issueDate: businessDate.toIso8601String().substring(0, 10),
        items: items,
      );
      final rawName = quote['quote_number']?.toString() ?? 'quotation';
      final safeName = rawName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
      await Printing.sharePdf(bytes: bytes, filename: 'CODEX-$safeName.pdf');
    } catch (_) {
      if (mounted) _message('تعذر إنشاء أو مشاركة ملف عرض السعر. تأكد من توفر بيانات البنود وحاول مرة أخرى.');
    }
  }

  List<String> _allowedQuoteStatusTransitions(String? currentStatus) {
    // Keep the menu aligned with update_codex_sales_quotation_status.
    // Accepted, rejected, and expired are terminal states in the database.
    switch (currentStatus) {
      case 'draft':
        return const ['draft', 'sent', 'rejected', 'expired'];
      case 'sent':
        return const ['sent', 'accepted', 'rejected', 'expired'];
      default:
        return const [];
    }
  }

  Future<void> _changeQuoteStatus(Map<String,dynamic> quote, String status) async {
    final policy = await ref.read(accessPolicyProvider.future);
    if (!mounted) return;
    final uid = ref.read(supabaseClientProvider)?.auth.currentUser?.id;
    final canManage = policy?.allows(CodexPermission.manageSales) == true;
    final canUpdateOwn = policy?.allows(CodexPermission.createOwnSales) == true &&
        uid != null && quote['created_by_uid'] == uid;
    if (!canManage && !canUpdateOwn) {
      if (mounted) _message('لا تملك صلاحية تحديث عرض السعر.');
      return;
    }
    if (status == 'accepted') {
      final validUntil = DateTime.tryParse(quote['valid_until']?.toString() ?? '');
      DateTime today;
      try {
        today = await ref.read(attendanceCairoBusinessDateProvider.future);
      } catch (_) {
        if (mounted) _message('تعذر التحقق من تاريخ صلاحية العرض. تحقق من الاتصال ثم حاول مرة أخرى.');
        return;
      }
      if (validUntil != null &&
          DateTime(validUntil.year, validUntil.month, validUntil.day)
              .isBefore(DateTime(today.year, today.month, today.day))) {
        if (mounted) _message('انتهت صلاحية عرض السعر. حدّث تاريخ الصلاحية قبل قبوله.');
        return;
      }
    }
    final db = ref.read(supabaseClientProvider);
    if (db == null) return;
    try {
      await db.rpc('update_codex_sales_quotation_status', params: {
        'p_quotation_id': quote['id'],
        'p_status': status,
      });
      _refresh();
    } catch (e) {
      if (mounted) _message('تعذر تحديث حالة عرض السعر. تحقق من الحالة الحالية والصلاحيات.');
    }
  }

  void _message(String value) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  @override
  Widget build(BuildContext context) {
    final policy = ref.watch(accessPolicyProvider).valueOrNull;
    final canManage = policy?.allows(CodexPermission.manageSales) ?? false;
    final canCreateOwnSales = policy?.allows(CodexPermission.createOwnSales) ?? false;
    final currentUid = ref.read(supabaseClientProvider)?.auth.currentUser?.id ?? '';
    final canManageFinance = policy?.allows(CodexPermission.manageFinance) ?? false;
    final canCreateInvoice = canManageFinance &&
        (policy?.allows(CodexPermission.viewFinance) ?? false);
    final canManageContracts = policy?.allows(CodexPermission.manageContracts) ?? false;
    return Directionality(
      textDirection: Directionality.of(context),
      child: Scaffold(
        appBar: AppBar(
          title: Text(codexText(context, 'المبيعات وعروض الأسعار')),
          actions: [IconButton(onPressed: _refresh, tooltip: codexText(context, 'تحديث'), icon: const Icon(Icons.refresh))],
          bottom: TabBar(controller: _tabs, tabs: const [
            Tab(icon: Icon(Icons.filter_alt_outlined), text: 'فرص البيع'),
            Tab(icon: Icon(Icons.request_quote_outlined), text: 'عروض الأسعار'),
          ]),
        ),
        body: FutureBuilder<_SalesSnapshot>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting) return const CodexLoadingSkeleton();
            if (snap.hasError) return Center(child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.point_of_sale_outlined, size: 42),
                Text(codexText(context, 'تعذر تحميل بيانات المبيعات')),
                Text(codexText(context, 'تعذر تحميل بيانات المبيعات. تحقق من اتصالك وحاول مرة أخرى.'), textAlign: TextAlign.center),
                TextButton(onPressed: _refresh, child: Text(codexText(context, 'إعادة المحاولة'))),
              ]),
            ));
            final data = snap.data!;
            final weighted = data.opportunities.where((e) => !['won','lost'].contains(e['stage'])).fold<double>(
              0, (sum,e) => sum + (((e['amount'] as num?)?.toDouble() ?? 0) * ((e['probability'] as num?)?.toDouble() ?? 0) / 100),
            );
            final won = data.opportunities.where((e) => e['stage'] == 'won').fold<double>(0, (sum,e) => sum + ((e['amount'] as num?)?.toDouble() ?? 0));
            return Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                child: LayoutBuilder(builder: (context, constraints) {
                  final columns = constraints.maxWidth < 420 ? 2 : 3;
                  const gap = 8.0;
                  final itemWidth = (constraints.maxWidth - gap * (columns - 1)) / columns;
                  final metrics = <Widget>[
                    _SalesMetric(label: 'الفرص المفتوحة', value: '${data.opportunities.where((e) => !['won','lost'].contains(e['stage'])).length}', icon: Icons.track_changes),
                    _SalesMetric(label: 'القيمة المرجحة', value: _money(weighted), icon: Icons.insights_outlined),
                    _SalesMetric(label: 'مبيعات ناجحة', value: _money(won), icon: Icons.check_circle_outline),
                  ];
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: [for (final metric in metrics) SizedBox(width: itemWidth, child: metric)],
                  );
                }),
              ),
              Expanded(child: TabBarView(controller: _tabs, children: [
                _opportunities(data, canManage, canCreateOwnSales, currentUid),
                _quotations(data, canManage, canCreateOwnSales, currentUid, canCreateInvoice, canManageContracts),
              ])),
            ]);
          },
        ),
        floatingActionButton: (canManage || canCreateOwnSales) ? FloatingActionButton.extended(
          onPressed: () async {
            final data = await _future;
            if (!mounted) return;
            if (_tabs.index == 0) {
              if (data.clients.isEmpty) { _message('أضف عميلًا أولًا قبل إنشاء فرصة بيع.'); return; }
              _addOpportunity(data);
            } else {
              _addQuotation(data);
            }
          },
          icon: const Icon(Icons.add),
          label: Text(codexText(context, _tabs.index == 0 ? 'فرصة بيع جديدة' : 'عرض سعر جديد')),
        ) : null,
      ),
    );
  }

  Widget _opportunities(_SalesSnapshot data, bool canManage, bool canCreateOwnSales, String currentUid) {
    final rows = data.opportunities;
    if (rows.isEmpty) return Center(child: Text(codexText(context, 'لا توجد فرص بيع. ابدأ بإضافة أول فرصة.')));
    var stageFilter = 'all';
    var ownerFilter = 'all';
    var sourceFilter = 'all';
    final sources = rows.map((row) => row['source']?.toString().trim() ?? '')
        .where((value) => value.isNotEmpty).toSet().toList()..sort();

    return StatefulBuilder(builder: (context, setLocalState) {
      final normalized = _opportunitySearch.text.trim().toLowerCase();
      final visibleRows = rows.where((row) {
        final title = row['title']?.toString() ?? '';
        final client = _clientName(data, row['client_id']?.toString());
        final owner = _employeeName(data, row['owner_uid']?.toString());
        final source = row['source']?.toString() ?? '';
        final matchesSearch = normalized.isEmpty ||
            title.toLowerCase().contains(normalized) ||
            client.toLowerCase().contains(normalized) ||
            owner.toLowerCase().contains(normalized) ||
            source.toLowerCase().contains(normalized);
        return matchesSearch &&
            (stageFilter == 'all' || row['stage'] == stageFilter) &&
            (ownerFilter == 'all' || row['owner_uid'] == ownerFilter) &&
            (sourceFilter == 'all' || source == sourceFilter);
      }).toList();

      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
        children: [
          const _SalesPipelineHero(),
          const SizedBox(height: 12),
          TextField(
            controller: _opportunitySearch,
            onChanged: (_) => setLocalState(() {}),
            textDirection: Directionality.of(context),
            decoration: InputDecoration(
              prefixIcon: Icon(Icons.search_rounded),
              hintText: codexText(context, 'ابحث باسم الفرصة أو العميل أو المسؤول أو المصدر'),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                label: Text(codexText(context, 'كل المراحل')),
                selected: stageFilter == 'all',
                onSelected: (_) => setLocalState(() => stageFilter = 'all'),
              ),
              for (final entry in _stages.entries)
                ChoiceChip(
                  label: Text(entry.value),
                  selected: stageFilter == entry.key,
                  onSelected: (_) => setLocalState(() => stageFilter = entry.key),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              SizedBox(
                width: 220,
                child: DropdownButtonFormField<String>(
                  value: ownerFilter,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: codexText(context, 'مسؤول الفرصة')),
                  items: [
                    DropdownMenuItem(value: 'all', child: Text(codexText(context, 'كل المسؤولين'))),
                    ...data.employees.map((employee) => DropdownMenuItem(
                      value: employee['firebase_uid']?.toString() ?? '',
                      child: Text(
                        employee['full_name']?.toString() ??
                            employee['username']?.toString() ?? 'موظف',
                        overflow: TextOverflow.ellipsis,
                      ),
                    )),
                  ],
                  onChanged: (value) => setLocalState(() => ownerFilter = value ?? 'all'),
                ),
              ),
              if (sources.isNotEmpty)
                SizedBox(
                  width: 220,
                  child: DropdownButtonFormField<String>(
                    value: sourceFilter,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: codexText(context, 'مصدر الفرصة')),
                    items: [
                      DropdownMenuItem(value: 'all', child: Text(codexText(context, 'كل المصادر'))),
                      ...sources.map((source) => DropdownMenuItem(
                        value: source,
                        child: Text(source, overflow: TextOverflow.ellipsis),
                      )),
                    ],
                    onChanged: (value) => setLocalState(() => sourceFilter = value ?? 'all'),
                  ),
                ),
              TextButton.icon(
                onPressed: () => setLocalState(() {
                  _opportunitySearch.clear();
                  stageFilter = 'all';
                  ownerFilter = 'all';
                  sourceFilter = 'all';
                }),
                icon: const Icon(Icons.filter_alt_off_outlined),
                label: Text(codexText(context, 'مسح الفلاتر')),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text('${visibleRows.length} ${codexText(context, 'من')} ${rows.length} ${codexText(context, 'فرصة')}', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
          if (visibleRows.isEmpty)
            Card(child: Padding(
              padding: EdgeInsets.all(22),
              child: Center(child: Text(codexText(context, 'لا توجد فرص مطابقة للبحث والفلاتر.'))),
            )),
          for (final row in visibleRows)
            Card(
              margin: const EdgeInsets.only(bottom: 12),
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(row['title'] as String? ?? codexText(context, 'فرصة بيع'), maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
                      const SizedBox(height: 5),
                      Text(_clientName(data, row['client_id'] as String?), style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: CodexColors.secondary)),
                    ])),
                    const SizedBox(width: 8),
                    Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6), decoration: BoxDecoration(color: CodexColors.blueTint, borderRadius: BorderRadius.circular(20)), child: Text(codexText(context, _stages[row['stage']] ?? 'غير محدد'), style: const TextStyle(color: CodexColors.primary, fontSize: 10, fontWeight: FontWeight.w900))),
                  ]),
                  const SizedBox(height: 13),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    _InfoPill('القيمة', '${_money((row['amount'] as num?)?.toDouble() ?? 0)} ${row['currency']}'),
                    _InfoPill('المسؤول', _employeeName(data, row['owner_uid'] as String?)),
                    if ((row['source']?.toString() ?? '').isNotEmpty) _InfoPill('المصدر', row['source'].toString()),
                    if (row['expected_close_date'] != null) _InfoPill('الإغلاق المتوقع', row['expected_close_date'].toString()),
                  ]),
                  const SizedBox(height: 14),
                  Row(children: [
                    Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(value: (((row['probability'] as num?)?.toDouble() ?? 0) / 100).clamp(0.0, 1.0), minHeight: 7, backgroundColor: CodexColors.surfaceSoft))),
                    const SizedBox(width: 10),
                    Text('${row['probability'] ?? 0}%', style: Theme.of(context).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w900)),
                  ]),
                  const SizedBox(height: 13),
                  Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 8, children: [
                    OutlinedButton.icon(
                      onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SalesActivityPage(opportunityId: row['id'] as String))),
                      icon: const Icon(Icons.timeline_rounded, size: 17),
                      label: Text(codexText(context, 'سجل المتابعة')),
                    ),
                    if (canManage || (canCreateOwnSales && row['owner_uid'] == currentUid))
                      Wrap(spacing: 6, runSpacing: 6, children: [
                        DropdownButton<String>(
                          value: _stages.containsKey(row['stage']) ? row['stage'] as String : 'lead',
                          underline: const SizedBox.shrink(),
                          items: _stages.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
                          onChanged: (v) { if (v != null) _changeStage(row, v); },
                        ),
                        if (canManage) DropdownButton<String>(
                          value: data.employees.any((e) => e['firebase_uid'] == row['owner_uid']) ? row['owner_uid'] as String : null,
                          hint: Text(codexText(context, 'تعيين المسؤول')),
                          underline: const SizedBox.shrink(),
                          items: data.employees.map((e) => DropdownMenuItem(value: e['firebase_uid'] as String, child: Text((e['full_name'] as String?) ?? (e['username'] as String?) ?? codexText(context, 'موظف')))).toList(),
                          onChanged: (v) { if (v != null) _changeOwner(row, v); },
                        ),
                      ]),
                  ]),
                ]),
              ),
            ),
        ],
      );
    });
  }

  Widget _quotations(_SalesSnapshot data, bool canManage, bool canCreateOwnSales, String currentUid, bool canCreateInvoice, bool canManageContracts) {
    if (data.quotations.isEmpty) return Center(child: Text(codexText(context, 'لا توجد عروض أسعار حتى الآن.')));
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
      children: [
        for (final row in data.quotations)
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(15),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Container(width: 40, height: 40, decoration: BoxDecoration(color: CodexColors.blueTint, borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.request_quote_outlined, color: CodexColors.primary)),
                  const SizedBox(width: 11),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(row['quote_number'] as String? ?? codexText(context, 'عرض سعر'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
                    const SizedBox(height: 3),
                    Text(_clientName(data, row['client_id'] as String?), style: Theme.of(context).textTheme.bodySmall),
                  ])),
                  IconButton(
                    tooltip: codexText(context, 'مشاركة عرض السعر PDF'),
                    onPressed: () => _shareQuotationPdf(row, data),
                    icon: const Icon(Icons.picture_as_pdf_outlined),
                  ),
                  if (((canManage || (canCreateOwnSales && row['created_by_uid'] == currentUid)) &&
                          _allowedQuoteStatusTransitions(row['status']?.toString()).isNotEmpty) ||
                      (row['status'] == 'accepted' && (canManageContracts || canCreateInvoice)))
                    PopupMenuButton<String>(
                      onSelected: (v) {
                        if (v == 'create_contract') {
                          if (row['status'] == 'accepted' && canManageContracts) _createContractFromQuote(row);
                        } else if (v == 'create_invoice') {
                          if (row['status'] == 'accepted' && canCreateInvoice) _createInvoiceFromQuote(row);
                        } else if (_allowedQuoteStatusTransitions(row['status']?.toString()).contains(v) &&
                            (canManage || (canCreateOwnSales && row['created_by_uid'] == currentUid))) {
                          _changeQuoteStatus(row, v);
                        }
                      },
                      itemBuilder: (_) => [
                        if (canManage || (canCreateOwnSales && row['created_by_uid'] == currentUid))
                          ..._allowedQuoteStatusTransitions(row['status']?.toString()).map(
                            (status) => PopupMenuItem(value: status, child: Text(_quoteStatuses[status]!)),
                          ),
                        if (row['status'] == 'accepted' && canManageContracts) PopupMenuItem(value: 'create_contract', child: Text(codexText(context, 'إنشاء مسودة عقد'))),
                        if (row['status'] == 'accepted' && canCreateInvoice) PopupMenuItem(value: 'create_invoice', child: Text(codexText(context, 'إنشاء مسودة فاتورة'))),
                      ],
                    ),
                ]),
                const SizedBox(height: 12),
                Divider(color: CodexColors.border, height: 1),
                const SizedBox(height: 11),
                Row(children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(codexText(context, 'إجمالي العرض'), style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 3),
                    Text('${_money((row['total_amount'] as num?)?.toDouble() ?? 0)} ${row['currency']}', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
                  ])),
                  Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6), decoration: BoxDecoration(color: CodexColors.surfaceSoft, borderRadius: BorderRadius.circular(20)), child: Text(codexText(context, _quoteStatuses[row['status']] ?? row['status']?.toString() ?? 'غير محدد'), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800))),
                ]),
              ]),
            ),
          ),
      ],
    );
  }

  static String _money(double value) => value.toStringAsFixed(2);
}

class _SalesSnapshot {
  const _SalesSnapshot(this.opportunities, this.quotations, this.clients, this.employees, this.quotationItems);
  final List<Map<String,dynamic>> opportunities;
  final List<Map<String,dynamic>> quotations;
  final List<Map<String,dynamic>> clients;
  final List<Map<String,dynamic>> employees;
  final Map<String, List<Map<String, dynamic>>> quotationItems;
}

class _OpportunityDialog extends StatefulWidget {
  const _OpportunityDialog({
    required this.clients,
    required this.employees,
    required this.defaultOwnerUid,
    required this.allowOwnerAssignment,
    required this.businessDate,
  });
  final List<Map<String,dynamic>> clients;
  final List<Map<String,dynamic>> employees;
  final String defaultOwnerUid;
  final bool allowOwnerAssignment;
  final DateTime businessDate;
  @override
  State<_OpportunityDialog> createState() => _OpportunityDialogState();
}
class _OpportunityDialogState extends State<_OpportunityDialog> {
  final _title = TextEditingController();
  final _amount = TextEditingController(text: '0');
  final _notes = TextEditingController();
  late String _client;
  String _currency = 'EGP';
  String _stage = 'lead';
  String? _ownerUid;
  DateTime? _closeDate;
  @override
  void initState() {
    super.initState();
    _client = widget.clients.first['id'] as String;
    _ownerUid = widget.employees.any((e) => e['firebase_uid'] == widget.defaultOwnerUid)
        ? widget.defaultOwnerUid
        : (widget.employees.isNotEmpty ? widget.employees.first['firebase_uid'] as String? : widget.defaultOwnerUid);
  }
  @override
  void dispose() { _title.dispose(); _amount.dispose(); _notes.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: Directionality.of(context),
    child: AlertDialog(
      title: Text(codexText(context, 'إضافة فرصة بيع')),
      content: SizedBox(width: MediaQuery.sizeOf(context).width < 540 ? MediaQuery.sizeOf(context).width * .78 : 460, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: _title, decoration: InputDecoration(labelText: codexText(context, 'اسم الفرصة *'))),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(initialValue: _client, decoration: InputDecoration(labelText: codexText(context, 'العميل')), items: widget.clients.map((c) => DropdownMenuItem(value: c['id'] as String, child: Text((c['company_name'] as String?)?.trim().isNotEmpty == true ? c['company_name'] as String : c['full_name'] as String? ?? codexText(context, 'عميل')))).toList(), onChanged: (v) => setState(() => _client = v ?? _client)),
        const SizedBox(height: 10),
        TextField(controller: _amount, keyboardType: TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: codexText(context, 'القيمة المتوقعة'))),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(initialValue: _currency, decoration: InputDecoration(labelText: codexText(context, 'العملة')), items: [DropdownMenuItem(value:'EGP',child:Text('EGP')),DropdownMenuItem(value:'USD',child:Text('USD')),DropdownMenuItem(value:'SAR',child:Text('SAR'))], onChanged: (v)=>setState(()=>_currency=v??'EGP')),
        const SizedBox(height: 10),
        if (widget.allowOwnerAssignment) DropdownButtonFormField<String>(
          initialValue: _stage,
          decoration: InputDecoration(labelText: codexText(context, 'المرحلة')),
          items: _SalesPipelinePageState._stages.entries.map((e)=>DropdownMenuItem(value:e.key,child:Text(e.value))).toList(),
          onChanged:(v)=>setState(()=>_stage=v??'lead'),
        ),
        const SizedBox(height: 10),
        if (widget.allowOwnerAssignment) DropdownButtonFormField<String>(
          initialValue: _ownerUid,
          decoration: InputDecoration(labelText: codexText(context, 'مسؤول الفرصة')),
          items: widget.employees.map((e)=>DropdownMenuItem(
            value:e['firebase_uid'] as String,
            child:Text((e['full_name'] as String?) ?? (e['username'] as String?) ?? codexText(context, 'موظف')),
          )).toList(),
          onChanged:(v)=>setState(()=>_ownerUid=v),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: _closeDate ?? DateTime(widget.businessDate.year, widget.businessDate.month, widget.businessDate.day).add(const Duration(days: 14)),
              firstDate: DateTime(widget.businessDate.year, widget.businessDate.month, widget.businessDate.day),
              lastDate: DateTime(widget.businessDate.year, widget.businessDate.month, widget.businessDate.day).add(const Duration(days: 365 * 5)),
            );
            if (picked != null) setState(() => _closeDate = picked);
          },
          icon: const Icon(Icons.calendar_month_outlined),
          label: Text(_closeDate == null
              ? 'تحديد موعد الإغلاق المتوقع'
              : 'الإغلاق المتوقع: ${_closeDate!.day}/${_closeDate!.month}/${_closeDate!.year}'),
        ),
        if (_closeDate != null)
          TextButton(onPressed: () => setState(() => _closeDate = null), child: Text(codexText(context, 'مسح التاريخ'))),
        const SizedBox(height: 10),
        TextField(controller: _notes, maxLines: 2, decoration: InputDecoration(labelText: codexText(context, 'ملاحظات'))),
      ]))),
      actions: [
        TextButton(onPressed: ()=>Navigator.pop(context), child: Text(codexText(context, 'إلغاء'))),
        FilledButton(onPressed: (){
          final amount=double.tryParse(_amount.text.trim());
          if(_title.text.trim().length<2 || amount==null || amount<0) return;
          final probability=switch(_stage){'lead'=>10,'qualified'=>30,'proposal'=>55,'negotiation'=>75,'won'=>100,'lost'=>0,_=>10};
          Navigator.pop(context,{
            'client_id':_client,'title':_title.text.trim(),'stage':_stage,'amount':amount,
            'currency':_currency,'probability':probability,'notes':_notes.text.trim().isEmpty?null:_notes.text.trim(),
            'owner_uid':_ownerUid,
            'expected_close_date':_closeDate?.toIso8601String().substring(0,10),
          });
        }, child: Text(codexText(context, 'حفظ'))),
      ],
    ),
  );
}

class _QuotationDialog extends StatefulWidget {
  const _QuotationDialog({required this.clients,required this.opportunities});
  final List<Map<String,dynamic>> clients;
  final List<Map<String,dynamic>> opportunities;
  @override
  State<_QuotationDialog> createState()=>_QuotationDialogState();
}
class _QuotationLineDraft {
  final description = TextEditingController();
  final quantity = TextEditingController(text: '1');
  final unitPrice = TextEditingController(text: '0');

  void dispose() {
    description.dispose();
    quantity.dispose();
    unitPrice.dispose();
  }
}

class _QuotationDialogState extends State<_QuotationDialog> {
  final _number = TextEditingController();
  final _discount = TextEditingController(text: '0');
  final _tax = TextEditingController(text: '0');
  final List<_QuotationLineDraft> _items = [_QuotationLineDraft()];
  late String _client;
  String? _opportunity;
  String _currency = 'EGP';

  @override
  void initState() {
    super.initState();
    _client = widget.clients.first['id'] as String;
    _number.text = 'Q-${generateUuidV4()}';
  }

  @override
  void dispose() {
    _number.dispose();
    _discount.dispose();
    _tax.dispose();
    for (final item in _items) {
      item.dispose();
    }
    super.dispose();
  }

  void _addItem() => setState(() => _items.add(_QuotationLineDraft()));

  void _removeItem(int index) {
    if (_items.length <= 1) return;
    setState(() => _items.removeAt(index).dispose());
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: Directionality.of(context),
    child: AlertDialog(
      title: Text(codexText(context, 'إنشاء عرض سعر')),
      content: SizedBox(
        width: MediaQuery.sizeOf(context).width < 560
            ? MediaQuery.sizeOf(context).width * .82
            : 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _number,
                decoration: InputDecoration(labelText: codexText(context, 'رقم العرض')),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _client,
                decoration: InputDecoration(labelText: codexText(context, 'العميل')),
                items: widget.clients.map((client) => DropdownMenuItem(
                  value: client['id'] as String,
                  child: Text(
                    (client['company_name'] as String?)?.trim().isNotEmpty == true
                        ? client['company_name'] as String
                        : client['full_name'] as String? ?? codexText(context, 'عميل'),
                  ),
                )).toList(),
                onChanged: (value) => setState(() {
                  _client = value ?? _client;
                  if (_opportunity != null &&
                      !widget.opportunities.any((row) =>
                          row['id'] == _opportunity && row['client_id'] == _client)) {
                    _opportunity = null;
                  }
                }),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _opportunity,
                decoration: InputDecoration(labelText: codexText(context, 'فرصة البيع (اختياري)')),
                items: [
                  DropdownMenuItem<String>(
                    value: null,
                    child: Text(codexText(context, 'بدون ربط')),
                  ),
                  ...widget.opportunities.where((row) => row['client_id'] == _client).map((row) =>
                    DropdownMenuItem(
                      value: row['id'] as String,
                      child: Text(row['title'] as String? ?? codexText(context, 'فرصة')),
                    ),
                  ),
                ],
                onChanged: (value) => setState(() => _opportunity = value),
              ),
              const SizedBox(height: 12),
              for (var index = 0; index < _items.length; index++)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${codexText(context, 'بند')} ${index + 1}',
                                style: const TextStyle(fontWeight: FontWeight.w800),
                              ),
                            ),
                            if (_items.length > 1)
                              IconButton(
                                tooltip: codexText(context, 'حذف البند'),
                                onPressed: () => _removeItem(index),
                                icon: const Icon(Icons.delete_outline),
                              ),
                          ],
                        ),
                        TextField(
                          controller: _items[index].description,
                          decoration: InputDecoration(
                            labelText: codexText(context, 'وصف الخدمة أو المنتج *'),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _items[index].quantity,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                decoration: InputDecoration(labelText: codexText(context, 'الكمية')),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: _items[index].unitPrice,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                decoration: InputDecoration(labelText: codexText(context, 'سعر الوحدة')),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: _addItem,
                  icon: const Icon(Icons.add),
                  label: Text(codexText(context, 'إضافة بند')),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _discount,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(labelText: codexText(context, 'الخصم')),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _tax,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(labelText: codexText(context, 'الضريبة')),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _currency,
                decoration: InputDecoration(labelText: codexText(context, 'العملة')),
                items: const [
                  DropdownMenuItem(value: 'EGP', child: Text('EGP')),
                  DropdownMenuItem(value: 'USD', child: Text('USD')),
                  DropdownMenuItem(value: 'SAR', child: Text('SAR')),
                ],
                onChanged: (value) => setState(() => _currency = value ?? 'EGP'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(codexText(context, 'إلغاء')),
        ),
        FilledButton(
          onPressed: () {
            final discount = double.tryParse(_discount.text.trim()) ?? 0;
            final tax = double.tryParse(_tax.text.trim()) ?? 0;
            final items = <Map<String, dynamic>>[];
            for (final draft in _items) {
              final description = draft.description.text.trim();
              final quantity = double.tryParse(draft.quantity.text.trim());
              final unitPrice = double.tryParse(draft.unitPrice.text.trim());
              if (description.isEmpty ||
                  quantity == null || quantity <= 0 ||
                  unitPrice == null || unitPrice < 0) {
                return;
              }
              items.add({
                'description': description,
                'quantity': quantity,
                'unit_price': unitPrice,
              });
            }
            if (_number.text.trim().isEmpty ||
                discount < 0 || tax < 0 ||
                items.isEmpty) {
              return;
            }
            Navigator.pop(context, {
              'client_id': _client,
              'opportunity_id': _opportunity,
              'quote_number': _number.text.trim(),
              'status': 'draft',
              'currency': _currency,
              'discount_amount': discount,
              'tax_amount': tax,
              'items': items,
            });
          },
          child: Text(codexText(context, 'حفظ كمسودة')),
        ),
      ],
    ),
  );
}

class _SalesMetric extends StatelessWidget {
  const _SalesMetric({required this.label, required this.value, required this.icon});
  final String label, value;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(15), border: Border.all(color: CodexColors.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 19, color: CodexColors.primary),
        const SizedBox(height: 8),
        Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
        const SizedBox(height: 2),
        Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
      ]),
  );
}
class _InfoPill extends StatelessWidget {
  const _InfoPill(this.label, this.value);
  final String label, value;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    decoration: BoxDecoration(color: CodexColors.surfaceSoft, borderRadius: BorderRadius.circular(10), border: Border.all(color: CodexColors.border)),
    child: Text('$label: $value', style: Theme.of(context).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w700)),
  );
}
class _SalesPipelineHero extends StatelessWidget {
  const _SalesPipelineHero();
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: theme.colorScheme.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: CodexColors.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 44, height: 44, decoration: BoxDecoration(color: CodexColors.blueTint, borderRadius: BorderRadius.circular(13)), child: const Icon(Icons.track_changes_rounded, color: CodexColors.primary)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(codexText(context, 'مركز الأعمال / المبيعات'), style: theme.textTheme.labelSmall?.copyWith(color: CodexColors.primary, fontWeight: FontWeight.w900, letterSpacing: .6)),
            const SizedBox(height: 3),
            Text(codexText(context, 'إدارة فرص البيع'), style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
          ])),
        ]),
        const SizedBox(height: 12),
        Text(codexText(context, 'تابع انتقال كل فرصة من عميل محتمل إلى التأهيل، عرض السعر، التفاوض، ثم الفوز أو الخسارة. راقب القيمة والمسؤول والخطوة التالية.'), style: theme.textTheme.bodyMedium?.copyWith(color: CodexColors.secondary, height: 1.55)),
      ]),
    );
  }
}
