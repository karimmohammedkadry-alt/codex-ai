import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/localization/codex_localization.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import '../../clients/presentation/clients_providers.dart';
import '../../crm/presentation/crm_providers.dart';
import '../../tasks/presentation/tasks_providers.dart';
import '../../projects/presentation/projects_page.dart';
import '../../ai/presentation/ai_operations_dashboard_panel.dart';

enum CodexHub { business, operations, people, ai, control }

List<Widget> _liveSummary(BuildContext context, WidgetRef ref, AccessPolicy? policy, CodexHub hub) {
  final theme = Theme.of(context);
  final cards = <Widget>[];

  switch (hub) {
    case CodexHub.business:
      if (policy?.allows(CodexPermission.viewClients) == true) {
        cards.add(_HubMetricCard(
          title: 'العملاء النشطون',
          value: ref.watch(clientsDashboardCountProvider).whenData<Object?>((value) => value),
          icon: Icons.people_alt_outlined,
        ));
      }
      if (policy?.allows(CodexPermission.viewCrm) == true) {
        cards.add(_HubMetricCard(
          title: 'المتابعات المعلقة',
          value: ref.watch(crmDashboardSummaryProvider).whenData<Object?>((value) => value['pendingFollowUps'] ?? 0),
          icon: Icons.event_note_outlined,
        ));
      }
      break;
    case CodexHub.operations:
      if (policy?.allows(CodexPermission.viewTasks) == true || policy?.allows(CodexPermission.manageTasks) == true) {
        final tasks = ref.watch(tasksDashboardProvider);
        cards.add(_HubMetricCard(title: 'المهام المفتوحة', value: tasks.whenData<Object?>((value) => value.open), icon: Icons.task_alt_outlined));
        cards.add(_HubMetricCard(title: 'المهام المتأخرة', value: tasks.whenData<Object?>((value) => value.overdue), icon: Icons.warning_amber_rounded, alert: true));
      }
      if (policy?.allows(CodexPermission.viewProjects) == true || policy?.allows(CodexPermission.manageProjects) == true) {
        cards.add(_HubMetricCard(
          title: 'المشروعات',
          value: ref.watch(projectsListProvider).whenData<Object?>((value) => value.length),
          icon: Icons.account_tree_outlined,
        ));
      }
      break;
    case CodexHub.ai:
      // The AI overview owns the single live agent summary; child routes do
      // not repeat this query.
      if (policy?.allows(CodexPermission.viewAi) == true) {
        return [const SizedBox(height: 18), const AiOperationsDashboardPanel()];
      }
      break;
    case CodexHub.people:
    case CodexHub.control:
      break;
  }

  if (cards.isEmpty) return const [];
  return [
    const SizedBox(height: 18),
    Text(codexText(context, 'ملخص مباشر من بيانات مساحة العمل'), style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
    const SizedBox(height: 10),
    LayoutBuilder(builder: (context, constraints) {
      final columns = constraints.maxWidth >= 900 ? 4 : constraints.maxWidth >= 520 ? 2 : 1;
      return GridView.count(
        crossAxisCount: columns,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: columns == 1 ? 3.8 : 2.5,
        children: cards,
      );
    }),
  ];
}

class _HubMetricCard extends StatelessWidget {
  const _HubMetricCard({required this.title, required this.value, required this.icon, this.alert = false});
  final String title;
  final AsyncValue<Object?> value;
  final IconData icon;
  final bool alert;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: (alert ? theme.colorScheme.error : theme.colorScheme.primary).withOpacity(.11),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: alert ? theme.colorScheme.error : theme.colorScheme.primary, size: 20),
          ),
          const SizedBox(width: 11),
          Expanded(child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(codexText(context, title), maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              const SizedBox(height: 4),
              value.when(
                data: (value) => Text(value?.toString() ?? '—', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900, color: alert ? theme.colorScheme.error : theme.colorScheme.onSurface)),
                loading: () => const SizedBox(width: 52, child: LinearProgressIndicator(minHeight: 3)),
                error: (_, __) => Text('—', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
              ),
            ],
          )),
        ]),
      ),
    );
  }
}

class _HubEntry {
  const _HubEntry(this.title, this.subtitle, this.location, this.icon, this.permissions);
  final String title;
  final String subtitle;
  final String location;
  final IconData icon;
  final List<CodexPermission> permissions;
}

class HubOverviewPage extends ConsumerWidget {
  const HubOverviewPage({required this.hub, super.key});
  final CodexHub hub;

