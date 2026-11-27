import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../clients/presentation/clients_providers.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/utils/uuid.dart';
import '../../../core/security/access_policy.dart';
import '../domain/crm_activity.dart';
import 'crm_providers.dart';

class CrmPage extends ConsumerWidget {
  const CrmPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final activities = ref.watch(crmActivitiesProvider);
    final policy = ref.watch(accessPolicyProvider);
    final clients = ref.watch(clientsProvider);
    final canManage = policy.valueOrNull?.allows(CodexPermission.manageCrm) == true;
    return Directionality(textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr, child: Scaffold(
      appBar: AppBar(title: Text(isArabic ? 'سجل العملاء والمتابعات' : 'CRM activity & follow-ups'), actions: canManage ? [IconButton(tooltip: isArabic ? 'إضافة نشاط' : 'Add activity', onPressed: () => _showCreateDialog(context, ref), icon: const Icon(Icons.add_circle_outline))] : const []),
      floatingActionButton: canManage ? FloatingActionButton.extended(onPressed: () => _showCreateDialog(context, ref), icon: const Icon(Icons.add), label: Text(isArabic ? 'إضافة نشاط' : 'Add activity')) : null,
      body: activities.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(isArabic ? 'تعذر تحميل سجل العملاء: $e' : 'Could not load CRM activity: $e')),
        data: (items) {
          final pending = items.where((e) => e.isFollowUp && e.status == CrmFollowUpStatus.pending).length;
          final overdue = items.where((e) => e.isFollowUp && e.status == CrmFollowUpStatus.pending && e.followUpAt != null && e.followUpAt!.isBefore(DateTime.now())).length;
          return RefreshIndicator(onRefresh: () async => ref.invalidate(crmActivitiesProvider), child: ListView(padding: const EdgeInsets.fromLTRB(12, 10, 12, 96), children: [
            LayoutBuilder(builder: (context, constraints) { final columns = constraints.maxWidth < 390 ? 1 : 3; final width = (constraints.maxWidth - (columns - 1) * 10) / columns; return Wrap(spacing: 10, runSpacing: 10, children: [SizedBox(width: width, child: _Metric(title: isArabic ? 'إجمالي الأنشطة' : 'Total activities', value: '${items.length}', icon: Icons.timeline)), SizedBox(width: width, child: _Metric(title: isArabic ? 'متابعات معلقة' : 'Pending follow-ups', value: '$pending', icon: Icons.notifications_active_outlined)), SizedBox(width: width, child: _Metric(title: isArabic ? 'متأخرة' : 'Overdue', value: '$overdue', icon: Icons.alarm, danger: overdue > 0))]); }),
            const SizedBox(height: 20),
            Row(children: [Text(isArabic ? 'الخط الزمني' : 'Timeline', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)), const Spacer(), Text(isArabic ? '${items.length} سجل' : '${items.length} records', style: Theme.of(context).textTheme.bodySmall)]),
            const SizedBox(height: 10),
            if (items.isEmpty) _EmptyState(isArabic: isArabic) else ...items.map((item) => _ActivityCard(isArabic: isArabic, item: item, onComplete: () async { await ref.read(crmActionsProvider).save(CrmActivity(id: item.id, clientId: item.clientId, clientName: item.clientName, title: item.title, description: item.description, type: item.type, createdAt: item.createdAt, followUpAt: item.followUpAt, priority: item.priority, status: CrmFollowUpStatus.completed, performedByUid: item.performedByUid, outcome: item.outcome)); }, onDelete: () => _confirmDelete(context, ref, item), canDelete: policy.valueOrNull?.allows(CodexPermission.deleteCrmActivities) == true, canManage: canManage)),
            const SizedBox(height: 14),
            clients.when(data: (list) => Text(isArabic ? 'العملاء المرتبطون بالسجل: ${list.length}' : 'Clients linked to this timeline: ${list.length}', style: Theme.of(context).textTheme.bodySmall), loading: () => const SizedBox.shrink(), error: (_, __) => const SizedBox.shrink()),
          ]));
        },
      ),
    ));
  }

  Future<void> _showCreateDialog(BuildContext context, WidgetRef ref) async {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final clients = await ref.read(clientsProvider.future);
    if (!context.mounted) return;
    if (clients.isEmpty) { ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(isArabic ? 'أضف عميلًا أولًا حتى تتمكن من ربط النشاط به.' : 'Add a client before creating a linked activity.'))); return; }
    final formKey = GlobalKey<FormState>();
    final title = TextEditingController(); final description = TextEditingController();
    var client = clients.first; var type = CrmActivityType.call; var priority = CrmPriority.medium; var due = DateTime.now().add(const Duration(days: 1));
    await showDialog<void>(context: context, builder: (dialogContext) => StatefulBuilder(builder: (context, setState) => AlertDialog(
      title: Text(isArabic ? 'إضافة نشاط للعميل' : 'Add client activity'),
      content: SizedBox(width: (MediaQuery.sizeOf(context).width - 64).clamp(0.0, 460.0).toDouble(), child: SingleChildScrollView(child: Form(key: formKey, child: Column(mainAxisSize: MainAxisSize.min, children: [
        DropdownButtonFormField(items: clients.map((c) => DropdownMenuItem(value: c, child: Text(c.name))).toList(), value: client, decoration: InputDecoration(labelText: isArabic ? 'العميل' : 'Client'), onChanged: (v) { if (v != null) setState(() => client = v); }),
        const SizedBox(height: 10), DropdownButtonFormField<CrmActivityType>(value: type, decoration: InputDecoration(labelText: isArabic ? 'نوع النشاط' : 'Activity type'), items: CrmActivityType.values.map((v) => DropdownMenuItem(value: v, child: Text(_activityTypeLabel(v, isArabic)))).toList(), onChanged: (v) { if(v != null) setState(() => type = v); }),
        const SizedBox(height: 10), TextFormField(controller: title, decoration: InputDecoration(labelText: isArabic ? 'عنوان النشاط' : 'Activity title'), validator: (v) => v == null || v.trim().isEmpty ? (isArabic ? 'أدخل عنوان النشاط' : 'Enter an activity title') : null),
        const SizedBox(height: 10), TextFormField(controller: description, maxLines: 3, decoration: InputDecoration(labelText: isArabic ? 'التفاصيل / الملاحظات' : 'Details / notes')),
        if (type == CrmActivityType.followUp) ...[
          const SizedBox(height: 10), DropdownButtonFormField<CrmPriority>(value: priority, decoration: InputDecoration(labelText: isArabic ? 'الأولوية' : 'Priority'), items: CrmPriority.values.map((v) => DropdownMenuItem(value: v, child: Text(_crmPriorityLabel(v, isArabic)))).toList(), onChanged: (v) { if(v != null) setState(() => priority = v); }),
          const SizedBox(height: 8), ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.event), title: Text(isArabic ? 'موعد المتابعة' : 'Follow-up date'), subtitle: Text(_date(due)), trailing: TextButton(onPressed: () async { final picked = await showDatePicker(context: context, initialDate: due, firstDate: DateTime.now().subtract(const Duration(days: 365)), lastDate: DateTime.now().add(const Duration(days: 3650))); if (picked != null) setState(() => due = picked); }, child: Text(isArabic ? 'تغيير' : 'Change'))),
        ],
      ])))),
      actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(isArabic ? 'إلغاء' : 'Cancel')), FilledButton(onPressed: () async { if (!formKey.currentState!.validate()) return; final now = DateTime.now(); await ref.read(crmActionsProvider).save(CrmActivity(id: generateUuidV4(), clientId: client.id, clientName: client.name, title: title.text.trim(), description: description.text.trim(), type: type, createdAt: now, followUpAt: type == CrmActivityType.followUp ? due : null, priority: priority)); if (dialogContext.mounted) Navigator.pop(dialogContext); }, child: Text(isArabic ? 'حفظ النشاط' : 'Save activity'))],
    )));
    title.dispose(); description.dispose();
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref, CrmActivity item) async {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final ok = await showDialog<bool>(context: context, builder: (c) => AlertDialog(title: Text(isArabic ? 'حذف النشاط؟' : 'Delete activity?'), content: Text(isArabic ? 'سيتم حذف «${item.title}» من سجل العميل.' : '“${item.title}” will be removed from the client timeline.'), actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: Text(isArabic ? 'إلغاء' : 'Cancel')), FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(isArabic ? 'حذف' : 'Delete'))]));
    if (ok == true) await ref.read(crmActionsProvider).delete(item.id);
  }
  static String _date(DateTime d) => '${d.day}/${d.month}/${d.year}';
}

