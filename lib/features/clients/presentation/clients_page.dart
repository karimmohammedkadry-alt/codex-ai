import 'package:flutter/material.dart';
import '../../../core/widgets/codex_loading_skeleton.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:excel_plus/excel_plus.dart';
import 'package:share_plus/share_plus.dart';
import 'package:cross_file/cross_file.dart';
import 'package:url_launcher/url_launcher.dart';
import 'dart:typed_data';
import '../../../core/theme/codex_theme.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import '../domain/client.dart';
import '../data/client_excel_codec.dart';
import 'clients_providers.dart';



void _writeCodexExportSheet(
  Sheet sheet,
  List<String> headers,
  List<List<String>> rows,
  String tableName,
  List<double> columnWidths,
) {
  sheet.showGridLines = false;
  sheet.appendRow(headers.map((value) => TextCellValue(value)).toList());
  for (final row in rows) {
    sheet.appendRow(row.map((value) => TextCellValue(value)).toList());
  }

  final headerStyle = CellStyle(
    bold: true,
    fontSize: 10,
    fontColorHex: ExcelColor.white,
    backgroundColorHex: ExcelColor.fromHexString('#07172D'),
    horizontalAlign: HorizontalAlign.Center,
    verticalAlign: VerticalAlign.Center,
    textWrapping: TextWrapping.WrapText,
  );
  final bodyBorder = Border(
    borderStyle: BorderStyle.Thin,
    borderColorHex: ExcelColor.fromHexString('#E5EAF2'),
  );

  for (var column = 0; column < headers.length; column++) {
    sheet.setColumnWidth(
      column,
      column < columnWidths.length ? columnWidths[column] : 24,
    );
    for (var row = 0; row <= rows.length; row++) {
      final cell = sheet.cell(CellIndex.indexByColumnRow(
        columnIndex: column,
        rowIndex: row,
      ));
      if (row == 0) {
        cell.cellStyle = headerStyle;
      } else {
        cell.cellStyle = CellStyle(
          fontSize: 10,
          fontColorHex: ExcelColor.fromHexString('#17263D'),
          backgroundColorHex: row.isEven
              ? ExcelColor.fromHexString('#F4F7FB')
              : ExcelColor.white,
          horizontalAlign: HorizontalAlign.Center,
          verticalAlign: VerticalAlign.Center,
          textWrapping: TextWrapping.WrapText,
          bottomBorder: bodyBorder,
        );
      }
    }
  }

  sheet.setRowHeight(0, 36);
  for (var row = 1; row <= rows.length; row++) {
    sheet.setRowHeight(row, 30);
  }
  sheet.freezePanes(rows: 1, columns: 1);
  if (rows.isNotEmpty) {
    sheet.addTable(ExcelTable(
      name: tableName,
      from: CellIndex.indexByString('A1'),
      to: CellIndex.indexByColumnRow(
        columnIndex: headers.length - 1,
        rowIndex: rows.length,
      ),
      style: TableStyle.medium2,
    ));
  } else {
    sheet.setAutoFilter(
      CellIndex.indexByString('A1'),
      CellIndex.indexByColumnRow(
        columnIndex: headers.length - 1,
        rowIndex: 0,
      ),
    );
  }
}

class ClientsPage extends ConsumerStatefulWidget {
  const ClientsPage({super.key});
  @override
  ConsumerState<ClientsPage> createState() => _ClientsPageState();
}
class _ClientsPageState extends ConsumerState<ClientsPage> {
  final _search = TextEditingController();
  ClientStatus? _status;
  String? _sector;
  String? _city;
  String? _priority;
  @override
  void dispose() { _search.dispose(); super.dispose(); }


