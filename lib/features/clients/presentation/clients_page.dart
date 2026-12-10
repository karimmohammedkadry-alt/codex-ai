import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:cross_file/cross_file.dart';
import 'dart:typed_data';
import '../../../core/utils/uuid.dart';
import '../../../core/theme/codex_theme.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import '../domain/client.dart';
import 'clients_providers.dart';


class ClientsPage extends ConsumerStatefulWidget {
  const ClientsPage({super.key});
  @override
  ConsumerState<ClientsPage> createState() => _ClientsPageState();
}
class _ClientsPageState extends ConsumerState<ClientsPage> {
  final _search = TextEditingController();
  ClientStatus? _status;
  @override
  void dispose() { _search.dispose(); super.dispose(); }


  Future<void> _exportClients(List<Client> clients) async {
    final book = Excel.createExcel();
    final sheet = book['Clients'];
    sheet.appendRow(['Name','Company','Phone','Email','Address','Status','Notes'].map((v) => TextCellValue(v)).toList());
    for (final c in clients) {
      sheet.appendRow([c.name,c.company,c.phone,c.email,c.address,c.status.databaseValue,c.notes].map((v) => TextCellValue(v)).toList());
    }
    final bytes = book.encode();
    if (bytes == null) return;
    await SharePlus.instance.share(ShareParams(
      files: [
        XFile.fromData(
          Uint8List.fromList(bytes),
          name: 'CODEX_Clients.xlsx',
          mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        ),
      ],
      text: 'بيانات عملاء CODEX',
    ));
  }

  Future<void> _importClients(BuildContext context, WidgetRef ref) async {
    try {
      final picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['xlsx'],
      );
      if (picked == null) return;
      final workbook = Excel.decodeBytes(await picked.readAsBytes());
      if (workbook.tables.isEmpty) throw Exception('ملف Excel لا يحتوي على ورقة بيانات.');
      final rows = workbook.tables.values.first.rows;
      if (rows.length < 2) throw Exception('الملف لا يحتوي على سجلات.');
      final headers = rows.first.map((cell) => (cell?.value?.toString() ?? '').trim().toLowerCase()).toList();
      int col(List<String> names) => headers.indexWhere(names.contains);
      String val(List<dynamic> row, List<String> names) {
        final i = col(names);
        return i < 0 || i >= row.length ? '' : (row[i]?.value?.toString() ?? '').trim();
      }
      var imported = 0;
      var skipped = 0;
      for (final row in rows.skip(1)) {
        final name = val(row, ['name','الاسم','اسم العميل']);
        final phone = val(row, ['phone','الهاتف','رقم الهاتف','الموبايل']);
        if (name.isEmpty || phone.isEmpty) { skipped++; continue; }
        final statusText = val(row, ['status','الحالة']);
        final status = ClientStatus.values.firstWhere((s) => s.databaseValue == statusText, orElse: () => ClientStatus.newLead);
        await ref.read(clientsActionsProvider).save(Client(
          id: generateUuidV4(), name: name, company: val(row, ['company','الشركة']), phone: phone,
          email: val(row, ['email','البريد الإلكتروني','البريد الالكتروني']), address: val(row, ['address','العنوان']),
          status: status, notes: val(row, ['notes','ملاحظات']),
        ));
        imported++;
      }
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تم استيراد $imported عميل، وتخطي $skipped صف لغياب الاسم أو الهاتف.')));
    } catch (error) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('فشل استيراد الملف: $error')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final clientsAsync = ref.watch(clientsProvider);
    final policy = ref.watch(accessPolicyProvider);
    return Directionality(textDirection: TextDirection.rtl, child: Scaffold(
      appBar: AppBar(title: const Text('العملاء', style: TextStyle(fontWeight: FontWeight.w800)), leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => context.go('/home'))),
      body: clientsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => Center(child: Text('تعذر تحميل العملاء: $error')),
        data: (clients) {
          final query = _search.text.trim().toLowerCase();
          final filtered = clients.where((c) {
            final matchesSearch = query.isEmpty || c.name.toLowerCase().contains(query) || c.company.toLowerCase().contains(query) || c.phone.contains(query) || c.email.toLowerCase().contains(query);
            return matchesSearch && (_status == null || c.status == _status);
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
            DropdownButtonFormField<ClientStatus?>(value: _status, decoration: const InputDecoration(labelText: 'تصفية حسب الحالة'), items: const [DropdownMenuItem(value: null, child: Text('كل الحالات')), DropdownMenuItem(value: ClientStatus.newLead, child: Text('جديد')), DropdownMenuItem(value: ClientStatus.contacted, child: Text('تم التواصل')), DropdownMenuItem(value: ClientStatus.interested, child: Text('مهتم')), DropdownMenuItem(value: ClientStatus.notInterested, child: Text('غير مهتم')), DropdownMenuItem(value: ClientStatus.qualified, child: Text('مؤهل')), DropdownMenuItem(value: ClientStatus.converted, child: Text('تم التحويل')), DropdownMenuItem(value: ClientStatus.inactive, child: Text('غير نشط'))], onChanged: (value) => setState(() => _status = value)),
            const SizedBox(height: 14),
            Row(children: [Text('قائمة العملاء', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)), const Spacer(), Text('${filtered.length} نتيجة', style: Theme.of(context).textTheme.bodySmall)]),
            const SizedBox(height: 8),
            if (filtered.isEmpty) Card(child: Padding(padding: const EdgeInsets.all(24), child: Column(children: [const Icon(Icons.search_off, size: 36, color: CodexColors.secondary), const SizedBox(height: 8), const Text('لا توجد نتائج مطابقة'), TextButton(onPressed: () { _search.clear(); setState(() => _status = null); }, child: const Text('مسح البحث والفلاتر'))])))
            else ...filtered.map((client) => _ClientCard(client: client, onTap: () => context.push('/clients/${client.id}'))),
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
  const _ClientCard({required this.client, required this.onTap});
  final Client client;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Card(child: ListTile(onTap: onTap, leading: CircleAvatar(backgroundColor: CodexColors.primary.withOpacity(.10), child: const Icon(Icons.person_outline, color: CodexColors.primary)), title: Text(client.name, style: const TextStyle(fontWeight: FontWeight.w700)), subtitle: Text('${client.company}\n${client.phone}', maxLines: 2), isThreeLine: true, trailing: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Text(client.statusLabel, style: const TextStyle(fontSize: 11, color: CodexColors.secondary)), const Icon(Icons.chevron_left)])));
}
