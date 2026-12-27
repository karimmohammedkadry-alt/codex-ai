import '../../../core/localization/codex_localization.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/codex_theme.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/widgets/codex_loading_skeleton.dart';
import '../../../core/widgets/codex_page_header.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../clients/domain/client.dart';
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
    final activities = ref.watch(crmActivitiesProvider);
    final policy = ref.watch(accessPolicyProvider);
    final canManageCrm = policy.valueOrNull?.allows(CodexPermission.manageCrm) == true;
    final canCreateActivity = canManageCrm &&
        policy.valueOrNull?.allows(CodexPermission.viewCrm) == true &&
        policy.valueOrNull?.allows(CodexPermission.viewClients) == true;
    final clients = ref.watch(clientsProvider);
    final currentUid = ref.watch(supabaseClientProvider)?.auth.currentUser?.id;
    return Directionality(textDirection: Directionality.of(context), child: Scaffold(
      appBar: AppBar(title: Text(codexText(context, 'CRM والمتابعات'), style: TextStyle(fontWeight: FontWeight.w900)), actions: [
        if (canCreateActivity)
          IconButton(tooltip: codexText(context, 'إضافة نشاط'), onPressed: () => _showCreateDialog(context, ref), icon: const Icon(Icons.add_circle_outline)),
      ]),
      floatingActionButton: canCreateActivity
          ? FloatingActionButton.extended(onPressed: () => _showCreateDialog(context, ref), icon: const Icon(Icons.add), label: Text(codexText(context, 'إضافة نشاط')))
          : null,
      body: activities.when(
        loading: () => const CodexLoadingSkeleton(),
        error: (e, _) => Center(child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(codexText(context, 'تعذر تحميل سجل العملاء. تحقق من الاتصال والصلاحيات ثم حاول مرة أخرى.'), textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => ref.invalidate(crmActivitiesProvider),
              icon: const Icon(Icons.refresh),
              label: Text(codexText(context, 'إعادة المحاولة')),
            ),
          ]),
        )),
        data: (items) {
          final pending = items.where((e) => e.isFollowUp && e.status == CrmFollowUpStatus.pending).length;
          final overdue = items.where((e) => e.isFollowUp && e.status == CrmFollowUpStatus.pending && e.followUpAt != null && e.followUpAt!.isBefore(DateTime.now())).length;
          var searchQuery = '';
          var pendingOnly = false;
          var overdueOnly = false;
          var mineOnly = false;
          var typeFilter = 'all';
          return StatefulBuilder(builder: (context, setLocalState) {
            final normalized = searchQuery.trim().toLowerCase();
            final visibleItems = items.where((item) {
              final matchesSearch = normalized.isEmpty ||
                  item.clientName.toLowerCase().contains(normalized) ||
                  item.title.toLowerCase().contains(normalized) ||
                  item.description.toLowerCase().contains(normalized) ||
                  item.clientPhone.contains(normalized) ||
                  (item.outcome?.toLowerCase().contains(normalized) ?? false);
              final matchesPending = !pendingOnly ||
                  (item.isFollowUp && item.status == CrmFollowUpStatus.pending);
              final matchesOverdue = !overdueOnly ||
                  (item.isFollowUp && item.status == CrmFollowUpStatus.pending &&
                   item.followUpAt != null && item.followUpAt!.isBefore(DateTime.now()));
              final matchesMine = !mineOnly || item.performedByUid == currentUid;
              final matchesType = typeFilter == 'all' || item.type.databaseValue == typeFilter;
              return matchesSearch && matchesPending && matchesOverdue && matchesMine && matchesType;
            }).toList();
            return RefreshIndicator(
              onRefresh: () async => ref.invalidate(crmActivitiesProvider),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 100),
                children: [
                  const _CrmHero(),
                  const SizedBox(height: 14),
                  LayoutBuilder(builder: (context, box) {
                    final columns = box.maxWidth >= 720 ? 3 : box.maxWidth >= 420 ? 2 : 1;
                    final width = (box.maxWidth - 10 * (columns - 1)) / columns;
                    return Wrap(spacing: 10, runSpacing: 10, children: [
                      SizedBox(width: width, child: _Metric(title: codexText(context, 'إجمالي الأنشطة'), value: '${items.length}', icon: Icons.timeline)),
                      SizedBox(width: width, child: _Metric(title: codexText(context, 'متابعات معلقة'), value: '$pending', icon: Icons.notifications_active_outlined)),
                      SizedBox(width: width, child: _Metric(title: codexText(context, 'متأخرة'), value: '$overdue', icon: Icons.alarm, danger: overdue > 0)),
                    ]);
                  }),
                  const SizedBox(height: 18),
                  TextField(
                    onChanged: (value) => setLocalState(() => searchQuery = value),
                    textDirection: Directionality.of(context),
                    decoration: InputDecoration(
                      prefixIcon: Icon(Icons.search_rounded),
                      hintText: codexText(context, 'ابحث باسم العميل أو النشاط أو التفاصيل'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: FilterChip(
                      avatar: const Icon(Icons.pending_actions_outlined, size: 18),
                      label: Text(codexText(context, 'المتابعات المعلقة فقط')),
                      selected: pendingOnly,
                      onSelected: (value) => setLocalState(() => pendingOnly = value),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilterChip(
                        avatar: const Icon(Icons.alarm, size: 17),
                        label: Text(codexText(context, 'المتأخرة فقط')),
                        selected: overdueOnly,
                        onSelected: (value) => setLocalState(() => overdueOnly = value),
                      ),
                      if (currentUid != null)
                        FilterChip(
                          avatar: const Icon(Icons.person_outline, size: 17),
                          label: Text(codexText(context, 'أنشطتي')),
                          selected: mineOnly,
                          onSelected: (value) => setLocalState(() => mineOnly = value),
                        ),
                      for (final option in const [
                        ('all', 'كل الأنواع'),
                        ('call', 'مكالمات'),
                        ('whatsapp', 'واتساب'),
                        ('email', 'بريد'),
                        ('meeting', 'اجتماعات'),
                        ('note', 'ملاحظات'),
                        ('follow_up', 'متابعات'),
                      ])
                        ChoiceChip(
                          label: Text(option.$2),
                          selected: typeFilter == option.$1,
                          onSelected: (_) => setLocalState(() => typeFilter = option.$1),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(children: [
                    Text(codexText(context, 'الخط الزمني'), style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
                    const Spacer(),
                    Text('${visibleItems.length} ${codexText(context, 'من')} ${items.length} ${codexText(context, 'سجل')}', style: Theme.of(context).textTheme.bodySmall),
                  ]),
                  const SizedBox(height: 10),
                  if (items.isEmpty)
                    _EmptyState()
                  else if (visibleItems.isEmpty)
                    Padding(
                      padding: EdgeInsets.symmetric(vertical: 32),
                      child: Center(child: Text(codexText(context, 'لا توجد أنشطة تطابق البحث أو التصفية.'))),
                    )
                  else if (MediaQuery.sizeOf(context).width >= 1000)
                    _ActivityTable(
                      items: visibleItems,
                      canDelete: (item) => !item.isSalesActivity &&
                          policy.valueOrNull?.allows(CodexPermission.deleteCrmActivities) == true,
                      canComplete: (item) => !item.isSalesActivity && canManageCrm,
                      onComplete: (item) async {
                        try {
                          await ref.read(crmActionsProvider).save(CrmActivity(
                            id: item.id, clientId: item.clientId, clientName: item.clientName,
                            title: item.title, description: item.description, type: item.type,
                            createdAt: item.createdAt, followUpAt: item.followUpAt,
                            priority: item.priority, status: CrmFollowUpStatus.completed,
                            performedByUid: item.performedByUid, outcome: item.outcome,
                          ));
                        } catch (error) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                              content: Text(codexText(context, 'تعذر تحديث المتابعة. تحقق من الحالة الحالية والصلاحيات وحاول مرة أخرى.')),
                            ));
                          }
                        }
                      },
                      onDelete: (item) => _confirmDelete(context, ref, item),
                    )
                  else
                    ...visibleItems.map((item) => _ActivityCard(
                      item: item,
                      onComplete: () async {
                        try {
                          await ref.read(crmActionsProvider).save(CrmActivity(
                            id: item.id, clientId: item.clientId, clientName: item.clientName,
                            title: item.title, description: item.description, type: item.type,
                            createdAt: item.createdAt, followUpAt: item.followUpAt,
                            priority: item.priority, status: CrmFollowUpStatus.completed,
                            performedByUid: item.performedByUid, outcome: item.outcome,
                          ));
                        } catch (error) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                              content: Text(codexText(context, 'تعذر تحديث المتابعة. تحقق من الحالة الحالية والصلاحيات وحاول مرة أخرى.')),
                            ));
                          }
                        }
                      },
                      onDelete: () => _confirmDelete(context, ref, item),
                      canDelete: !item.isSalesActivity && policy.valueOrNull?.allows(CodexPermission.deleteCrmActivities) == true,
                      canComplete: !item.isSalesActivity && canManageCrm,
                    )),
                  const SizedBox(height: 14),
                  clients.when(
                    data: (list) => Text('${codexText(context, 'العملاء المرتبطون بالسجل')}: ${list.length}', style: Theme.of(context).textTheme.bodySmall),
                    loading: () => const SizedBox.shrink(),
                    error: (_, __) => const SizedBox.shrink(),
                  ),
                ],
              ),
            );
          });
        },
      ),
    ));
  }

  Future<void> _showCreateDialog(BuildContext context, WidgetRef ref) async {
    final policy = ref.read(accessPolicyProvider).valueOrNull;
    final canCreate = policy?.allows(CodexPermission.viewCrm) == true &&
        policy?.allows(CodexPermission.manageCrm) == true &&
        policy?.allows(CodexPermission.viewClients) == true;
    if (!canCreate) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(codexText(context, 'لا تملك صلاحيات عرض CRM وإدارته وعرض العملاء لإضافة نشاط.'))),
        );
      }
      return;
    }
    List<Client> clients;
    try {
      clients = await ref.read(clientsProvider.future);
    } catch (error) {
      ref.invalidate(clientsProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(codexText(context, 'تعذر تحميل قائمة العملاء. تحقق من الصلاحيات والاتصال ثم حاول مرة أخرى.')),
        ));
      }
      return;
    }
    if (!context.mounted) return;
    if (clients.isEmpty) { ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'أضف عميلًا أولًا حتى تتمكن من ربط النشاط به.')))); return; }
    final formKey = GlobalKey<FormState>();
    final title = TextEditingController(); final description = TextEditingController(); final outcome = TextEditingController();
    var client = clients.first; var type = CrmActivityType.call; var priority = CrmPriority.medium; var due = DateTime.now().add(const Duration(days: 1)); var scheduleFollowUp = false;
    await showDialog<void>(context: context, builder: (dialogContext) => StatefulBuilder(builder: (context, setState) => AlertDialog(
      title: Text(codexText(context, 'إضافة نشاط للعميل')),
      content: SizedBox(width: MediaQuery.sizeOf(context).width < 540 ? MediaQuery.sizeOf(context).width * .78 : 460, child: SingleChildScrollView(child: Form(key: formKey, child: Column(mainAxisSize: MainAxisSize.min, children: [
        DropdownButtonFormField(items: clients.map((c) => DropdownMenuItem(value: c, child: Text(c.name))).toList(), value: client, decoration: InputDecoration(labelText: codexText(context, 'العميل')), onChanged: (v) { if (v != null) setState(() => client = v); }),
        SizedBox(height: 10), DropdownButtonFormField<CrmActivityType>(value: type, decoration: InputDecoration(labelText: codexText(context, 'نوع النشاط')), items: CrmActivityType.values.map((v) => DropdownMenuItem(value: v, child: Text(switch(v) { CrmActivityType.call => codexText(context, 'مكالمة'), CrmActivityType.whatsapp => codexText(context, 'واتساب'), CrmActivityType.email => codexText(context, 'بريد إلكتروني'), CrmActivityType.meeting => codexText(context, 'اجتماع'), CrmActivityType.note => codexText(context, 'ملاحظة'), CrmActivityType.followUp => codexText(context, 'متابعة') }))).toList(), onChanged: (v) { if(v != null) setState(() { type = v; if (v == CrmActivityType.followUp) scheduleFollowUp = true; }); }),
        SizedBox(height: 10), TextFormField(controller: title, decoration: InputDecoration(labelText: codexText(context, 'عنوان النشاط')), validator: (v) => v == null || v.trim().isEmpty ? codexText(context, 'أدخل عنوان النشاط') : null),
        SizedBox(height: 10), TextFormField(controller: description, maxLines: 3, decoration: InputDecoration(labelText: codexText(context, 'التفاصيل / الملاحظات'))),
        SizedBox(height: 10), TextFormField(controller: outcome, maxLines: 2, decoration: InputDecoration(labelText: codexText(context, 'نتيجة التواصل (اختياري)'), hintText: codexText(context, 'مثال: مهتم — طلب عرض سعر — لم يرد'))),
        const SizedBox(height: 8),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: scheduleFollowUp || type == CrmActivityType.followUp,
          title: Text(codexText(context, 'تحديد موعد متابعة لاحقة')),
          onChanged: type == CrmActivityType.followUp
              ? null
              : (value) => setState(() => scheduleFollowUp = value == true),
        ),
        if (type == CrmActivityType.followUp || scheduleFollowUp) ...[
          SizedBox(height: 10), DropdownButtonFormField<CrmPriority>(value: priority, decoration: InputDecoration(labelText: codexText(context, 'الأولوية')), items: CrmPriority.values.map((v) => DropdownMenuItem(value: v, child: Text(switch(v) { CrmPriority.low => codexText(context, 'منخفضة'), CrmPriority.medium => codexText(context, 'متوسطة'), CrmPriority.high => codexText(context, 'عالية') }))).toList(), onChanged: (v) { if(v != null) setState(() => priority = v); }),
          const SizedBox(height: 8), ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.event), title: Text(codexText(context, 'موعد المتابعة')), subtitle: Text(_date(due)), trailing: TextButton(onPressed: () async { final picked = await showDatePicker(context: context, initialDate: due, firstDate: DateTime.now().subtract(const Duration(days: 365)), lastDate: DateTime.now().add(const Duration(days: 3650))); if (picked != null) setState(() => due = picked); }, child: Text(codexText(context, 'تغيير')))),
        ],
      ])))),
      actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(codexText(context, 'إلغاء'))), FilledButton(onPressed: () async {
         if (!formKey.currentState!.validate()) return;
         final now = DateTime.now();
         try {
           await ref.read(crmActionsProvider).save(CrmActivity(
             id: generateUuidV4(), clientId: client.id, clientName: client.name,
             title: title.text.trim(), description: description.text.trim(), type: type,
             createdAt: now,
             followUpAt: (type == CrmActivityType.followUp || scheduleFollowUp) ? due : null,
             priority: priority,
             outcome: outcome.text.trim().isEmpty ? null : outcome.text.trim(),
           ));
           if (dialogContext.mounted) Navigator.pop(dialogContext);
         } catch (error) {
           if (dialogContext.mounted) {
             ScaffoldMessenger.of(dialogContext).showSnackBar(SnackBar(
               content: Text(codexText(context, 'تعذر حفظ النشاط. راجع البيانات والصلاحيات وحاول مرة أخرى.')),
             ));
           }
         }
       }, child: Text(codexText(context, 'حفظ النشاط')))],
    )));
    title.dispose(); description.dispose(); outcome.dispose();
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref, CrmActivity item) async {
    final ok = await showDialog<bool>(context: context, builder: (c) => AlertDialog(title: Text(codexText(context, 'حذف النشاط؟')), content: Text('${codexText(context, 'سيتم حذف')} «${item.title}» ${codexText(context, 'من سجل العميل')}.'), actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: Text(codexText(context, 'إلغاء'))), FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(codexText(context, 'حذف')))]));
    if (ok == true) {
      try {
        await ref.read(crmActionsProvider).delete(item.id);
      } catch (error) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(codexText(context, 'تعذر حذف النشاط. تحقق من الصلاحيات وحاول مرة أخرى.')),
          ));
        }
      }
    }
  }
  static String _date(DateTime d) => '${d.day}/${d.month}/${d.year}';
}