  List<_HubEntry> _entries() {
    switch (hub) {
      case CodexHub.business:
        return const [
          _HubEntry('العملاء', 'قاعدة العملاء وملفاتهم وتواصلهم', '/business-center/clients', Icons.people_alt_outlined, [CodexPermission.viewClients, CodexPermission.manageClients]),
          _HubEntry('CRM والمتابعات', 'الفرص والأنشطة ومتابعة العملاء', '/business-center/crm', Icons.hub_outlined, [CodexPermission.viewCrm, CodexPermission.manageCrm]),
          _HubEntry('المبيعات', 'مسار البيع والفرص وعروض الأسعار', '/business-center/sales', Icons.trending_up_rounded, [CodexPermission.viewSales, CodexPermission.manageSales, CodexPermission.createOwnSales]),
          _HubEntry('العقود', 'العقود واتفاقيات العملاء', '/business-center/contracts', Icons.description_outlined, [CodexPermission.viewContracts, CodexPermission.manageContracts]),
        ];
      case CodexHub.operations:
        return const [
          _HubEntry('المشروعات', 'تنظيم مراحل التنفيذ والتسليم', '/operations-center/projects', Icons.account_tree_outlined, [CodexPermission.viewProjects, CodexPermission.manageProjects]),
          _HubEntry('المهام', 'المهام والمسؤوليات والأولويات', '/operations-center/tasks', Icons.task_alt_outlined, [CodexPermission.viewTasks, CodexPermission.manageTasks]),
          _HubEntry('التقويم', 'مواعيد العمل والجدول الموحد', '/operations-center/calendar', Icons.calendar_month_outlined, [CodexPermission.viewTasks, CodexPermission.viewProjects, CodexPermission.viewSocial]),
        ];
      case CodexHub.people:
        return const [
          _HubEntry('إدارة الفريق', 'المستخدمون والأدوار والصلاحيات', '/people-center/users', Icons.groups_2_outlined, [CodexPermission.manageUsers]),
          _HubEntry('المحادثات', 'التواصل الداخلي للفريق', '/people-center/chat', Icons.forum_outlined, [CodexPermission.viewChat]),
          _HubEntry('الحضور', 'الحضور والانصراف والمراجعات', '/people-center/attendance', Icons.access_time_rounded, [CodexPermission.viewAttendance, CodexPermission.viewAllAttendance, CodexPermission.manageAttendance, CodexPermission.reviewAttendance]),
          _HubEntry('الأهداف والأداء', 'متابعة المستهدفات والإنجاز', '/people-center/targets', Icons.track_changes_outlined, [CodexPermission.viewTargets]),
        ];
      case CodexHub.ai:
        return const [
          _HubEntry('المساعد الذكي', 'اسأل CODEX عن بيانات العمل', '/ai-center/assistant', Icons.auto_awesome_outlined, [CodexPermission.viewAi]),
          _HubEntry('AI Agents & Runs', 'إدارة الوكلاء ومراجعة عمليات التشغيل والأدوات', '/ai-center/agents', Icons.smart_toy_outlined, [CodexPermission.viewAi, CodexPermission.manageAi]),
          _HubEntry('الأتمتة', 'تشغيل الإجراءات بناءً على الأحداث', '/ai-center/automation', Icons.bolt_outlined, [CodexPermission.viewAutomation, CodexPermission.manageAutomation]),
          _HubEntry('قاعدة المعرفة', 'المصادر التي يستند إليها الذكاء', '/ai-center/knowledge', Icons.menu_book_outlined, [CodexPermission.viewKnowledge, CodexPermission.manageKnowledge]),
          _HubEntry('التكاملات', 'ربط الخدمات ومصادر البيانات', '/ai-center/integrations', Icons.integration_instructions_outlined, [CodexPermission.viewIntegrations, CodexPermission.manageIntegrations]),
        ];
      case CodexHub.control:
        return const [
          _HubEntry('المراقبة', 'حالة النظام والخدمات', '/control-center/infrastructure', Icons.monitor_heart_outlined, [CodexPermission.viewInfrastructure]),
          _HubEntry('التقارير', 'مؤشرات الأداء والتقارير', '/control-center/reports', Icons.assessment_outlined, [CodexPermission.viewReports]),
          _HubEntry('الموافقات', 'الطلبات التي تحتاج مراجعة', '/control-center/approvals', Icons.fact_check_outlined, [CodexPermission.manageAttendance, CodexPermission.reviewAttendance, CodexPermission.manageTargets, CodexPermission.manageFinance, CodexPermission.manageAi, CodexPermission.manageKnowledge]),
          _HubEntry('سجل التدقيق', 'الأحداث الإدارية والتغييرات', '/control-center/audit', Icons.policy_outlined, [CodexPermission.viewAuditLogs]),
          _HubEntry('الإعدادات', 'إعدادات مساحة العمل', '/control-center/settings', Icons.settings_outlined, [CodexPermission.viewSettings, CodexPermission.manageSettings]),
        ];
    }
  }

  String get _title => switch (hub) {
    CodexHub.business => 'مركز الأعمال',
    CodexHub.operations => 'مركز التشغيل',
    CodexHub.people => 'مركز الفريق',
    CodexHub.ai => 'AI Center',
    CodexHub.control => 'مركز التحكم',
  };

  String get _subtitle => switch (hub) {
    CodexHub.business => 'كل دورة العميل والمبيعات في مساحة واحدة.',
    CodexHub.operations => 'إدارة التنفيذ والمهام والمواعيد من مكان واحد.',
    CodexHub.people => 'إدارة الأفراد والتواصل والأداء حسب صلاحياتك.',
    CodexHub.ai => 'المساعد والوكلاء والأتمتة ومصادر المعرفة.',
    CodexHub.control => 'متابعة صحة النظام والتقارير والإعدادات.',
  };

