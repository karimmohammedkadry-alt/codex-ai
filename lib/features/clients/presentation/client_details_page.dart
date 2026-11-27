import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/codex_theme.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import 'clients_providers.dart';

class ClientDetailsPage extends ConsumerWidget {
  const ClientDetailsPage({super.key, required this.clientId});
  final String clientId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final clients = ref.watch(clientsProvider);
    final policy = ref.watch(accessPolicyProvider);
    return Directionality(textDirection: (Localizations.localeOf(context).languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr), child: Scaffold(appBar: AppBar(title: Text(isArabic ? 'تفاصيل العميل' : 'Client details'), leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => context.pop())), body: clients.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, __) => Center(child: Text(isArabic ? 'تعذر تحميل البيانات' : 'Could not load client data')),
      data: (items) {
        final matches = items.where((item) => item.id == clientId);
        if (matches.isEmpty) return Center(child: Text(isArabic ? 'العميل غير موجود' : 'Client not found'));
        final client = matches.first;
        return ListView(padding: const EdgeInsets.all(16), children: [
          Card(child: Padding(padding: const EdgeInsets.all(20), child: Column(children: [CircleAvatar(radius: 32, backgroundColor: CodexColors.primary.withOpacity(.10), child: const Icon(Icons.person_outline, size: 34, color: CodexColors.primary)), const SizedBox(height: 12), Text(client.name, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)), Text(client.company, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)), const SizedBox(height: 8), Chip(label: Text(client.statusLabelForLocale(isArabic: isArabic)))]))),
          const SizedBox(height: 12),
          _DetailTile(icon: Icons.phone_outlined, label: isArabic ? 'رقم الهاتف' : 'Phone number', value: client.phone),
          _DetailTile(icon: Icons.email_outlined, label: isArabic ? 'البريد الإلكتروني' : 'Email', value: client.email),
          _DetailTile(icon: Icons.notes_outlined, label: isArabic ? 'ملاحظات' : 'Notes', value: client.notes),
          const SizedBox(height: 16),
          FilledButton.icon(onPressed: () => context.push('/clients/${client.id}/edit', extra: client), icon: const Icon(Icons.edit_outlined), label: Text(isArabic ? 'تعديل بيانات العميل' : 'Edit client')),
          const SizedBox(height: 8),
          if (policy.valueOrNull?.allows(CodexPermission.deleteClients) == true) OutlinedButton.icon(style: OutlinedButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error), onPressed: () async { final confirmed = await showDialog<bool>(context: context, builder: (dialogContext) => AlertDialog(title: Text(isArabic ? 'حذف العميل؟' : 'Delete client?'), content: Text(isArabic ? 'لن تتمكن من استرجاع البيانات بعد الحذف.' : 'This action cannot be undone.'), actions: [TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(isArabic ? 'إلغاء' : 'Cancel')), FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(isArabic ? 'حذف' : 'Delete'))])); if (confirmed == true && context.mounted) { try { await ref.read(clientsActionsProvider).delete(client.id); if (context.mounted) context.go('/clients'); } catch (e) { if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(isArabic ? 'تعذر الحذف: $e' : 'Could not delete: $e'))); } } }, icon: const Icon(Icons.delete_outline), label: Text(isArabic ? 'حذف العميل' : 'Delete client')),
        ]);
      },
    )));
  }
}
class _DetailTile extends StatelessWidget {
  const _DetailTile({required this.icon, required this.label, required this.value});
  final IconData icon; final String label; final String value;
  @override
  Widget build(BuildContext context) => Card(child: ListTile(leading: Icon(icon, color: CodexColors.primary), title: Text(label, style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)), subtitle: Text(value, style: const TextStyle(fontWeight: FontWeight.w600))));
}
