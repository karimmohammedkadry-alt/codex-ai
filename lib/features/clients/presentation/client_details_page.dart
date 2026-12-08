import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/codex_theme.dart';
import '../../../core/layout/responsive.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import 'clients_providers.dart';

class ClientDetailsPage extends ConsumerWidget {
  const ClientDetailsPage({super.key, required this.clientId});
  final String clientId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final clients = ref.watch(clientsProvider);
    final policy = ref.watch(accessPolicyProvider);
    final userId = ref.watch(sessionUserProvider).valueOrNull?.id;
    return Directionality(textDirection: Directionality.of(context), child: Scaffold(
      appBar: AppBar(title: const Text('تفاصيل العميل'),
        leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => context.pop())),
      body: clients.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const Center(child: Text('تعذر تحميل البيانات')),
        data: (items) {
          final matches = items.where((item) => item.id == clientId);
          if (matches.isEmpty) return const Center(child: Text('العميل غير موجود'));
          final client = matches.first;
          final access = policy.valueOrNull;
          final canEdit = access?.allows(CodexPermission.manageClients) == true ||
            (access?.allows(CodexPermission.updateAssignedClients) == true &&
             userId != null && client.assignedToUserId == userId);
          final canDelete = access?.allows(CodexPermission.deleteClients) == true;
          return ResponsiveContent(maxWidth: 900, child: ListView(padding: const EdgeInsets.all(16), children: [
            Card(child: Padding(padding: const EdgeInsets.all(20), child: Column(children: [
              CircleAvatar(radius: 32, backgroundColor: CodexColors.primary.withOpacity(.10),
                child: const Icon(Icons.person_outline, size: 34, color: CodexColors.primary)),
              const SizedBox(height: 12),
              Text(client.name, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              Text(client.company, style: const TextStyle(color: CodexColors.secondary)),
              const SizedBox(height: 8), Chip(label: Text(client.statusLabel)),
            ]))),
            const SizedBox(height: 12),
            _DetailTile(icon: Icons.phone_outlined, label: 'رقم الهاتف', value: client.phone),
            _DetailTile(icon: Icons.email_outlined, label: 'البريد الإلكتروني', value: client.email),
            _DetailTile(icon: Icons.notes_outlined, label: 'ملاحظات', value: client.notes),
            if (canEdit) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => context.push('/clients/${client.id}/edit', extra: client),
                icon: const Icon(Icons.edit_outlined), label: const Text('تعديل بيانات العميل')),
            ],
            if (canDelete) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                onPressed: () async {
                  final confirmed = await showDialog<bool>(context: context,
                    builder: (dialogContext) => AlertDialog(
                      title: const Text('حذف العميل؟'),
                      content: const Text('لن تتمكن من استرجاع البيانات بعد الحذف.'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('إلغاء')),
                        FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('حذف')),
                      ],
                    ));
                  if (confirmed == true && context.mounted) {
                    try {
                      await ref.read(clientsActionsProvider).delete(client.id);
                      if (context.mounted) context.go('/clients');
                    } catch (e) {
                      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('تعذر الحذف: $e')));
                    }
                  }
                },
                icon: const Icon(Icons.delete_outline), label: const Text('حذف العميل')),
            ],
          ]));
        },
      ),
    ));
  }
}

class _DetailTile extends StatelessWidget {
  const _DetailTile({required this.icon, required this.label, required this.value});
  final IconData icon;
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Card(child: ListTile(
    leading: Icon(icon, color: CodexColors.primary),
    title: Text(label, style: const TextStyle(fontSize: 12, color: CodexColors.secondary)),
    subtitle: Text(value, style: const TextStyle(fontWeight: FontWeight.w600))));
}
