import '../../../core/localization/codex_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import '../../../core/widgets/codex_page_header.dart';
import '../domain/client.dart';
import '../data/client_excel_codec.dart';
import 'clients_providers.dart';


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
  String? _source;
  String? _channel;
  String? _assignment;
  String? _assignedEmployee;
  String? _phoneFilter;
  @override
  void dispose() { _search.dispose(); super.dispose(); }


  Future<void> _exportClients(List<Client> clients) async {
    try {
      final db = ref.read(supabaseClientProvider);
      if (db == null) throw StateError('تعذر تحميل بيانات العملاء.');
      final policy = ref.read(accessPolicyProvider).valueOrNull;
      final canExport = policy?.allows(CodexPermission.exportAllClients) ?? false;
      if (!canExport) throw StateError('لا تملك صلاحية تصدير العملاء.');
      final canViewAll = policy?.allows(CodexPermission.viewAllClients) ?? false;

      final book = Excel.createExcel();
      final sheet = book['Clients'];
      sheet.appendRow(clientExcelExportHeaders.map((v) => TextCellValue(v)).toList());
      for (final client in clients) {
        sheet.appendRow(clientToExcelExportValues(client).map((value) => TextCellValue(value)).toList());
      }
      final bytes = book.encode();
      if (bytes == null || bytes.isEmpty) throw StateError('تعذر إنشاء ملف Excel.');

      // Fail closed: do not share a client export unless its audit event is recorded.
      await db.rpc('log_client_export', params: {
        'p_export_type': canViewAll ? 'all_clients' : 'assigned_clients',
        'p_row_count': clients.length,
        'p_filters': {
          'is_archived': false,
          'scope': canViewAll ? 'all_clients_visible_under_rls' : 'assigned_clients_visible_under_rls',
          'columns_version': 2,
        },
      });
      await SharePlus.instance.share(ShareParams(
        files: [
          XFile.fromData(
            Uint8List.fromList(bytes),
            name: 'CODEX_Clients_Export.xlsx',
            mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
          ),
        ],
        text: 'بيانات عملاء CODEX — ${clients.length} سجل',
        fileNameOverrides: const ['CODEX_Clients_Export.xlsx'],
      ));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${codexText(context, 'تم تجهيز ملف Excel بعدد')} ${clients.length} ${codexText(context, 'عميلًا')}')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(codexText(context, 'تعذر تصدير العملاء. تحقق من الصلاحيات والاتصال وحاول مرة أخرى.'))),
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
      final employees = rows.map((row) => Map<String, dynamic>.from(row)).toList();
      const unassigned = '__none__';
      final ids = employees.map((e) => e['firebase_uid'] as String).toSet();
      var selected = client.assignedToUserId != null && ids.contains(client.assignedToUserId)
          ? client.assignedToUserId!
          : unassigned;
      final choice = await showDialog<String>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(builder: (context, setDialogState) => AlertDialog(
          title: Text('${codexText(context, 'تعيين مسؤول عن')} ${client.name}'),
          content: DropdownButtonFormField<String>(
            initialValue: selected,
            decoration: InputDecoration(labelText: codexText(context, 'الموظف المسؤول')),
            items: [
              DropdownMenuItem(value: unassigned, child: Text(codexText(context, 'بدون تعيين'))),
              ...employees.map((employee) => DropdownMenuItem(
                value: employee['firebase_uid'] as String,
                child: Text((employee['full_name'] as String?) ?? (employee['username'] as String?) ?? codexText(context, 'موظف')),
              )),
            ],
            onChanged: (value) => setDialogState(() => selected = value ?? unassigned),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(codexText(context, 'إلغاء'))),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, selected), child: Text(codexText(context, 'حفظ التعيين'))),
          ],
        )),
      );
      if (choice == null) return;
      await db.rpc('assign_client_to_user', params: {
        'p_client_id': client.id,
        'p_assignee_uid': choice == unassigned ? null : choice,
      });
      ref.invalidate(clientsProvider);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تم تحديث مسؤول العميل.'))));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر تعيين العميل. تحقق من الصلاحيات والموظف المحدد وحاول مرة أخرى.'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final clientsAsync = ref.watch(clientsProvider);
    final policy = ref.watch(accessPolicyProvider);
    final access = policy.valueOrNull;
    final showArchived = ref.watch(clientsShowArchivedProvider);
    final canManageArchive = access?.allows(CodexPermission.viewAllClients) == true &&
        access?.allows(CodexPermission.manageClients) == true;
    final assigneeNames = ref.watch(clientAssigneeNamesProvider).valueOrNull ?? const <String, String>{};
    final currentUid = ref.watch(supabaseClientProvider)?.auth.currentUser?.id;
    return Directionality(textDirection: Directionality.of(context), child: Scaffold(
      appBar: AppBar(
        title: Text(codexText(context, 'العملاء'), style: TextStyle(fontWeight: FontWeight.w800)),
        leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => context.go('/home')),
        actions: [
          if (policy.maybeWhen(data: (p) => p.allows(CodexPermission.exportAllClients), orElse: () => false))
            IconButton(
              tooltip: codexText(context, 'تصدير العملاء Excel'),
              onPressed: clientsAsync.valueOrNull == null
                  ? null
                  : () => _exportClients(clientsAsync.valueOrNull!),
              icon: const Icon(Icons.file_download_outlined),
            ),
        ],
      ),
      body: clientsAsync.when(
        loading: () => const CodexLoadingSkeleton(),
        error: (error, stack) => Center(child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(codexText(context, 'تعذر تحميل العملاء. تحقق من اتصالك وصلاحياتك ثم حاول مرة أخرى.'), textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => ref.invalidate(clientsProvider),
              icon: const Icon(Icons.refresh),
              label: Text(codexText(context, 'إعادة المحاولة')),
            ),
          ]),
        )),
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
          final sources = clients.map((c) => (c.source ?? '').trim())
              .where((v) => v.isNotEmpty).toSet().toList()..sort();
          final channels = clients.map((c) => field(c, 'channel').isNotEmpty
                  ? field(c, 'channel')
                  : field(c, 'lead_channel'))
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
                (_priority == null || field(c, 'initial_priority') == _priority) &&
                (_source == null || (c.source ?? '').trim() == _source) &&
                (_channel == null || (field(c, 'channel').isNotEmpty ? field(c, 'channel') : field(c, 'lead_channel')) == _channel) &&
                (_assignment == null || (_assignment == 'assigned' ? c.assignedToUserId != null : c.assignedToUserId == null)) &&
                (_assignedEmployee == null || c.assignedToUserId == _assignedEmployee) &&
                (_phoneFilter == null || (_phoneFilter == 'with_phone' ? c.hasUsablePhone : !c.hasUsablePhone));
          }).toList();
          final activeCount = clients.where((c) => c.status != ClientStatus.inactive && c.status != ClientStatus.notInterested).length;
          final convertedCount = clients.where((c) => c.status == ClientStatus.converted).length;
          return ListView(padding: const EdgeInsets.fromLTRB(16, 18, 16, 100), children: [
            _ClientsWorkspaceHeader(archived: showArchived, total: clients.length, active: activeCount, converted: convertedCount),
            if (canManageArchive) ...[
              const SizedBox(height: 12),
              Wrap(spacing: 8, children: [
                ChoiceChip(
                  label: Text(codexText(context, 'قائمة العملاء')),
                  selected: !showArchived,
                  onSelected: (_) => ref.read(clientsShowArchivedProvider.notifier).state = false,
                ),
                ChoiceChip(
                  label: Text(codexText(context, 'الأرشيف')),
                  selected: showArchived,
                  onSelected: (_) => ref.read(clientsShowArchivedProvider.notifier).state = true,
                ),
              ]),
            ],
            const SizedBox(height: 14),
            LayoutBuilder(builder: (context, box) {
              final columns = box.maxWidth >= 760 ? 3 : 2;
              final width = (box.maxWidth - (columns - 1) * 10) / columns;
              return Wrap(spacing: 10, runSpacing: 10, children: [
                SizedBox(width: width, child: _ClientStat(label: 'إجمالي العملاء', value: '${clients.length}', icon: Icons.people_alt_outlined)),
                SizedBox(width: width, child: _ClientStat(label: 'عملاء نشطون', value: '$activeCount', icon: Icons.trending_up_rounded)),
                SizedBox(width: width, child: _ClientStat(label: 'تم التحويل', value: '$convertedCount', icon: Icons.verified_outlined)),
              ]);
            }),
            const SizedBox(height: 16),
            TextField(controller: _search, onChanged: (_) => setState(() {}), textDirection: Directionality.of(context), decoration: InputDecoration(prefixIcon: Icon(Icons.search), hintText: codexText(context, 'ابحث بالاسم أو الشركة أو الهاتف'), suffixIcon: Icon(Icons.tune))),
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
                    decoration: InputDecoration(labelText: codexText(context, 'حالة العميل')),
                    items: [
                      DropdownMenuItem<ClientStatus?>(value: null, child: Text(codexText(context, 'كل الحالات'))),
                      DropdownMenuItem(value: ClientStatus.newLead, child: Text(codexText(context, 'جديد'))),
                      DropdownMenuItem(value: ClientStatus.contacted, child: Text(codexText(context, 'تم التواصل'))),
                      DropdownMenuItem(value: ClientStatus.interested, child: Text(codexText(context, 'مهتم'))),
                      DropdownMenuItem(value: ClientStatus.notInterested, child: Text(codexText(context, 'غير مهتم'))),
                      DropdownMenuItem(value: ClientStatus.qualified, child: Text(codexText(context, 'مؤهل'))),
                      DropdownMenuItem(value: ClientStatus.converted, child: Text(codexText(context, 'تم التحويل'))),
                      DropdownMenuItem(value: ClientStatus.inactive, child: Text(codexText(context, 'غير نشط'))),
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
                      decoration: InputDecoration(labelText: codexText(context, 'القطاع')),
                      items: [
                        DropdownMenuItem<String?>(value: null, child: Text(codexText(context, 'كل القطاعات'))),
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
                      decoration: InputDecoration(labelText: codexText(context, 'المحافظة / المدينة')),
                      items: [
                        DropdownMenuItem<String?>(value: null, child: Text(codexText(context, 'كل المدن'))),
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
                      decoration: InputDecoration(labelText: codexText(context, 'أولوية الفرصة')),
                      items: [
                        DropdownMenuItem<String?>(value: null, child: Text(codexText(context, 'كل الأولويات'))),
                        ...priorities.map((v) => DropdownMenuItem<String?>(value: v, child: Text(v, overflow: TextOverflow.ellipsis))),
                      ],
                      onChanged: (value) => setState(() => _priority = value),
                    ),
                  ),
                if (sources.isNotEmpty)
                  SizedBox(
                    width: 210,
                    child: DropdownButtonFormField<String?>(
                      initialValue: _source,
                      isExpanded: true,
                      decoration: InputDecoration(labelText: codexText(context, 'مصدر العميل')),
                      items: [
                        DropdownMenuItem<String?>(value: null, child: Text(codexText(context, 'كل المصادر'))),
                        ...sources.map((v) => DropdownMenuItem<String?>(value: v, child: Text(v, overflow: TextOverflow.ellipsis))),
                      ],
                      onChanged: (value) => setState(() => _source = value),
                    ),
                  ),
                if (channels.isNotEmpty)
                  SizedBox(
                    width: 210,
                    child: DropdownButtonFormField<String?>(
                      initialValue: _channel,
                      isExpanded: true,
                      decoration: InputDecoration(labelText: codexText(context, 'قناة الوصول')),
                      items: [
                        DropdownMenuItem<String?>(value: null, child: Text(codexText(context, 'كل القنوات'))),
                        ...channels.map((v) => DropdownMenuItem<String?>(value: v, child: Text(v, overflow: TextOverflow.ellipsis))),
                      ],
                      onChanged: (value) => setState(() => _channel = value),
                    ),
                  ),
                SizedBox(
                  width: 210,
                  child: DropdownButtonFormField<String?>(
                    initialValue: _assignment,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: codexText(context, 'حالة التعيين')),
                    items: [
                      DropdownMenuItem<String?>(value: null, child: Text(codexText(context, 'كل المسؤوليات'))),
                      DropdownMenuItem<String?>(value: 'assigned', child: Text(codexText(context, 'مُسند لموظف'))),
                      DropdownMenuItem<String?>(value: 'unassigned', child: Text(codexText(context, 'غير مُسند'))),
                    ],
                    onChanged: (value) => setState(() => _assignment = value),
                  ),
                ),
                SizedBox(
                  width: 210,
                  child: DropdownButtonFormField<String?>(
                    initialValue: _phoneFilter,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: codexText(context, 'توفر رقم الهاتف')),
                    items: [
                      DropdownMenuItem<String?>(value: null, child: Text(codexText(context, 'كل أرقام الهاتف'))),
                      DropdownMenuItem<String?>(value: 'with_phone', child: Text(codexText(context, 'رقم صالح'))),
                      DropdownMenuItem<String?>(value: 'without_phone', child: Text(codexText(context, 'بدون رقم صالح'))),
                    ],
                    onChanged: (value) => setState(() => _phoneFilter = value),
                  ),
                ),
                if (assigneeNames.isNotEmpty)
                  SizedBox(
                    width: 230,
                    child: DropdownButtonFormField<String?>(
                      initialValue: _assignedEmployee,
                      isExpanded: true,
                      decoration: InputDecoration(labelText: codexText(context, 'الموظف المسؤول')),
                      items: [
                        DropdownMenuItem<String?>(value: null, child: Text(codexText(context, 'كل الموظفين'))),
                        ...assigneeNames.entries.map((entry) => DropdownMenuItem<String?>(
                          value: entry.key,
                          child: Text(entry.value, overflow: TextOverflow.ellipsis),
                        )),
                      ],
                      onChanged: (value) => setState(() => _assignedEmployee = value),
                    ),
                  ),
                if (_status != null || _sector != null || _city != null || _priority != null || _source != null || _channel != null || _assignment != null || _assignedEmployee != null || _phoneFilter != null || query.isNotEmpty)
                  TextButton.icon(
                    onPressed: () {
                      _search.clear();
                      setState(() {
                        _status = null;
                        _sector = null;
                        _city = null;
                        _priority = null;
                        _source = null;
                        _channel = null;
                        _assignment = null;
                        _assignedEmployee = null;
                        _phoneFilter = null;
                      });
                    },
                    icon: const Icon(Icons.filter_alt_off_outlined),
                    label: Text(codexText(context, 'مسح الفلاتر')),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Row(children: [Text(codexText(context, 'قائمة العملاء'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)), const Spacer(), Text('${filtered.length} ${codexText(context, 'نتيجة')}', style: Theme.of(context).textTheme.bodySmall)]),
            const SizedBox(height: 8),
            if (filtered.isEmpty) Card(child: Padding(padding: const EdgeInsets.all(24), child: Column(children: [const Icon(Icons.search_off, size: 36, color: CodexColors.secondary), const SizedBox(height: 8), Text(codexText(context, 'لا توجد نتائج مطابقة')), TextButton(onPressed: () {
              _search.clear();
              setState(() {
                _status = null;
                _sector = null;
                _city = null;
                _priority = null;
                _source = null;
                _channel = null;
                _assignment = null;
                _assignedEmployee = null;
                _phoneFilter = null;
              });
            }, child: Text(codexText(context, 'مسح البحث والفلاتر')))])))
            else ...filtered.map((client) => _ClientCard(
              client: client,
              assignedToLabel: client.assignedToUserId == null
                  ? 'غير مسند'
                  : client.assignedToUserId == currentUid
                      ? 'أنت'
                      : assigneeNames[client.assignedToUserId] ?? 'موظف آخر',
              onTap: () => context.push('/clients/${client.id}'),
              onAssign: policy.maybeWhen(data: (p) => p.allows(CodexPermission.assignClients), orElse: () => false)
                  ? () => _assignClient(client)
                  : null,
            )),
          ]);
        },
      ),
      floatingActionButton: policy.maybeWhen(data: (p) => p.allows(CodexPermission.manageClients) ? FloatingActionButton.extended(onPressed: () => context.push('/clients/new'), icon: const Icon(Icons.person_add_alt_1), label: Text(codexText(context, 'إضافة عميل'))) : null, orElse: () => null),
    ));
  }
}


