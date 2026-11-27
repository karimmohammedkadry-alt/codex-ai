import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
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

  @override
  Widget build(BuildContext context) {
    final clientsAsync = ref.watch(clientsProvider);
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final policy = ref.watch(accessPolicyProvider);
    return Directionality(textDirection: (Localizations.localeOf(context).languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr), child: Scaffold(
      appBar: AppBar(title: Text(isArabic ? 'العملاء' : 'Clients', style: const TextStyle(fontWeight: FontWeight.w800)), leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => context.go('/home'))),
      body: clientsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => Center(child: Text(isArabic ? 'تعذر تحميل العملاء: $error' : 'Could not load clients: $error')),
        data: (clients) {
          final query = _search.text.trim().toLowerCase();
          final filtered = clients.where((c) {
            final matchesSearch = query.isEmpty || c.name.toLowerCase().contains(query) || c.company.toLowerCase().contains(query) || c.phone.contains(query) || c.email.toLowerCase().contains(query);
            return matchesSearch && (_status == null || c.status == _status);
          }).toList();
          return ListView(padding: const EdgeInsets.all(16), children: [
            Card(color: CodexColors.primary, child: Padding(padding: const EdgeInsets.all(18), child: Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(isArabic ? 'نظرة عامة على العملاء' : 'Clients Overview', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)), const SizedBox(height: 8), Text(isArabic ? 'إدارة ومتابعة العملاء من مكان واحد' : 'Manage and follow up with clients in one place', style: const TextStyle(color: Colors.white70))])),
              CircleAvatar(backgroundColor: Colors.white.withOpacity(.15), child: const Icon(Icons.groups_2_outlined, color: Colors.white)),
            ]))),
            const SizedBox(height: 12),
            TextField(controller: _search, onChanged: (_) => setState(() {}), textDirection: (Localizations.localeOf(context).languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr), decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: isArabic ? 'ابحث بالاسم أو الشركة أو الهاتف' : 'Search by name, company, or phone', suffixIcon: const Icon(Icons.tune))),
            const SizedBox(height: 10),
            DropdownButtonFormField<ClientStatus?>(value: _status, decoration: InputDecoration(labelText: isArabic ? 'تصفية حسب الحالة' : 'Filter by status'), items: [DropdownMenuItem(value: null, child: Text(isArabic ? 'كل الحالات' : 'All statuses')), DropdownMenuItem(value: ClientStatus.newLead, child: Text(isArabic ? 'جديد' : 'New')), DropdownMenuItem(value: ClientStatus.contacted, child: Text(isArabic ? 'تم التواصل' : 'Contacted')), DropdownMenuItem(value: ClientStatus.interested, child: Text(isArabic ? 'مهتم' : 'Interested')), DropdownMenuItem(value: ClientStatus.notInterested, child: Text(isArabic ? 'غير مهتم' : 'Not interested')), DropdownMenuItem(value: ClientStatus.qualified, child: Text(isArabic ? 'مؤهل' : 'Qualified')), DropdownMenuItem(value: ClientStatus.converted, child: Text(isArabic ? 'تم التحويل' : 'Converted')), DropdownMenuItem(value: ClientStatus.inactive, child: Text(isArabic ? 'غير نشط' : 'Inactive'))], onChanged: (value) => setState(() => _status = value)),
            const SizedBox(height: 14),
            Row(children: [Text(isArabic ? 'النتائج (${filtered.length})' : 'Results (${filtered.length})', style: const TextStyle(fontWeight: FontWeight.w800)), const Spacer(), Text(isArabic ? 'سجلات العملاء' : 'Client records', style: TextStyle(color: CodexColors.secondary, fontSize: 12))]),
            const SizedBox(height: 8),
            if (filtered.isEmpty) Card(child: Padding(padding: const EdgeInsets.all(24), child: Column(children: [const Icon(Icons.search_off, size: 36, color: CodexColors.secondary), const SizedBox(height: 8), Text(isArabic ? 'لا توجد نتائج مطابقة' : 'No matching results'), TextButton(onPressed: () { _search.clear(); setState(() => _status = null); }, child: Text(isArabic ? 'مسح البحث والفلاتر' : 'Clear search and filters'))])))
            else ...filtered.map((client) => _ClientCard(client: client, onTap: () => context.push('/clients/${client.id}'))),
          ]);
        },
      ),
      floatingActionButton: policy.maybeWhen(data: (p) => p.allows(CodexPermission.manageClients) ? FloatingActionButton.extended(onPressed: () => context.push('/clients/new'), icon: const Icon(Icons.person_add_alt_1), label: Text(isArabic ? 'إضافة عميل' : 'Add client')) : null, orElse: () => null),
    ));
  }
}


class _ClientCard extends StatelessWidget {
  const _ClientCard({required this.client, required this.onTap});
  final Client client;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final colors = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(12, 12, 10, 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CircleAvatar(
              backgroundColor: colors.primaryContainer,
              child: Icon(Icons.person_outline, color: colors.primary),
            ),
            const SizedBox(width: 12),
            Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(client.name, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(client.company, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: colors.onSurfaceVariant)),
                Text(client.phone, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: colors.onSurfaceVariant)),
                const SizedBox(height: 8),
                Align(alignment: AlignmentDirectional.centerStart, child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(color: colors.secondaryContainer, borderRadius: BorderRadius.circular(20)),
                  child: Text(client.statusLabelForLocale(isArabic: isArabic),
                    style: TextStyle(fontSize: 11, color: colors.onSecondaryContainer)),
                )),
              ],
            )),
            Icon(isArabic ? Icons.chevron_left : Icons.chevron_right, color: colors.onSurfaceVariant),
          ]),
        ),
      ),
    );
  }
}