class _Metric extends StatelessWidget {
  const _Metric({required this.title, required this.value, required this.icon, this.danger = false});
  final String title, value;
  final IconData icon;
  final bool danger;
  @override
  Widget build(BuildContext context) {
    final color = danger ? CodexColors.danger : CodexColors.primary;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: CodexColors.border)),
      child: Row(children: [
        Container(width: 38, height: 38, decoration: BoxDecoration(color: color.withOpacity(.09), borderRadius: BorderRadius.circular(12)), child: Icon(icon, color: color, size: 20)),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(value, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900, color: danger ? color : null)),
          Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
        ])),
      ]),
    );
  }
}

class _ActivityTable extends StatelessWidget {
  const _ActivityTable({
    required this.items,
    required this.canDelete,
    required this.canComplete,
    required this.onComplete,
    required this.onDelete,
  });

  final List<CrmActivity> items;
  final bool Function(CrmActivity item) canDelete;
  final bool Function(CrmActivity item) canComplete;
  final ValueChanged<CrmActivity> onComplete;
  final ValueChanged<CrmActivity> onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          headingRowHeight: 50,
          columnSpacing: 24,
          horizontalMargin: 18,
          columns: [
            DataColumn(label: Text(codexText(context, 'النشاط'))),
            DataColumn(label: Text(codexText(context, 'العميل'))),
            DataColumn(label: Text(codexText(context, 'النوع'))),
            DataColumn(label: Text(codexText(context, 'تاريخ الإضافة'))),
            DataColumn(label: Text(codexText(context, 'المتابعة'))),
            DataColumn(label: Text(codexText(context, 'الحالة'))),
            DataColumn(label: Text(codexText(context, 'الإجراءات'))),
          ],
          rows: items.map((item) {
            final overdue = item.isFollowUp &&
                item.status == CrmFollowUpStatus.pending &&
                item.followUpAt != null &&
                item.followUpAt!.isBefore(DateTime.now());
            final statusColor = overdue
                ? theme.colorScheme.error
                : item.status == CrmFollowUpStatus.completed
                    ? theme.colorScheme.secondary
                    : theme.colorScheme.primary;
            return DataRow(cells: [
              DataCell(SizedBox(
                width: 220,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w800)),
                    if (item.description.trim().isNotEmpty)
                      Text(item.description, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                  ],
                ),
              )),
              DataCell(SizedBox(width: 145, child: Text(item.clientName,
                  maxLines: 1, overflow: TextOverflow.ellipsis))),
              DataCell(Text(codexText(context, item.typeLabel))),
              DataCell(Text(CrmPage._date(item.createdAt))),
              DataCell(Text(item.followUpAt == null ? '—' : CrmPage._date(item.followUpAt!))),
              DataCell(item.isFollowUp
                  ? Chip(
                      visualDensity: VisualDensity.compact,
                      label: Text(codexText(context, item.statusLabel)),
                      backgroundColor: statusColor.withOpacity(.10),
                      side: BorderSide(color: statusColor.withOpacity(.24)),
                      labelStyle: TextStyle(color: statusColor, fontWeight: FontWeight.w700),
                    )
                  : const Text('—')),
              DataCell(Row(mainAxisSize: MainAxisSize.min, children: [
                if (canComplete(item) && item.isFollowUp && item.status == CrmFollowUpStatus.pending)
                  IconButton(
                    tooltip: codexText(context, 'تحديد كمكتملة'),
                    onPressed: () => onComplete(item),
                    icon: const Icon(Icons.check_circle_outline_rounded),
                    color: theme.colorScheme.secondary,
                  ),
                if (canDelete(item))
                  IconButton(
                    tooltip: codexText(context, 'حذف النشاط'),
                    onPressed: () => onDelete(item),
                    icon: const Icon(Icons.delete_outline_rounded),
                    color: theme.colorScheme.error,
                  ),
              ])),
            ]);
          }).toList(),
        ),
      ),
    );
  }
}

