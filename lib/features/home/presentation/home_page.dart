import '../../../core/localization/codex_localization.dart';
import 'dart:ui' show FontFeature;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/providers/core_providers.dart';
import '../../clients/presentation/clients_providers.dart';
import '../../tasks/presentation/tasks_providers.dart';
import '../../crm/presentation/crm_providers.dart';
import '../../ai/presentation/ai_operations_dashboard_panel.dart';
import '../../erp/presentation/finance_panels.dart';
import '../../../core/security/access_policy.dart';
import '../../../core/theme/codex_theme.dart';
import '../../../core/updates/codex_seasonal_banner.dart';

class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  Future<void> _confirmSignOut(BuildContext context, WidgetRef ref) async {
    final shouldSignOut = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.logout_rounded),
        title: Text(codexText(context, 'تسجيل الخروج')),
        content: Text(codexText(context, 'هل أنت متأكد أنك تريد تسجيل الخروج من مساحة عمل CODEX؟')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(codexText(context, 'إلغاء')),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            icon: const Icon(Icons.logout_rounded, size: 18),
            label: Text(codexText(context, 'تسجيل الخروج')),
          ),
        ],
      ),
    );
    if (shouldSignOut != true || !context.mounted) return;
    try {
      await ref.read(sessionRepositoryProvider).signOut();
      if (context.mounted) context.go('/login');
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(codexText(context, 'تعذر تسجيل الخروج، حاول مرة أخرى'))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hour = DateTime.now().hour;
    final greeting = hour < 12 ? 'صباح الخير' : hour < 17 ? 'نهارك سعيد' : 'مساء الخير';
    final access = ref.watch(accessPolicyProvider);
    final policy = access.valueOrNull;
    // Do not issue dashboard data requests for modules the current user cannot view.
    final clientCount = policy?.allows(CodexPermission.viewClients) == true
        ? ref.watch(clientsDashboardCountProvider) : null;
    final canReadTasks = policy?.allows(CodexPermission.viewTasks) == true ||
        policy?.allows(CodexPermission.manageTasks) == true;
    final taskDashboard = canReadTasks ? ref.watch(tasksDashboardProvider) : null;
    final crmSummary = policy?.allows(CodexPermission.viewCrm) == true
        ? ref.watch(crmDashboardSummaryProvider) : null;
    final recentActivities = policy?.allows(CodexPermission.viewCrm) == true
        ? ref.watch(crmDashboardRecentActivitiesProvider) : null;
    final theme = Theme.of(context);
    return Directionality(textDirection: Directionality.of(context), child: Scaffold(
      appBar: MediaQuery.sizeOf(context).width < 850 ? AppBar(
        title: const Text('CODEX', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1.1)),
        actions: [
          if (policy?.allows(CodexPermission.viewNotifications) == true)
            IconButton(onPressed: () => context.push('/notifications'), tooltip: codexText(context, 'الإشعارات'), icon: const Icon(Icons.notifications_none_rounded)),
          IconButton(
            tooltip: codexText(context, 'تسجيل الخروج'),
            icon: const Icon(Icons.logout_rounded),
            onPressed: () => _confirmSignOut(context, ref),
          ),
          const SizedBox(width: 8),
        ],
      ) : null,
      body: LayoutBuilder(builder: (context, constraints) {
        final wide = constraints.maxWidth >= 1050;
        final pageWidth = constraints.maxWidth > 1500 ? 1450.0 : constraints.maxWidth;
        return Center(child: SizedBox(width: pageWidth, child: ListView(
          padding: EdgeInsets.fromLTRB(wide ? 30 : 16, 20, wide ? 30 : 16, 32),
          children: [
            Container(
              padding: EdgeInsets.all(wide ? 26 : 20),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: theme.dividerColor.withOpacity(.85)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(theme.brightness == Brightness.dark ? .10 : .025),
                    blurRadius: 20,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: LayoutBuilder(builder: (context, headerConstraints) {
                final compactHeader = headerConstraints.maxWidth < 620;
                final identity = Row(
                  children: [
                    Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary.withOpacity(.09),
                        borderRadius: BorderRadius.circular(15),
                        border: Border.all(color: theme.colorScheme.primary.withOpacity(.12)),
                      ),
                      child: Icon(Icons.space_dashboard_rounded, color: theme.colorScheme.primary, size: 25),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            codexText(context, 'مساحة عمل CODEX'),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.primary,
                              fontWeight: FontWeight.w900,
                              letterSpacing: .35,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            codexText(context, 'لوحة متابعة أعمالك'),
                            style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
                final dateLabel = '${DateTime.now().day}/${DateTime.now().month}/${DateTime.now().year}';
                final dateChip = Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest.withOpacity(.55),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: theme.dividerColor.withOpacity(.7)),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.calendar_today_outlined, size: 15, color: theme.colorScheme.onSurfaceVariant),
                    const SizedBox(width: 8),
                    Text(dateLabel, style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w800)),
                  ]),
                );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (compactHeader) ...[
                      identity,
                      const SizedBox(height: 16),
                      dateChip,
                    ] else
                      Row(children: [Expanded(child: identity), dateChip]),
                    const SizedBox(height: 22),
                    Text(
                      codexText(context, greeting),
                      style: theme.textTheme.headlineMedium?.copyWith(fontSize: wide ? 28 : 24),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      codexText(context, 'تابع أولوياتك والمهام وحركة العملاء من مكان واحد.'),
                      style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ],
                );
              }),
            ),
            const SizedBox(height: 16),
            const CodexSeasonalBanner(),
            const SizedBox(height: 24),
            Row(children: [
              Expanded(child: Text(codexText(context, 'نظرة عامة'), style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900))),
              Text(codexText(context, 'مساحة العمل'), style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            ]),
            const SizedBox(height: 12),
            LayoutBuilder(builder: (context, c) {
              final cols = c.maxWidth >= 900 ? 4 : c.maxWidth >= 340 ? 2 : 1;
              final width = (c.maxWidth - (cols - 1) * 12) / cols;
              return Wrap(spacing: 12, runSpacing: 12, children: [
                if (clientCount != null)
                  SizedBox(width: width, child: _MetricCard(title: codexText(context, 'العملاء'), icon: Icons.people_alt_outlined, color: const Color(0xFF2563EB), value: clientCount.when(data: (v) => '$v', loading: () => '…', error: (_,__) => '—'), foot: codexText(context, 'إجمالي العملاء المسجلين'))),
                if (taskDashboard != null) ...[
                  SizedBox(width: width, child: _MetricCard(title: codexText(context, 'كل المهام'), icon: Icons.task_alt_outlined, color: const Color(0xFF1D4ED8), value: taskDashboard.when(data: (v) => '${v.total}', loading: () => '…', error: (_,__) => '—'), foot: codexText(context, 'كل المهام المسندة لفريقك'))),
                  SizedBox(width: width, child: _MetricCard(title: codexText(context, 'مهام مفتوحة'), icon: Icons.pending_actions_outlined, color: const Color(0xFF3B82F6), value: taskDashboard.when(data: (v) => '${v.open}', loading: () => '…', error: (_,__) => '—'), foot: codexText(context, 'تحتاج متابعة'))),
                  SizedBox(width: width, child: _MetricCard(title: codexText(context, 'مهام متأخرة'), icon: Icons.warning_amber_rounded, color: const Color(0xFFDC2626), value: taskDashboard.when(data: (v) => '${v.overdue}', loading: () => '…', error: (_,__) => '—'), foot: codexText(context, 'تحتاج تدخل'))),
                ],
                if (crmSummary != null) ...[
                  SizedBox(width: width, child: _MetricCard(title: codexText(context, 'أنشطة CRM'), icon: Icons.hub_outlined, color: const Color(0xFF2563EB), value: crmSummary.when(data: (v) => '${v['activities'] ?? 0}', loading: () => '…', error: (_,__) => '—'), foot: codexText(context, 'تفاعلات الفريق مع العملاء'))),
                  SizedBox(width: width, child: _MetricCard(title: codexText(context, 'متابعات معلقة'), icon: Icons.event_repeat_outlined, color: const Color(0xFF60A5FA), value: crmSummary.when(data: (v) => '${v['pendingFollowUps'] ?? 0}', loading: () => '…', error: (_,__) => '—'), foot: codexText(context, 'فرص لا تفقدها'))),
                ],
              ]);
            }),
            if (access.maybeWhen(data: (p) => p.allows(CodexPermission.viewFinance), orElse: () => false)) ...[
              const SizedBox(height: 18),
              const FinanceOperationsPanel(),
            ],
            if (policy?.allows(CodexPermission.manageAi) == true) ...[
              const SizedBox(height: 18),
              const AiOperationsDashboardPanel(),
            ],
            if (taskDashboard != null) ...[
              const SizedBox(height: 22),
              Text(codexText(context, 'المهام التي تحتاج انتباهك'), style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
              const SizedBox(height: 10),
              Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [Expanded(child: Text(codexText(context, 'أقرب المهام المفتوحة'), style: TextStyle(fontWeight: FontWeight.w800))), TextButton(onPressed: () => context.go('/tasks'), child: Text(codexText(context, 'عرض الكل')))]),
                taskDashboard.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (_,__) => Text(codexText(context, 'تعذر تحميل المهام.')),
                  data: (dashboard) {
                    final recent = dashboard.recent;
                    if (recent.isEmpty) return Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text(codexText(context, 'لا توجد مهام مفتوحة حاليًا.')));
                    return Column(children: recent.map((task) => ListTile(
                      dense: true, contentPadding: EdgeInsets.zero,
                      leading: Icon(task.dueAt?.isBefore(DateTime.now()) == true ? Icons.warning_amber_rounded : Icons.task_alt_rounded,
                        color: task.dueAt?.isBefore(DateTime.now()) == true ? Colors.red : theme.colorScheme.primary),
                      title: Text(task.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(task.dueAt == null
                          ? '${task.statusLabel} • ${codexText(context, 'بدون موعد')}'
                          : '${task.statusLabel} • ${task.dueAt!.toLocal().toString().substring(0,16)}'),
                      trailing: Text(task.priorityLabel, style: const TextStyle(fontSize: 10)),
                      onTap: () => context.go('/tasks'),
                    )).toList());
                  },
                ),
              ]))),
            ],
            if (recentActivities != null) ...[
              const SizedBox(height: 10),
              Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [Expanded(child: Text(codexText(context, 'آخر نشاطات CRM'), style: TextStyle(fontWeight: FontWeight.w800))), TextButton(onPressed: () => context.go('/crm'), child: Text(codexText(context, 'عرض الكل')))]),
                recentActivities.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (_,__) => Text(codexText(context, 'تعذر تحميل نشاطات CRM.')),
                  data: (recent) {
                    if (recent.isEmpty) return Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text(codexText(context, 'لا توجد نشاطات مسجلة بعد.')));
                    return Column(children: recent.map((activity) => ListTile(
                      dense: true, contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.history_rounded),
                      title: Text(activity.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text('${activity.clientName} • ${activity.typeLabel}'),
                      trailing: Text(activity.createdAt.toLocal().toString().substring(0,10), style: const TextStyle(fontSize: 10)),
                      onTap: () => context.go('/crm'),
                    )).toList());
                  },
                ),
              ]))),
            ],
            const SizedBox(height: 26),
            Text(codexText(context, 'الوصول السريع'), style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
            const SizedBox(height: 12),
            LayoutBuilder(builder: (context, c) {
              final cols = c.maxWidth >= 900 ? 3 : c.maxWidth >= 340 ? 2 : 1;
              final width = (c.maxWidth - (cols - 1) * 12) / cols;
              final policy = access.valueOrNull;
              return Wrap(spacing: 12, runSpacing: 12, children: [
                if (policy?.allowsLocation('/clients') ?? false)
                  SizedBox(width: width, child: _ActionTile(icon: Icons.people_alt_outlined, title: codexText(context, 'إدارة العملاء'), subtitle: codexText(context, 'ملفات العملاء وبيانات التواصل'), onTap: () => context.go('/clients'))),
                if (policy?.allowsLocation('/crm') ?? false)
                  SizedBox(width: width, child: _ActionTile(icon: Icons.hub_outlined, title: codexText(context, 'CRM والمتابعات'), subtitle: codexText(context, 'سجل التواصل ومواعيد المتابعة'), onTap: () => context.go('/crm'))),
                if (policy?.allowsLocation('/sales') ?? false)
                  SizedBox(width: width, child: _ActionTile(icon: Icons.point_of_sale_outlined, title: codexText(context, 'المبيعات والعروض'), subtitle: codexText(context, 'فرص البيع وعروض الأسعار'), onTap: () => context.go('/sales'))),
                if (policy?.allowsLocation('/projects') ?? false)
                  SizedBox(width: width, child: _ActionTile(icon: Icons.account_tree_outlined, title: codexText(context, 'المشروعات'), subtitle: codexText(context, 'متابعة تقدم المشروعات'), onTap: () => context.go('/projects'))),
                if (policy?.allowsLocation('/invoices') ?? false)
                  SizedBox(width: width, child: _ActionTile(icon: Icons.receipt_long_outlined, title: codexText(context, 'الفواتير'), subtitle: codexText(context, 'الفواتير والتحصيلات'), onTap: () => context.go('/invoices'))),
                if (policy?.allowsLocation('/tasks') ?? false)
                  SizedBox(width: width, child: _ActionTile(icon: Icons.task_alt_outlined, title: codexText(context, 'إدارة المهام'), subtitle: codexText(context, 'تنظيم ومتابعة تنفيذ العمل'), onTap: () => context.go('/tasks'))),
                if (policy?.allowsLocation('/chat') ?? false)
                  SizedBox(width: width, child: _ActionTile(icon: Icons.forum_outlined, title: codexText(context, 'مركز المحادثات'), subtitle: codexText(context, 'تواصل الفريق من مكان واحد'), onTap: () => context.go('/chat'))),
                if (policy?.allowsLocation('/erp') ?? false)
                  SizedBox(width: width, child: _ActionTile(icon: Icons.account_tree_outlined, title: codexText(context, 'المالية والتشغيل'), subtitle: codexText(context, 'العمليات والمالية التشغيلية'), onTap: () => context.go('/erp'))),
                if (policy?.allowsLocation('/reports') ?? false)
                  SizedBox(width: width, child: _ActionTile(icon: Icons.analytics_outlined, title: codexText(context, 'التقارير والتحليلات'), subtitle: codexText(context, 'مراجعة مؤشرات الأداء'), onTap: () => context.go('/reports'))),
              ]);
            }),
            const SizedBox(height: 26),

          ],
        ),
      ),
    );
      }),
    ),
  );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.title,
    required this.icon,
    required this.color,
    required this.value,
    required this.foot,
  });

  final String title;
  final IconData icon;
  final Color color;
  final String value;
  final String foot;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      color: scheme.surface,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(17),
        side: BorderSide(color: scheme.outlineVariant.withOpacity(.72)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [color.withOpacity(.17), color.withOpacity(.06)],
                  ),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: color.withOpacity(.13)),
                ),
                child: Icon(icon, color: color, size: 20),
              ),
              const Spacer(),
              Text(
                value,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontSize: 25,
                  fontWeight: FontWeight.w900,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ]),
            const SizedBox(height: 14),
            Text(title, style: theme.textTheme.titleMedium?.copyWith(fontSize: 13, fontWeight: FontWeight.w900)),
            const SizedBox(height: 5),
            Text(
              foot,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 10,
                height: 1.4,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({required this.icon, required this.title, required this.subtitle, required this.onTap});
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      color: scheme.surface,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(17),
        side: BorderSide(color: scheme.outlineVariant.withOpacity(.72)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(17),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Row(children: [
            Container(
              width: 45,
              height: 45,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    scheme.primary.withOpacity(.15),
                    scheme.secondary.withOpacity(.07),
                  ],
                ),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: scheme.primary.withOpacity(.12)),
              ),
              child: Icon(icon, color: scheme.primary, size: 21),
            ),
            const SizedBox(width: 12),
            Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.titleMedium?.copyWith(fontSize: 13, fontWeight: FontWeight.w900)),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 10,
                    height: 1.4,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            )),
            const SizedBox(width: 8),
            Icon(
              Directionality.of(context) == TextDirection.rtl
                  ? Icons.arrow_back_ios_rounded
                  : Icons.arrow_forward_ios_rounded,
              size: 13,
              color: scheme.onSurfaceVariant,
            ),
          ]),
        ),
      ),
    );
  }
}