  IconData get _icon => switch (hub) {
    CodexHub.business => Icons.handshake_outlined,
    CodexHub.operations => Icons.work_outline_rounded,
    CodexHub.people => Icons.groups_2_outlined,
    CodexHub.ai => Icons.auto_awesome_outlined,
    CodexHub.control => Icons.admin_panel_settings_outlined,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final policy = ref.watch(accessPolicyProvider).valueOrNull;
    final entries = _entries().where((entry) {
      if (entry.location == '/control-center/approvals') {
        // Match AccessPolicy.allowsLocation: finance approvals require both
        // finance visibility and finance-management permission.
        return policy?.allows(CodexPermission.reviewAttendance) == true ||
            policy?.allows(CodexPermission.manageAttendance) == true ||
            policy?.allows(CodexPermission.manageTargets) == true ||
            (policy?.allows(CodexPermission.manageFinance) == true &&
                policy?.allows(CodexPermission.viewFinance) == true) ||
            policy?.allows(CodexPermission.manageAi) == true ||
            policy?.allows(CodexPermission.manageKnowledge) == true;
      }
      return entry.permissions.any((permission) => policy?.allows(permission) == true);
    }).toList();
    final theme = Theme.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final columns = width >= 1250 ? 4 : width >= 800 ? 3 : width >= 520 ? 2 : 1;
    return Scaffold(
      appBar: AppBar(
        title: Text(_title, style: const TextStyle(fontWeight: FontWeight.w900)),
        automaticallyImplyLeading: false,
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(width >= 1000 ? 28 : 16, 18, width >= 1000 ? 28 : 16, 32),
        children: [
          Container(
            padding: EdgeInsets.all(width < 520 ? 16 : 22),
            decoration: BoxDecoration(
              boxShadow: [BoxShadow(color: theme.colorScheme.shadow.withOpacity(.06), blurRadius: 24, offset: const Offset(0, 10))],
              gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [theme.colorScheme.primary.withOpacity(.15), theme.colorScheme.surface],
              ),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: theme.colorScheme.outlineVariant.withOpacity(.7)),
            ),
            child: Row(children: [
              Container(
                width: width < 520 ? 46 : 54, height: width < 520 ? 46 : 54,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [theme.colorScheme.primary.withOpacity(.18), theme.colorScheme.secondary.withOpacity(.10)],
                  ),
                  borderRadius: BorderRadius.circular(17),
                  border: Border.all(color: theme.colorScheme.primary.withOpacity(.12)),
                ),
                child: Icon(_icon, color: theme.colorScheme.primary, size: width < 520 ? 23 : 28),
              ),
              const SizedBox(width: 16),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_title, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
                const SizedBox(height: 5),
                Text(codexText(context, _subtitle), style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant, height: 1.45)),
              ])),
            ]),
          ),
          ..._liveSummary(context, ref, policy, hub),
          const SizedBox(height: 22),
          Row(children: [
            Expanded(child: Text(codexText(context, 'الأقسام المتاحة'), style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900))),
            Text('${entries.length}', style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.primary, fontWeight: FontWeight.w900)),
          ]),
          const SizedBox(height: 12),
          if (entries.isEmpty)
            Card(child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(children: [
                Icon(Icons.lock_outline_rounded, size: 30, color: theme.colorScheme.onSurfaceVariant),
                const SizedBox(height: 8),
                Text(codexText(context, 'لا توجد صفحات متاحة لهذا المركز حسب صلاحيات حسابك.'), textAlign: TextAlign.center),
              ]),
            ))
          else
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: entries.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                mainAxisExtent: width < 520 ? 104 : 116,
              ),
              itemBuilder: (context, index) {
                final entry = entries[index];
                return Material(
                  color: theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(18),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => context.go(entry.location),
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: theme.colorScheme.outlineVariant.withOpacity(.72)),
                        boxShadow: [BoxShadow(color: theme.colorScheme.shadow.withOpacity(.035), blurRadius: 14, offset: const Offset(0, 5))],
                      ),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Container(
                          width: 42, height: 42,
                          decoration: BoxDecoration(color: theme.colorScheme.primary.withOpacity(.10), borderRadius: BorderRadius.circular(13)),
                          child: Icon(entry.icon, color: theme.colorScheme.primary, size: 21),
                        ),
                        const SizedBox(width: 12),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(codexText(context, entry.title), maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w900)),
                          const SizedBox(height: 5),
                          Expanded(child: Text(codexText(context, entry.subtitle), maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant, height: 1.35))),
                        ])),
                        Icon(Directionality.of(context) == TextDirection.rtl ? Icons.chevron_left_rounded : Icons.chevron_right_rounded, color: theme.colorScheme.onSurfaceVariant, size: 19),
                      ]),
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}