class _ActivityCard extends StatelessWidget {
  const _ActivityCard({required this.item, required this.onComplete, required this.onDelete, required this.canDelete, required this.canComplete});
  final CrmActivity item; final VoidCallback onComplete, onDelete; final bool canDelete, canComplete;
  @override Widget build(BuildContext context) {
    final overdue = item.isFollowUp && item.status == CrmFollowUpStatus.pending && item.followUpAt != null && item.followUpAt!.isBefore(DateTime.now());
    final icon = switch(item.type) { CrmActivityType.call => Icons.call_outlined, CrmActivityType.whatsapp => Icons.chat_outlined, CrmActivityType.email => Icons.email_outlined, CrmActivityType.meeting => Icons.groups_outlined, CrmActivityType.note => Icons.sticky_note_2_outlined, CrmActivityType.followUp => Icons.event_repeat_outlined };
    return Card(margin: const EdgeInsets.only(bottom: 10), child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [CircleAvatar(backgroundColor: Theme.of(context).colorScheme.primaryContainer, child: Icon(icon, color: Theme.of(context).colorScheme.primary)), const SizedBox(width: 10), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(item.title, style: const TextStyle(fontWeight: FontWeight.w700)), Text('${item.clientName} • ${codexText(context, item.typeLabel)}${item.isSalesActivity ? ' • ${codexText(context, 'سجل المبيعات')}' : ''}', style: Theme.of(context).textTheme.bodySmall)])), if (canDelete) PopupMenuButton<String>(onSelected: (v) { if(v == 'delete') onDelete(); }, itemBuilder: (_) => [PopupMenuItem(value: 'delete', child: Text(codexText(context, 'حذف النشاط')))])]),
      if (item.clientPhone.trim().isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Row(
            children: [
              const Icon(Icons.phone_outlined, size: 17),
              const SizedBox(width: 7),
              Expanded(child: SelectableText(item.clientPhone, style: const TextStyle(fontWeight: FontWeight.w700))),
              OutlinedButton.icon(
                onPressed: () async {
                  final phone = item.clientPhone.replaceAll(RegExp(r'[^0-9+]'), '');
                  final uri = Uri(scheme: 'tel', path: phone);
                  if (!await launchUrl(uri, mode: LaunchMode.externalApplication) && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر فتح تطبيق الاتصال.'))));
                  }
                },
                icon: const Icon(Icons.call_outlined, size: 16),
                label: Text(codexText(context, 'اتصال')),
              ),
              if (RegExp(r'^[^\\s@]+@[^\\s@]+\\.[^\\s@]+ Padding(padding: const EdgeInsets.only(top: 10), child: Text(item.description)),
      if ((item.outcome ?? '').trim().isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.check_circle_outline, size: 17, color: Theme.of(context).colorScheme.secondary),
            const SizedBox(width: 7),
            Expanded(child: Text('${codexText(context, 'النتيجة')}: ${item.outcome}', style: const TextStyle(fontWeight: FontWeight.w600))),
          ]),
        ),
      const SizedBox(height: 10), Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [Text('${codexText(context, 'أُضيف')} ${CrmPage._date(item.createdAt)}', style: Theme.of(context).textTheme.bodySmall), if(item.isFollowUp) Chip(visualDensity: VisualDensity.compact, label: Text(codexText(context, item.statusLabel)), backgroundColor: overdue ? Colors.red.withOpacity(.1) : null), if(item.followUpAt != null) Chip(visualDensity: VisualDensity.compact, avatar: const Icon(Icons.event, size: 16), label: Text('${codexText(context, 'الموعد')} ${CrmPage._date(item.followUpAt!)}')), if(item.isFollowUp) Chip(visualDensity: VisualDensity.compact, label: Text('${codexText(context, 'أولوية')} ${codexText(context, item.priorityLabel)}'))]),
      if(canComplete && item.isFollowUp && item.status == CrmFollowUpStatus.pending) Align(alignment: AlignmentDirectional.centerEnd, child: TextButton.icon(onPressed: onComplete, icon: const Icon(Icons.check_circle_outline), label: Text(codexText(context, 'تحديد كمكتملة')))),
    ])));
  }
}
class _EmptyState extends StatelessWidget { _EmptyState(); @override Widget build(BuildContext context) => Padding(padding: EdgeInsets.symmetric(vertical: 56), child: Column(children: [Icon(Icons.timeline, size: 48), SizedBox(height: 12), Text(codexText(context, 'لا توجد أنشطة حتى الآن')), Text(codexText(context, 'أضف مكالمة أو ملاحظة أو موعد متابعة للبدء.')) ])); }


