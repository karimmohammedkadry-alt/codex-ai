import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/layout/responsive.dart';
import '../../../core/security/access_policy.dart';
import '../domain/crm_activity.dart';
import 'crm_providers.dart';

class CrmPage extends ConsumerWidget {
  const CrmPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activities = ref.watch(crmActivitiesProvider);
    final policy = ref.watch(accessPolicyProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('سجل العملاء والمتابعات'), actions: [IconButton(tooltip: 'مسار المبيعات', onPressed: () => context.push('/crm/pipeline'), icon: const Icon(Icons.view_kanban_outlined)), IconButton(tooltip: 'تحديث', onPressed: () => ref.invalidate(crmActivitiesProvider), icon: const Icon(Icons.refresh))]),
      floatingActionButton: policy.valueOrNull?.allows(CodexPermission.manageCrm) == true ? FloatingActionButton.extended(onPressed: () => context.push('/crm/new'), icon: const Icon(Icons.add), label: const Text('إضافة نشاط')) : null,
      body: activities.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('تعذر تحميل سجل CRM من قاعدة البيانات. تحقق من اتصالك وصلاحيات الوصول ثم أعد المحاولة.', textAlign: TextAlign.center))),
        data: (items) {
          final pending = items.where((e) => e.isFollowUp && e.status == CrmFollowUpStatus.pending).length;
          final overdue = items.where((e) => e.isFollowUp && e.status == CrmFollowUpStatus.pending && e.followUpAt != null && e.followUpAt!.isBefore(DateTime.now())).length;
          return RefreshIndicator(onRefresh: () async => ref.invalidate(crmActivitiesProvider), child: ResponsiveContent(child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 96), children: [
            LayoutBuilder(builder: (context, constraints) { final columns = constraints.maxWidth >= 760 ? 3 : constraints.maxWidth >= 420 ? 2 : 1; final width = (constraints.maxWidth - (columns - 1) * 10) / columns; return Wrap(spacing: 10, runSpacing: 10, children: [ _Metric(title: 'إجمالي الأنشطة', value: '${items.length}', icon: Icons.timeline), _Metric(title: 'متابعات معلقة', value: '$pending', icon: Icons.notifications_active_outlined), _Metric(title: 'متأخرة', value: '$overdue', icon: Icons.alarm, danger: overdue > 0), ].map((item) => SizedBox(width: width, child: item)).toList()); }),
            const SizedBox(height: 20),
            Row(children: [Text('الخط الزمني', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)), const Spacer(), Text('${items.length} سجل', style: Theme.of(context).textTheme.bodySmall)]),
            const SizedBox(height: 10),
            if (items.isEmpty) const _EmptyState() else ...items.map((item) => _ActivityCard(item: item, onComplete: () async { try { await ref.read(crmActionsProvider).save(CrmActivity(id: item.id, clientId: item.clientId, clientName: item.clientName, title: item.title, description: item.description, type: item.type, createdAt: item.createdAt, followUpAt: item.followUpAt, priority: item.priority, status: CrmFollowUpStatus.completed, performedByUid: item.performedByUid, outcome: item.outcome)); } catch (e) { if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر تحديث المتابعة: $e'))); } }, onDelete: () => _confirmDelete(context, ref, item), canDelete: policy.valueOrNull?.allows(CodexPermission.deleteCrmActivities) == true, canUpdateFollowUp: policy.valueOrNull?.allows(CodexPermission.manageCrm) == true)),
            const SizedBox(height: 14),
          ])));
        },
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref, CrmActivity item) async {
    final ok = await showDialog<bool>(context: context, builder: (c) => AlertDialog(title: const Text('حذف النشاط؟'), content: Text('سيتم حذف «${item.title}» من سجل العميل.'), actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('حذف'))]));
    if (ok == true) { try { await ref.read(crmActionsProvider).delete(item.id); } catch (e) { if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر حذف النشاط: $e'))); } }
  }
  static String _date(DateTime d) => '${d.day}/${d.month}/${d.year}';
}

class _Metric extends StatelessWidget {
  const _Metric({required this.title, required this.value, required this.icon, this.danger = false});
  final String title, value; final IconData icon; final bool danger;
  @override Widget build(BuildContext context) => Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(icon, color: danger ? Colors.red : Theme.of(context).colorScheme.primary), const SizedBox(height: 8), Text(value, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold, color: danger ? Colors.red : null)), Text(title, maxLines: 2, style: Theme.of(context).textTheme.bodySmall)])));
}
class _ActivityCard extends StatelessWidget {
  const _ActivityCard({required this.item, required this.onComplete, required this.onDelete, required this.canDelete, required this.canUpdateFollowUp});
  final CrmActivity item; final VoidCallback onComplete, onDelete; final bool canDelete, canUpdateFollowUp;
  @override Widget build(BuildContext context) {
    final overdue = item.isFollowUp && item.status == CrmFollowUpStatus.pending && item.followUpAt != null && item.followUpAt!.isBefore(DateTime.now());
    final icon = switch(item.type) { CrmActivityType.call => Icons.call_outlined, CrmActivityType.whatsapp => Icons.chat_outlined, CrmActivityType.email => Icons.email_outlined, CrmActivityType.meeting => Icons.groups_outlined, CrmActivityType.note => Icons.sticky_note_2_outlined, CrmActivityType.followUp => Icons.event_repeat_outlined };
    return Card(margin: const EdgeInsets.only(bottom: 10), child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [CircleAvatar(backgroundColor: Theme.of(context).colorScheme.primaryContainer, child: Icon(icon, color: Theme.of(context).colorScheme.primary)), const SizedBox(width: 10), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(item.title, style: const TextStyle(fontWeight: FontWeight.w700)), Text('${item.clientName} • ${item.typeLabel}', style: Theme.of(context).textTheme.bodySmall)])), if (canDelete) PopupMenuButton<String>(onSelected: (v) { if(v == 'delete') onDelete(); }, itemBuilder: (_) => const [PopupMenuItem(value: 'delete', child: Text('حذف النشاط'))])]),
      if (item.description.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text(item.description)),
      const SizedBox(height: 10), Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [Text('أُضيف ${CrmPage._date(item.createdAt)}', style: Theme.of(context).textTheme.bodySmall), if(item.isFollowUp) Chip(visualDensity: VisualDensity.compact, label: Text(item.statusLabel), backgroundColor: overdue ? Colors.red.withOpacity(.1) : null), if(item.followUpAt != null) Chip(visualDensity: VisualDensity.compact, avatar: const Icon(Icons.event, size: 16), label: Text('الموعد ${CrmPage._date(item.followUpAt!)}')), if(item.isFollowUp) Chip(visualDensity: VisualDensity.compact, label: Text('أولوية ${item.priorityLabel}'))]),
      if(canUpdateFollowUp && item.isFollowUp && item.status == CrmFollowUpStatus.pending) Align(alignment: AlignmentDirectional.centerEnd, child: TextButton.icon(onPressed: onComplete, icon: const Icon(Icons.check_circle_outline), label: const Text('تحديد كمكتملة'))),
    ])));
  }
}
class _EmptyState extends StatelessWidget { const _EmptyState(); @override Widget build(BuildContext context) => const Padding(padding: EdgeInsets.symmetric(vertical: 56), child: Column(children: [Icon(Icons.timeline, size: 48), SizedBox(height: 12), Text('لا توجد أنشطة حتى الآن'), Text('أضف مكالمة أو ملاحظة أو موعد متابعة للبدء.') ])); }