  Future<void> _exportClients(List<Client> clients) async {
    try {
      final db = ref.read(supabaseClientProvider);
      if (db == null) throw StateError('اتصال قاعدة البيانات غير متاح.');

      String field(Client client, String key) =>
          client.customFields[key]?.toString().trim() ?? '';
      String firstField(Client client, List<String> keys) {
        for (final key in keys) {
          final value = field(client, key);
          if (value.isNotEmpty) return value;
        }
        return '';
      }

      String phoneReadiness(Client client) {
        final stored = firstField(client, ['phone_status', 'contact_readiness']);
        if (stored.isNotEmpty) return stored;
        if (client.phone.trim().isEmpty) return 'لا يوجد رقم هاتف في السجل';
        if (!client.hasUsablePhone) return 'رقم غير مكتمل؛ يلزم التحقق';
        if (client.isImportedLead && !client.isPhoneManuallyVerified) {
          return 'رقم مدرج؛ تحقق يدوي قبل التواصل';
        }
        return 'رقم موجود؛ راجع ملكية الرقم قبل التواصل';
      }

      String websiteStatus(Client client) {
        final stored = firstField(client, ['website_status', 'website_state']);
        if (stored.isNotEmpty) return stored;
        final website = firstField(client, ['website', 'website_url']);
        return website.isEmpty
            ? 'غير مدرج في السجل؛ يلزم الفحص'
            : 'رابط مدرج؛ يلزم التأكد من أنه الموقع الرسمي';
      }

      String website(Client client) =>
          firstField(client, ['website', 'website_url']);
      String sourceUrl(Client client) =>
          firstField(client, ['source_url', 'source_link', 'directory_url']);
      String socialLinks(Client client) =>
          firstField(client, ['social_links', 'facebook', 'instagram']);
      String service(Client client) =>
          firstField(client, ['recommended_service', 'service_suggestion']);
      String reason(Client client) =>
          firstField(client, ['lead_reason', 'contact_reason', 'reason']);
      String nextStep(Client client) =>
          firstField(client, ['next_step', 'research_task', 'follow_up_task']);

      final book = Excel.createExcel();
      book.rename('Sheet1', 'قائمة الاتصال');
      book.setDefaultSheet('قائمة الاتصال');

      final contactRows = clients.map((client) => <String>[
        client.id,
        client.name,
        field(client, 'sector'),
        field(client, 'city'),
        client.address.isNotEmpty ? client.address : field(client, 'address'),
        client.phone,
        phoneReadiness(client),
        website(client),
        websiteStatus(client),
        sourceUrl(client),
        reason(client),
        service(client),
      ]).toList();

      _writeCodexExportSheet(
        book['قائمة الاتصال'],
        const ['ID', 'اسم النشاط', 'القطاع', 'المحافظة / المدينة', 'العنوان',
          'الهاتف', 'جاهزية التواصل', 'الموقع الإلكتروني', 'حالة الموقع',
          'رابط دليل النشاط', 'سبب التواصل', 'الخدمة المقترحة'],
        contactRows,
        'SalesContactList',
        const [14, 32, 20, 22, 38, 20, 36, 34, 42, 46, 48, 42],
      );

      final researchClients = clients.where((client) =>
        client.phone.trim().isEmpty ||
        !client.hasUsablePhone ||
        (client.isImportedLead && !client.isPhoneManuallyVerified) ||
        website(client).isEmpty
      ).toList();

      final researchRows = researchClients.map((client) {
        final reasonText = client.phone.trim().isEmpty
            ? 'لا يوجد رقم هاتف'
            : !client.hasUsablePhone
                ? 'الرقم غير مكتمل'
                : client.isImportedLead && !client.isPhoneManuallyVerified
                    ? 'الرقم يحتاج تحققًا يدويًا قبل التواصل'
                    : 'الموقع الإلكتروني غير مدرج ويحتاج فحصًا';
        return <String>[
          client.id,
          client.name,
          field(client, 'sector'),
          field(client, 'city'),
          client.address.isNotEmpty ? client.address : field(client, 'address'),
          client.phone,
          reasonText,
          website(client),
          sourceUrl(client),
          nextStep(client).isNotEmpty
              ? nextStep(client)
              : 'التحقق من الرقم والموقع من مصدر رسمي',
          field(client, 'research_owner'),
          field(client, 'research_completed_at'),
        ];
      }).toList();

      _writeCodexExportSheet(
        book['استكمال البيانات'],
        const ['ID', 'اسم النشاط', 'القطاع', 'المحافظة / المدينة', 'العنوان',
          'الهاتف الحالي', 'سبب عدم الجاهزية', 'الموقع الإلكتروني',
          'رابط دليل النشاط', 'المهمة المطلوبة', 'مسؤول البحث', 'تاريخ الاستكمال'],
        researchRows,
        'ResearchNeeded',
        const [14, 32, 20, 22, 38, 20, 42, 34, 46, 48, 24, 22],
      );

      final fullRows = clients.map((client) => <String>[
        client.id,
        client.name,
        field(client, 'sector'),
        field(client, 'city'),
        client.address.isNotEmpty ? client.address : field(client, 'address'),
        client.phone,
        phoneReadiness(client),
        client.canUseWhatsApp ? 'مسموح بعد التحقق' : 'موقوف حتى التحقق',
        client.email,
        website(client),
        websiteStatus(client),
        socialLinks(client),
        sourceUrl(client),
        reason(client),
        service(client),
        field(client, 'lead_status'),
        field(client, 'initial_priority'),
        field(client, 'offer'),
        nextStep(client),
        client.source ?? '',
        client.statusLabel,
        client.assignedToUserId ?? '',
        client.createdAt ?? '',
        client.updatedAt ?? '',
      ]).toList();

      _writeCodexExportSheet(
        book['قاعدة البيانات الكاملة'],
        const ['ID', 'اسم النشاط', 'القطاع', 'المحافظة / المدينة', 'العنوان',
          'الهاتف', 'حالة الهاتف', 'WhatsApp', 'البريد الإلكتروني',
          'الموقع الإلكتروني', 'حالة الموقع', 'روابط السوشيال',
          'رابط المصدر', 'سبب التواصل', 'الخدمة المقترحة', 'تصنيف الفرصة',
          'الأولوية', 'العرض المقترح', 'الخطوة التالية', 'المصدر',
          'حالة العميل في CODEX', 'المسؤول', 'تاريخ الإنشاء', 'آخر تحديث'],
        fullRows,
        'FullLeadDatabase',
        const [14, 32, 20, 22, 38, 20, 38, 24, 30, 34, 42, 42,
          46, 48, 42, 22, 18, 34, 42, 30, 24, 28, 24, 24],
      );

      final guideRows = <List<String>>[
        ['هدف الملف', 'قائمة فرص استكشافية للتأهيل؛ لا تعني أن النشاط طلب شراء أو أكد احتياجه.'],
        ['قبل الاتصال', 'تحقق من اسم النشاط والرقم والموقع والحسابات من مصدر رسمي وحديث.'],
        ['حالة الهاتف', 'وجود رقم في السجل لا يعني أنه صحيح أو مملوك للنشاط. راجع حالة التحقق قبل التواصل.'],
        ['واتساب', 'لا تستخدم واتساب لأي رقم مستورد قبل تسجيل التحقق اليدوي داخل CODEX.'],
        ['حالة الموقع', 'عبارة غير مدرج تعني أن الرابط غير موجود في السجل فقط، ولا تثبت عدم وجود موقع.'],
        ['اكتشاف الاحتياج', 'اسأل عن المشكلة الحالية، وطريقة العمل، وعدد الفروع أو المستخدمين، والنتيجة المطلوبة.'],
        ['السعر', 'لا ترسل سعرًا نهائيًا قبل فهم نطاق العمل؛ استخدم قائمة الأسعار المعتمدة من الإدارة.'],
        ['تحديث البيانات', 'سجّل نتيجة كل محاولة وموعد المتابعة والخطوة التالية داخل CODEX.'],
      ];
      _writeCodexExportSheet(
        book['دليل السيلز'],
        const ['العنوان', 'التعليمات'],
        guideRows,
        'SalesGuide',
        const [34, 112],
      );

      final priceRows = <List<String>>[
        ['مواقع الشركات', '500', 'اشتراك شهري مرجعي؛ راجع العرض المعتمد قبل الإرسال.'],
        ['المتاجر الإلكترونية', '500', 'اشتراك شهري مرجعي؛ راجع العرض المعتمد قبل الإرسال.'],
        ['التطبيقات والأنظمة', '1000', 'اشتراك شهري مرجعي؛ حسب نطاق المشروع.'],
        ['Landing Page / موقع شخصي / هوية', 'لا يوجد', 'لا يطبق اشتراك شهري وفق التسعير الحالي المسجل.'],
        ['عرض موقع + دفع + حجز', '3000 مرة واحدة', 'يشمل الدومين والاستضافة والدعم والصيانة حسب العرض المسجل.'],
        ['عرض نهاية السنة حتى 31-12-2026', 'خصم 30%', 'يشمل شهر صيانة مجاني وفق العرض المعتمد.'],
      ];
      _writeCodexExportSheet(
        book['أسعار CODEX'],
        const ['الخدمة', 'السعر / الاشتراك (EGP)', 'ملاحظات'],
        priceRows,
        'CodexPrices',
        const [42, 28, 76],
      );

      final bytes = book.encode();
      if (bytes == null || bytes.isEmpty) {
        throw StateError('تعذر إنشاء ملف Excel.');
      }

      final policy = ref.read(accessPolicyProvider).valueOrNull;
      final canViewAll = policy?.allows(CodexPermission.viewAllClients) ?? false;
      var auditFailed = false;
      try {
        await db.rpc('log_client_export', params: {
          'p_export_type': canViewAll ? 'all_clients' : 'assigned_clients',
          'p_row_count': clients.length,
          'p_filters': {
            'is_archived': false,
            'scope': canViewAll ? 'all_clients_visible_under_rls' : 'assigned_clients_visible_under_rls',
            'columns_version': 3,
            'sheets': ['قائمة الاتصال', 'استكمال البيانات', 'قاعدة البيانات الكاملة', 'دليل السيلز', 'أسعار CODEX'],
            'research_rows': researchRows.length,
          },
        });
      } catch (_) {
        auditFailed = true;
      }

      await SharePlus.instance.share(ShareParams(
        files: [
          XFile.fromData(
            Uint8List.fromList(bytes),
            name: 'CODEX_Sales_Contact_Pack.xlsx',
            mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
          ),
        ],
        text: 'ملف CODEX للعملاء وفرص التواصل — ' + clients.length.toString() + ' سجل',
        fileNameOverrides: const ['CODEX_Sales_Contact_Pack.xlsx'],
      ));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(!auditFailed
                ? 'تم تجهيز ملف CODEX: ' + clients.length.toString() + ' عميلًا و' + researchRows.length.toString() + ' حالة تحتاج استكمالًا.'
                : 'تم تجهيز الملف، لكن تعذر تسجيل عملية التصدير في سجل التدقيق.'),
            duration: const Duration(seconds: 5),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر تصدير ملف CODEX. تحقق من الاتصال والصلاحيات ثم حاول مرة أخرى.')),
        );
      }
    }
  }

  Future<void> _assignClient(Client client) async {
    final db = ref.read(supabaseClientProvider);
    if (db == null) return;
    try {
      final rows = await db.from('chat_contacts')
          .select('firebase_uid,full_name,username,role,job_title,department')
          .order('full_name');
      if (!mounted) return;
      final employees = rows
          .map((row) => Map<String, dynamic>.from(row))
          .where((row) => row['role'] == 'member')
          .toList();
      const unassigned = '__none__';
      final ids = employees.map((e) => e['firebase_uid'] as String).toSet();
      var selected = client.assignedToUserId != null && ids.contains(client.assignedToUserId)
          ? client.assignedToUserId!
          : unassigned;
      final choice = await showDialog<String>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(builder: (context, setDialogState) => AlertDialog(
          title: Text('تعيين مسؤول عن ' + client.name),
          content: DropdownButtonFormField<String>(
            initialValue: selected,
            decoration: const InputDecoration(labelText: 'الموظف المسؤول'),
            items: [
              const DropdownMenuItem(value: unassigned, child: Text('بدون تعيين')),
              ...employees.map((employee) => DropdownMenuItem(
                value: employee['firebase_uid'] as String,
                child: Text((employee['full_name'] as String?) ?? (employee['username'] as String?) ?? 'موظف'),
              )),
            ],
            onChanged: (value) => setDialogState(() => selected = value ?? unassigned),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, selected), child: const Text('حفظ التعيين')),
          ],
        )),
      );
      if (choice == null) return;
      await db.rpc('assign_client_to_user', params: {
        'p_client_id': client.id,
        'p_assignee_uid': choice == unassigned ? null : choice,
      });
      ref.invalidate(clientsProvider);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تحديث مسؤول العميل.')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر تعيين مسؤول العميل. تحقق من الصلاحيات والاتصال ثم حاول مرة أخرى.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final clientsAsync = ref.watch(clientsProvider);
    final policy = ref.watch(accessPolicyProvider);
    return Directionality(textDirection: TextDirection.rtl, child: Scaffold(
      appBar: AppBar(title: const Text('العملاء', style: TextStyle(fontWeight: FontWeight.w800)), leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => context.go('/home'))),
      body: clientsAsync.when(
        loading: () => const CodexLoadingSkeleton(),
        error: (error, stack) => const Center(child: Text('تعذر تحميل العملاء. تحقق من الاتصال والصلاحيات ثم حاول مرة أخرى.')),
        data: (clients) {
          final query = _search.text.trim().toLowerCase();
          String field(Client client, String key) =>
              client.customFields[key]?.toString().trim() ?? '';
          final sectors = clients.map((c) => field(c, 'sector'))
              .where((v) => v.isNotEmpty).toSet().toList()..sort();
          final cities = clients.map((c) => field(c, 'city'))
              .where((v) => v.isNotEmpty).toSet().toList()..sort();
          final priorities = clients.map((c) => field(c, 'initial_priority'))
              .where((v) => v.isNotEmpty).toSet().toList()..sort();
          final filtered = clients.where((c) {
            final customSearch = c.customFields.values.any((value) =>
                value.toString().toLowerCase().contains(query));
            final matchesSearch = query.isEmpty || c.name.toLowerCase().contains(query) ||
                c.company.toLowerCase().contains(query) || c.phone.contains(query) ||
                c.email.toLowerCase().contains(query) || c.address.toLowerCase().contains(query) ||
                customSearch;
            return matchesSearch &&
                (_status == null || c.status == _status) &&
                (_sector == null || field(c, 'sector') == _sector) &&
                (_city == null || field(c, 'city') == _city) &&
                (_priority == null || field(c, 'initial_priority') == _priority);
          }).toList();
          final activeCount = clients.where((c) => c.status != ClientStatus.inactive && c.status != ClientStatus.notInterested).length;
          final convertedCount = clients.where((c) => c.status == ClientStatus.converted).length;
          return ListView(padding: const EdgeInsets.fromLTRB(16, 18, 16, 100), children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF08172E), Color(0xFF164A91), Color(0xFF087FC3)]),
                borderRadius: BorderRadius.circular(22),
                boxShadow: [BoxShadow(color: CodexColors.primary.withOpacity(.13), blurRadius: 22, offset: const Offset(0, 9))],
              ),
              child: Row(children: [
                const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('إدارة علاقات العملاء', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
                  SizedBox(height: 7),
                  Text('كل بيانات العملاء وفرص البيع في مكان واحد.', style: TextStyle(color: Color(0xFFDCEBFF), fontSize: 12)),
                ])),
                Container(width: 50, height: 50, decoration: BoxDecoration(color: Colors.white.withOpacity(.13), borderRadius: BorderRadius.circular(15)), child: const Icon(Icons.groups_2_outlined, color: Colors.white, size: 27)),
              ]),
            ),
            const SizedBox(height: 12),
            Wrap(spacing: 9, runSpacing: 9, children: [
              if (policy.maybeWhen(data: (p) => p.allows(CodexPermission.exportAllClients), orElse: () => false))
                OutlinedButton.icon(onPressed: () => _exportClients(clients), icon: const Icon(Icons.file_download_outlined), label: const Text('تصدير Excel')),
              if (policy.maybeWhen(data: (p) => p.allows(CodexPermission.importClients), orElse: () => false))
                OutlinedButton.icon(onPressed: () => context.push('/settings/excel-training'), icon: const Icon(Icons.file_upload_outlined), label: const Text('استيراد Excel')),
            ]),
            const SizedBox(height: 14),
            LayoutBuilder(builder: (context, box) {
              final width = (box.maxWidth - 20) / 3;
              return Wrap(spacing: 10, runSpacing: 10, children: [
                SizedBox(width: width, child: _ClientStat(label: 'إجمالي العملاء', value: '${clients.length}', icon: Icons.people_alt_outlined)),
                SizedBox(width: width, child: _ClientStat(label: 'عملاء نشطون', value: '$activeCount', icon: Icons.trending_up_rounded)),
                SizedBox(width: width, child: _ClientStat(label: 'تم التحويل', value: '$convertedCount', icon: Icons.verified_outlined)),
              ]);
            }),
            const SizedBox(height: 16),
            TextField(controller: _search, onChanged: (_) => setState(() {}), textDirection: TextDirection.rtl, decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'ابحث بالاسم أو الشركة أو الهاتف', suffixIcon: Icon(Icons.tune))),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                SizedBox(
                  width: 210,
                  child: DropdownButtonFormField<ClientStatus?>(
                    initialValue: _status,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'حالة العميل'),
                    items: const [
                      DropdownMenuItem<ClientStatus?>(value: null, child: Text('كل الحالات')),
                      DropdownMenuItem(value: ClientStatus.newLead, child: Text('جديد')),
                      DropdownMenuItem(value: ClientStatus.contacted, child: Text('تم التواصل')),
                      DropdownMenuItem(value: ClientStatus.interested, child: Text('مهتم')),
                      DropdownMenuItem(value: ClientStatus.notInterested, child: Text('غير مهتم')),
                      DropdownMenuItem(value: ClientStatus.qualified, child: Text('مؤهل')),
                      DropdownMenuItem(value: ClientStatus.converted, child: Text('تم التحويل')),
                      DropdownMenuItem(value: ClientStatus.inactive, child: Text('غير نشط')),
                    ],
                    onChanged: (value) => setState(() => _status = value),
                  ),
                ),
                if (sectors.isNotEmpty)
                  SizedBox(
                    width: 210,
                    child: DropdownButtonFormField<String?>(
                      initialValue: _sector,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'القطاع'),
                      items: [
                        const DropdownMenuItem<String?>(value: null, child: Text('كل القطاعات')),
                        ...sectors.map((v) => DropdownMenuItem<String?>(value: v, child: Text(v, overflow: TextOverflow.ellipsis))),
                      ],
                      onChanged: (value) => setState(() => _sector = value),
                    ),
                  ),
                if (cities.isNotEmpty)
                  SizedBox(
                    width: 210,
                    child: DropdownButtonFormField<String?>(
                      initialValue: _city,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'المحافظة / المدينة'),
                      items: [
                        const DropdownMenuItem<String?>(value: null, child: Text('كل المدن')),
                        ...cities.map((v) => DropdownMenuItem<String?>(value: v, child: Text(v, overflow: TextOverflow.ellipsis))),
                      ],
                      onChanged: (value) => setState(() => _city = value),
                    ),
                  ),
                if (priorities.isNotEmpty)
                  SizedBox(
                    width: 210,
                    child: DropdownButtonFormField<String?>(
                      initialValue: _priority,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'أولوية الفرصة'),
                      items: [
                        const DropdownMenuItem<String?>(value: null, child: Text('كل الأولويات')),
                        ...priorities.map((v) => DropdownMenuItem<String?>(value: v, child: Text(v, overflow: TextOverflow.ellipsis))),
                      ],
                      onChanged: (value) => setState(() => _priority = value),
                    ),
                  ),
                if (_status != null || _sector != null || _city != null || _priority != null || query.isNotEmpty)
                  TextButton.icon(
                    onPressed: () {
                      _search.clear();
                      setState(() {
                        _status = null;
                        _sector = null;
                        _city = null;
                        _priority = null;
                      });
                    },
                    icon: const Icon(Icons.filter_alt_off_outlined),
                    label: const Text('مسح الفلاتر'),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Row(children: [Text('قائمة العملاء', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)), const Spacer(), Text('${filtered.length} نتيجة', style: Theme.of(context).textTheme.bodySmall)]),
            const SizedBox(height: 8),
            if (filtered.isEmpty) Card(child: Padding(padding: const EdgeInsets.all(24), child: Column(children: [const Icon(Icons.search_off, size: 36, color: CodexColors.secondary), const SizedBox(height: 8), const Text('لا توجد نتائج مطابقة'), TextButton(onPressed: () {
              _search.clear();
              setState(() {
                _status = null;
                _sector = null;
                _city = null;
                _priority = null;
              });
            }, child: const Text('مسح البحث والفلاتر'))])))
            else ...filtered.map((client) => _ClientCard(
              client: client,
              onTap: () => context.push('/clients/${client.id}'),
              onAssign: policy.maybeWhen(data: (p) => p.allows(CodexPermission.assignClients), orElse: () => false)
                  ? () => _assignClient(client)
                  : null,
            )),
          ]);
        },
      ),
      floatingActionButton: policy.maybeWhen(data: (p) => p.allows(CodexPermission.manageClients) ? FloatingActionButton.extended(onPressed: () => context.push('/clients/new'), icon: const Icon(Icons.person_add_alt_1), label: const Text('إضافة عميل')) : null, orElse: () => null),
    ));
  }
}


