import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/codex_theme.dart';
import '../../../core/layout/responsive.dart';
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

  @override
  Widget build(BuildContext context) {
    final clientsAsync = ref.watch(clientsProvider);
    final policy = ref.watch(accessPolicyProvider);
    final canCreate = policy.valueOrNull?.allows(CodexPermission.manageClients) == true;
    return Directionality(textDirection: Directionality.of(context), child: Scaffold(
      appBar: AppBar(title: const Text('العملاء', style: TextStyle(fontWeight: FontWeight.w800)), leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => context.go('/home'))),
      body: clientsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('تعذر تحميل العملاء من قاعدة البيانات. تحقق من الاتصال وصلاحيات حسابك ثم أعد المحاولة.', textAlign: TextAlign.center))),
        data: (clients) {
          final query = _search.text.trim().toLowerCase();
          final filtered = clients.where((c) {
            final matchesSearch = query.isEmpty || c.name.toLowerCase().contains(query) || c.company.toLowerCase().contains(query) || c.phone.contains(query) || c.email.toLowerCase().contains(query);
            return matchesSearch && (_status == null || c.status == _status);
          }).toList();
          return ResponsiveContent(child: ListView(padding: const EdgeInsets.all(16), children: [
            Card(color: CodexColors.primary, child: Padding(padding: const EdgeInsets.all(18), child: Row(children: [
              const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Clients Overview', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)), SizedBox(height: 8), Text('إدارة ومتابعة العملاء من مكان واحد', style: TextStyle(color: Colors.white70))])),
              CircleAvatar(backgroundColor: Colors.white.withOpacity(.15), child: const Icon(Icons.groups_2_outlined, color: Colors.white)),
            ]))),
            const SizedBox(height: 12),
            TextField(controller: _search, onChanged: (_) => setState(() {}), textDirection: Directionality.of(context), decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'ابحث بالاسم أو الشركة أو الهاتف', suffixIcon: Icon(Icons.tune))),
            const SizedBox(height: 10),
            DropdownButtonFormField<ClientStatus?>(value: _status, decoration: const InputDecoration(labelText: 'تصفية حسب الحالة'), items: const [DropdownMenuItem(value: null, child: Text('كل الحالات')), DropdownMenuItem(value: ClientStatus.newLead, child: Text('جديد')), DropdownMenuItem(value: ClientStatus.contacted, child: Text('تم التواصل')), DropdownMenuItem(value: ClientStatus.interested, child: Text('مهتم')), DropdownMenuItem(value: ClientStatus.notInterested, child: Text('غير مهتم')), DropdownMenuItem(value: ClientStatus.qualified, child: Text('مؤهل')), DropdownMenuItem(value: ClientStatus.converted, child: Text('تم التحويل')), DropdownMenuItem(value: ClientStatus.inactive, child: Text('غير نشط'))], onChanged: (value) => setState(() => _status = value)),
            const SizedBox(height: 14),
            Row(children: [Text('النتائج (${filtered.length})', style: const TextStyle(fontWeight: FontWeight.w800)), const Spacer(), IconButton(tooltip: 'تحديث', onPressed: () => ref.invalidate(clientsProvider), icon: const Icon(Icons.refresh))]),
            const SizedBox(height: 8),
            if (filtered.isEmpty) Card(child: Padding(padding: const EdgeInsets.all(24), child: Column(children: [const Icon(Icons.search_off, size: 36, color: CodexColors.secondary), const SizedBox(height: 8), const Text('لا توجد نتائج مطابقة'), TextButton(onPressed: () { _search.clear(); setState(() => _status = null); }, child: const Text('مسح البحث والفلاتر'))])))
            else ...filtered.map((client) => _ClientCard(client: client, onTap: () => context.push('/clients/${client.id}'))),
          ]));
        },
      ),
      floatingActionButton: canCreate ? FloatingActionButton.extended(onPressed: () => context.push('/clients/new'), icon: const Icon(Icons.person_add_alt_1), label: const Text('إضافة عميل')) : null,
    ));
  }
}


class _ClientCard extends StatelessWidget {
  const _ClientCard({required this.client, required this.onTap});
  final Client client;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Card(child: ListTile(onTap: onTap, leading: CircleAvatar(backgroundColor: CodexColors.primary.withOpacity(.10), child: const Icon(Icons.person_outline, color: CodexColors.primary)), title: Text(client.name, style: const TextStyle(fontWeight: FontWeight.w700)), subtitle: Text('${client.company}\n${client.phone}', maxLines: 2), isThreeLine: true, trailing: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Text(client.statusLabel, style: const TextStyle(fontSize: 11, color: CodexColors.secondary)), const Icon(Icons.chevron_left)])));
}