class _CrmHero extends StatelessWidget {
  const _CrmHero();
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: theme.colorScheme.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: CodexColors.border)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(width: 46, height: 46, decoration: BoxDecoration(color: CodexColors.blueTint, borderRadius: BorderRadius.circular(14)), child: const Icon(Icons.hub_outlined, color: CodexColors.primary)),
        const SizedBox(width: 13),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(codexText(context, 'مركز الأعمال / علاقات العملاء'), style: theme.textTheme.labelSmall?.copyWith(color: CodexColors.primary, fontWeight: FontWeight.w900, letterSpacing: .5)),
          const SizedBox(height: 4),
          Text(codexText(context, 'مركز متابعة علاقات العملاء'), style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
          const SizedBox(height: 5),
          Text(codexText(context, 'كل مكالمة ورسالة واجتماع وموعد متابعة في سجل واحد؛ اعرف المطلوب الآن، والمتأخر، وآخر تواصل مع كل عميل.'), style: theme.textTheme.bodyMedium?.copyWith(color: CodexColors.secondary, height: 1.55)),
        ])),
      ]),
    );
  }
}
).hasMatch(item.clientEmail.trim()))
                OutlinedButton.icon(
                  onPressed: () async {
                    final uri = Uri(
                      scheme: 'mailto',
                      path: item.clientEmail.trim(),
                      queryParameters: {'subject': codexText(context, 'متابعة من CODEX')},
                    );
                    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(codexText(context, 'تعذر فتح تطبيق البريد الإلكتروني.'))),
                      );
                    }
                  },
                  icon: const Icon(Icons.email_outlined, size: 16),
                  label: Text(codexText(context, 'بريد')),
                ),
            ],
          ),
        ),
      if (item.description.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text(item.description)),
      if ((item.outcome ?? '').trim().isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.check_circle_outline, size: 17, color: Theme.of(context).colorScheme.secondary),
            const SizedBox(width: 7),
            Expanded(child: Text('${codexText(context, 'النتيجة')}: ${item.outcome}', style: const TextStyle(fontWeight: FontWeight.w600))),
          ]),
        ),
      const SizedBox(height: 10), Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [Text('${codexText(context, 'أُضيف')} ${CrmPage._date(item.createdAt)}', style: Theme.of(context).textTheme.bodySmall), if(item.isFollowUp) Chip(visualDensity: VisualDensity.compact, label: Text(codexText(context, item.statusLabel)), backgroundColor: overdue ? Colors.red.withOpacity(.1) : null), if(item.followUpAt != null) Chip(visualDensity: VisualDensity.compact, avatar: const Icon(Icons.event, size: 16), label: Text('${codexText(context, 'الموعد')} ${CrmPage._date(item.followUpAt!)}')), if(item.isFollowUp) Chip(visualDensity: VisualDensity.compact, label: Text('${codexText(context, 'أولوية')} ${codexText(context, item.priorityLabel)}'))]),
      if(canComplete && item.isFollowUp && item.status == CrmFollowUpStatus.pending) Align(alignment: AlignmentDirectional.centerEnd, child: TextButton.icon(onPressed: onComplete, icon: const Icon(Icons.check_circle_outline), label: Text(codexText(context, 'تحديد كمكتملة')))),
    ])));
  }
}
class _EmptyState extends StatelessWidget { _EmptyState(); @override Widget build(BuildContext context) => Padding(padding: EdgeInsets.symmetric(vertical: 56), child: Column(children: [Icon(Icons.timeline, size: 48), SizedBox(height: 12), Text(codexText(context, 'لا توجد أنشطة حتى الآن')), Text(codexText(context, 'أضف مكالمة أو ملاحظة أو موعد متابعة للبدء.')) ])); }


class _CrmHero extends StatelessWidget {
  const _CrmHero();
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: theme.colorScheme.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: CodexColors.border)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(width: 46, height: 46, decoration: BoxDecoration(color: CodexColors.blueTint, borderRadius: BorderRadius.circular(14)), child: const Icon(Icons.hub_outlined, color: CodexColors.primary)),
        const SizedBox(width: 13),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(codexText(context, 'مركز الأعمال / علاقات العملاء'), style: theme.textTheme.labelSmall?.copyWith(color: CodexColors.primary, fontWeight: FontWeight.w900, letterSpacing: .5)),
          const SizedBox(height: 4),
          Text(codexText(context, 'مركز متابعة علاقات العملاء'), style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
          const SizedBox(height: 5),
          Text(codexText(context, 'كل مكالمة ورسالة واجتماع وموعد متابعة في سجل واحد؛ اعرف المطلوب الآن، والمتأخر، وآخر تواصل مع كل عميل.'), style: theme.textTheme.bodyMedium?.copyWith(color: CodexColors.secondary, height: 1.55)),
        ])),
      ]),
    );
  }
}