class _Metric extends StatelessWidget {
  const _Metric({required this.title, required this.value, required this.icon, this.danger = false});
  final String title, value; final IconData icon; final bool danger;
  @override Widget build(BuildContext context) => Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(icon, color: danger ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.primary), const SizedBox(height: 8), Text(value, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold, color: danger ? Colors.red : null)), Text(title, maxLines: 2, style: Theme.of(context).textTheme.bodySmall)])));
}
class _ActivityCard extends StatelessWidget {
  const _ActivityCard({required this.isArabic, required this.item, required this.onComplete, required this.onDelete, required this.canDelete, required this.canManage});
  final bool isArabic;
  final CrmActivity item; final VoidCallback onComplete, onDelete; final bool canDelete, canManage;
  @override Widget build(BuildContext context) {
    final overdue = item.isFollowUp && item.status == CrmFollowUpStatus.pending && item.followUpAt != null && item.followUpAt!.isBefore(DateTime.now());
    final icon = switch(item.type) { CrmActivityType.call => Icons.call_outlined, CrmActivityType.whatsapp => Icons.chat_outlined, CrmActivityType.email => Icons.email_outlined, CrmActivityType.meeting => Icons.groups_outlined, CrmActivityType.note => Icons.sticky_note_2_outlined, CrmActivityType.followUp => Icons.event_repeat_outlined };
    return Card(margin: const EdgeInsets.only(bottom: 10), child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [CircleAvatar(backgroundColor: Theme.of(context).colorScheme.primaryContainer, child: Icon(icon, color: Theme.of(context).colorScheme.primary)), const SizedBox(width: 10), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(item.title, style: const TextStyle(fontWeight: FontWeight.w700)), Text('${item.clientName} • ${_activityTypeLabel(item.type, isArabic)}', style: Theme.of(context).textTheme.bodySmall)])), if (canDelete) PopupMenuButton<String>(onSelected: (v) { if(v == 'delete') onDelete(); }, itemBuilder: (_) => [PopupMenuItem(value: 'delete', child: Text(isArabic ? 'حذف النشاط' : 'Delete activity'))])]),
      if (item.description.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text(item.description)),
      const SizedBox(height: 10), Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [Text('${isArabic ? 'أُضيف' : 'Added'} ${CrmPage._date(item.createdAt)}', style: Theme.of(context).textTheme.bodySmall), if(item.isFollowUp) Chip(visualDensity: VisualDensity.compact, label: Text(_crmStatusLabel(item.status, isArabic)), backgroundColor: overdue ? Theme.of(context).colorScheme.errorContainer.withOpacity(.45) : null), if(item.followUpAt != null) Chip(visualDensity: VisualDensity.compact, avatar: const Icon(Icons.event, size: 16), label: Text('${isArabic ? 'الموعد' : 'Due'} ${CrmPage._date(item.followUpAt!)}')), if(item.isFollowUp) Chip(visualDensity: VisualDensity.compact, label: Text('${isArabic ? 'أولوية' : 'Priority'} ${_crmPriorityLabel(item.priority, isArabic)}'))]),
      if(canManage && item.isFollowUp && item.status == CrmFollowUpStatus.pending) Align(alignment: AlignmentDirectional.centerEnd, child: TextButton.icon(onPressed: onComplete, icon: const Icon(Icons.check_circle_outline), label: Text(isArabic ? 'تحديد كمكتملة' : 'Mark complete'))),
    ])));
  }
}
class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.isArabic});
  final bool isArabic;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.symmetric(vertical: 56), child: Column(children: [const Icon(Icons.timeline, size: 48), const SizedBox(height: 12), Text(isArabic ? 'لا توجد أنشطة حتى الآن' : 'No activity yet'), Text(isArabic ? 'أضف مكالمة أو ملاحظة أو موعد متابعة للبدء.' : 'Add a call, note, or follow-up to get started.') ]));
}