class _ClientsWorkspaceHeader extends StatelessWidget {
  const _ClientsWorkspaceHeader({required this.archived, required this.total, required this.active, required this.converted});
  final bool archived;
  final int total, active, converted;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: theme.colorScheme.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: CodexColors.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 46, height: 46, decoration: BoxDecoration(color: CodexColors.blueTint, borderRadius: BorderRadius.circular(14)), child: Icon(archived ? Icons.archive_outlined : Icons.groups_2_outlined, color: CodexColors.primary)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(codexText(context, 'BUSINESS HUB  /  CLIENTS'), style: theme.textTheme.labelSmall?.copyWith(color: CodexColors.primary, fontWeight: FontWeight.w900, letterSpacing: .7)),
            const SizedBox(height: 3),
            Text(codexText(context, archived ? 'أرشيف العملاء' : 'قاعدة علاقات العملاء'), style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
          ])),
          Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7), decoration: BoxDecoration(color: CodexColors.surfaceSoft, borderRadius: BorderRadius.circular(30)), child: Text('$total سجل', style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w800))),
        ]),
        const SizedBox(height: 12),
        Text(codexText(context, archived ? 'السجلات المؤرشفة تفضل محفوظة بتاريخها الكامل، ويمكن استعادتها حسب الصلاحيات.' : 'نظرة تشغيلية على قاعدة العملاء، حالة التواصل، وفرص التحويل. افتح أي سجل لمتابعة العلاقة من مكان واحد.'), style: theme.textTheme.bodyMedium?.copyWith(color: CodexColors.secondary, height: 1.55)),
        if (!archived) ...[
          const SizedBox(height: 16),
          Row(children: [
            Expanded(child: _ClientStat(label: codexText(context, 'نشطون'), value: '$active', icon: Icons.trending_up_rounded)),
            const SizedBox(width: 8),
            Expanded(child: _ClientStat(label: codexText(context, 'تم تحويلهم'), value: '$converted', icon: Icons.verified_outlined)),
          ]),
        ],
      ]),
    );
  }
}
class _ClientStat extends StatelessWidget {
  const _ClientStat({required this.label, required this.value, required this.icon});
  final String label, value;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: CodexColors.surfaceMuted, borderRadius: BorderRadius.circular(14), border: Border.all(color: CodexColors.border)),
    child: Row(children: [
      Icon(icon, color: CodexColors.primary, size: 20), const SizedBox(width: 9),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(value, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
      ])),
    ]),
  );
}
class _ClientCard extends StatelessWidget {
  const _ClientCard({required this.client, required this.assignedToLabel, required this.onTap, this.onAssign});
  final Client client;
  final String assignedToLabel;
  final VoidCallback onTap;
  final VoidCallback? onAssign;
  String get _phone => client.phone.trim();
  String get _whatsAppNumber {
    var digits = _phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.startsWith('00')) digits = digits.substring(2);
    if (digits.startsWith('0')) digits = '20\${digits.substring(1)}';
    return digits;
  }
  Future<void> _launchContact(BuildContext context, Uri uri, String label) async {
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر فتح $label.')));
    } catch (_) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر فتح $label.')));
    }
  }
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sector = client.customFields['sector']?.toString().trim() ?? '';
    final city = client.customFields['city']?.toString().trim() ?? '';
    final hasPhone = client.hasUsablePhone && _whatsAppNumber.isNotEmpty;
    final hasEmail = client.email.trim().isNotEmpty;
    final statusColor = switch (client.status) {
      ClientStatus.converted => CodexColors.success,
      ClientStatus.notInterested || ClientStatus.inactive => CodexColors.secondary,
      ClientStatus.qualified || ClientStatus.interested => CodexColors.primary,
      _ => CodexColors.warning,
    };
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CircleAvatar(radius: 23, backgroundColor: CodexColors.blueTint, child: Text(client.name.trim().isEmpty ? 'C' : client.name.trim().substring(0, 1).toUpperCase(), style: const TextStyle(color: CodexColors.primary, fontWeight: FontWeight.w900, fontSize: 17))),
            const SizedBox(width: 11),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(client.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
              if (client.company.trim().isNotEmpty) ...[const SizedBox(height: 2), Text(client.company, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall)],
              if (sector.isNotEmpty || city.isNotEmpty) ...[const SizedBox(height: 5), Text([sector, city].where((v) => v.isNotEmpty).join(' • '), style: theme.textTheme.bodySmall?.copyWith(color: CodexColors.secondary))],
            ])),
            const SizedBox(width: 8),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5), decoration: BoxDecoration(color: statusColor.withOpacity(.09), borderRadius: BorderRadius.circular(20)), child: Text(codexText(context, client.statusLabel), style: TextStyle(color: statusColor, fontSize: 10, fontWeight: FontWeight.w800))),
              if (onAssign != null) IconButton(visualDensity: VisualDensity.compact, tooltip: codexText(context, 'تعيين المسؤول'), onPressed: onAssign, icon: const Icon(Icons.person_add_alt_1_outlined, size: 19)),
            ]),
          ]),
          const SizedBox(height: 13),
          Container(padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9), decoration: BoxDecoration(color: CodexColors.surfaceMuted, borderRadius: BorderRadius.circular(11)), child: Row(children: [
            const Icon(Icons.badge_outlined, size: 17, color: CodexColors.secondary), const SizedBox(width: 7),
            Expanded(child: Text('المسؤول: $assignedToLabel', maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall)),
            if (client.source?.trim().isNotEmpty == true) Flexible(child: Text(client.source!, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall)),
          ])),
          if (_phone.isNotEmpty || hasEmail) ...[
            const SizedBox(height: 10),
            Wrap(spacing: 7, runSpacing: 7, children: [
              if (_phone.isNotEmpty) _ContactDatum(icon: Icons.phone_outlined, value: _phone),
              if (hasEmail) _ContactDatum(icon: Icons.mail_outline_rounded, value: client.email),
            ]),
          ],
          const SizedBox(height: 12),
          Wrap(spacing: 7, runSpacing: 7, children: [
            if (hasPhone) OutlinedButton.icon(onPressed: client.canUseWhatsApp ? () => _launchContact(context, Uri.https('wa.me', '/\$_whatsAppNumber'), 'واتساب') : null, icon: const Icon(Icons.chat_outlined, size: 17), label: Text(client.isImportedLead && !client.isPhoneManuallyVerified ? 'تحقق من الرقم أولًا' : 'واتساب')),
            if (hasPhone) OutlinedButton.icon(onPressed: () => _launchContact(context, Uri(scheme: 'tel', path: _phone.replaceAll(RegExp(r'[^0-9+]'), '')), 'الاتصال'), icon: const Icon(Icons.call_outlined, size: 17), label: Text(codexText(context, 'اتصال'))),
            if (hasEmail) OutlinedButton.icon(onPressed: () => _launchContact(context, Uri(scheme: 'mailto', path: client.email.trim(), queryParameters: {'subject': 'تواصل من CODEX'}), 'البريد الإلكتروني'), icon: const Icon(Icons.email_outlined, size: 17), label: Text(codexText(context, 'إيميل'))),
            TextButton.icon(onPressed: onTap, icon: const Icon(Icons.arrow_forward_rounded, size: 17), label: Text(codexText(context, 'فتح الملف'))),
          ]),
        ]),
      )),
    );
  }
}
class _ContactDatum extends StatelessWidget {
  const _ContactDatum({required this.icon, required this.value});
  final IconData icon;
  final String value;
  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(maxWidth: 280),
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
    decoration: BoxDecoration(border: Border.all(color: CodexColors.border), borderRadius: BorderRadius.circular(9)),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 14, color: CodexColors.secondary), const SizedBox(width: 6),
      Flexible(child: Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall)),
    ]),
  );
}