class _ClientStat extends StatelessWidget {
  const _ClientStat({required this.label, required this.value, required this.icon});
  final String label, value; final IconData icon;
  @override Widget build(BuildContext context) => Card(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Icon(icon, color: CodexColors.primary, size: 19), const SizedBox(height: 8),
    Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
    Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 10)),
  ])));
}

class _ClientCard extends StatelessWidget {
  const _ClientCard({required this.client, required this.onTap, this.onAssign});
  final Client client;
  final VoidCallback onTap;
  final VoidCallback? onAssign;

  String get _phone => client.phone.trim();

  String get _whatsAppNumber {
    var digits = _phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.startsWith('00')) digits = digits.substring(2);
    if (digits.startsWith('0')) digits = '20${digits.substring(1)}';
    return digits;
  }

  Future<void> _launchContact(BuildContext context, Uri uri, String label) async {
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر فتح تطبيق $label على هذا الجهاز.')),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر فتح $label. تأكد من وجود التطبيق أو إعداد البريد.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final leadSector = client.customFields['sector']?.toString() ?? '';
    final leadCity = client.customFields['city']?.toString() ?? '';
    final subtitle = client.source == 'CODEX Sales Contact Pack'
        ? [leadSector, leadCity, _phone].where((value) => value.isNotEmpty).join(' • ')
        : '${client.company}\\n${_phone}';
    final hasPhone = _phone.isNotEmpty && _whatsAppNumber.isNotEmpty;
    final canUseWhatsApp = client.canUseWhatsApp;
    final hasEmail = client.email.trim().isNotEmpty;

    return Card(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              onTap: onTap,
              leading: CircleAvatar(
                backgroundColor: CodexColors.primary.withOpacity(.10),
                child: const Icon(Icons.person_outline, color: CodexColors.primary),
              ),
              title: Text(client.name, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
              isThreeLine: true,
              trailing: onAssign == null
                  ? Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Text(client.statusLabel, style: const TextStyle(fontSize: 11, color: CodexColors.secondary)),
                      const Icon(Icons.chevron_left),
                    ])
                  : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Text(client.statusLabel, style: const TextStyle(fontSize: 10, color: CodexColors.secondary)),
                      SizedBox(height: 30, child: IconButton(
                        padding: EdgeInsets.zero,
                        tooltip: 'تعيين المسؤول',
                        onPressed: onAssign,
                        icon: const Icon(Icons.assignment_ind_outlined, size: 19),
                      )),
                    ]),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (hasPhone)
                    OutlinedButton.icon(
                      onPressed: canUseWhatsApp
                          ? () => _launchContact(context, Uri.https('wa.me', '/$_whatsAppNumber'), 'واتساب')
                          : null,
                      icon: const Icon(Icons.chat_outlined, size: 17),
                      label: Text(client.isImportedLead && !client.isPhoneManuallyVerified
                          ? 'تحقق من الرقم أولًا'
                          : client.hasUsablePhone ? 'واتساب' : 'رقم غير صالح'),
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        foregroundColor: const Color(0xFF168A55),
                      ),
                    ),
                  if (hasPhone)
                    OutlinedButton.icon(
                      onPressed: () => _launchContact(
                        context,
                        Uri(scheme: 'tel', path: _phone.replaceAll(RegExp(r'[^0-9+]'), '')),
                        'الاتصال',
                      ),
                      icon: const Icon(Icons.call_outlined, size: 17),
                      label: const Text('اتصال'),
                    ),
                  if (hasEmail)
                    OutlinedButton.icon(
                      onPressed: () => _launchContact(
                        context,
                        Uri(scheme: 'mailto', path: client.email.trim(),
                          queryParameters: {'subject': 'تواصل من CODEX'}),
                        'البريد الإلكتروني',
                      ),
                      icon: const Icon(Icons.email_outlined, size: 17),
                      label: const Text('إيميل'),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