String _activityTypeLabel(CrmActivityType type, bool isArabic) => switch (type) {
  CrmActivityType.call => isArabic ? 'مكالمة' : 'Call',
  CrmActivityType.whatsapp => isArabic ? 'واتساب' : 'WhatsApp',
  CrmActivityType.email => isArabic ? 'بريد إلكتروني' : 'Email',
  CrmActivityType.meeting => isArabic ? 'اجتماع' : 'Meeting',
  CrmActivityType.note => isArabic ? 'ملاحظة' : 'Note',
  CrmActivityType.followUp => isArabic ? 'متابعة' : 'Follow-up',
};
String _crmStatusLabel(CrmFollowUpStatus status, bool isArabic) => switch (status) {
  CrmFollowUpStatus.pending => isArabic ? 'معلقة' : 'Pending',
  CrmFollowUpStatus.completed => isArabic ? 'مكتملة' : 'Completed',
  CrmFollowUpStatus.cancelled => isArabic ? 'ملغاة' : 'Cancelled',
};
String _crmPriorityLabel(CrmPriority priority, bool isArabic) => switch (priority) {
  CrmPriority.low => isArabic ? 'منخفضة' : 'Low',
  CrmPriority.medium => isArabic ? 'متوسطة' : 'Medium',
  CrmPriority.high => isArabic ? 'عالية' : 'High',
};
