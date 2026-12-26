import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/localization/codex_localization.dart';
import '../../../core/providers/core_providers.dart';
import '../../clients/presentation/clients_providers.dart';
import '../../tasks/presentation/tasks_providers.dart';
import '../../crm/presentation/crm_providers.dart';
import '../../crm/domain/crm_activity.dart';
import '../../ai/presentation/ai_operations_dashboard_panel.dart';
import '../../tasks/domain/task_item.dart';
import '../../erp/presentation/finance_panels.dart';
import '../../../core/security/access_policy.dart';

class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hour = DateTime.now().hour;
    final greeting = codexText(
      context,
      hour < 12 ? 'صباح الخير' : hour < 17 ? 'نهارك سعيد' : 'مساء الخير',
    );
    final access = ref.watch(accessPolicyProvider);
    final policy = access.valueOrNull;
    final workspaceLabel = switch (policy?.role) {
      CodexRole.owner => 'مركز تحكم المالك',
      CodexRole.admin => 'مساحة الإدارة',
      _ => 'مساحة العمل',
    };
    final roleBadge = switch (policy?.role) {
      CodexRole.owner => 'OWNER',
      CodexRole.admin => 'MANAGER',
      _ => 'TEAM',
    };
    // Do not issue dashboard data requests for modules the current user cannot view.
    final clients = policy?.allows(CodexPermission.viewClients) == true
        ? ref.watch(clientsProvider) : null;
    final canReadTasks = policy?.allows(CodexPermission.viewTasks) == true ||
        policy?.allows(CodexPermission.manageTasks) == true;
    final tasks = canReadTasks ? ref.watch(tasksProvider) : null;
    final activities = policy?.allows(CodexPermission.viewCrm) == true
        ? ref.watch(crmActivitiesProvider) : null;
    final theme = Theme.of(context);
    return Directionality(textDirection: Directionality.of(context), child: Scaffold(
      appBar: AppBar(
        title: const Text('CODEX SYSTEM', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1.1)),
        actions: [
          if (policy?.allows(CodexPermission.viewNotifications) == true)
            IconButton(onPressed: () => context.push('/notifications'), tooltip: codexText(context, 'الإشعارات'), icon: const Icon(Icons.notifications_none_rounded)),
          IconButton(tooltip: codexText(context, 'تسجيل الخروج'), icon: const Icon(Icons.logout_rounded), onPressed: () async {
            try { await ref.read(sessionRepositoryProvider).signOut(); if (context.mounted) context.go('/login'); }
            catch (_) { if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر تسجيل الخروج، حاول مرة أخرى')))); }
          }),
          const SizedBox(width: 8),
        ],
      ),
      body: LayoutBuilder(builder: (context, constraints) {
        final wide = constraints.maxWidth >= 1050;
        final pageWidth = constraints.maxWidth > 1500 ? 1450.0 : constraints.maxWidth;
        return Center(
          child: SizedBox(
            width: pageWidth,
            child: RefreshIndicator(
              onRefresh: () async {
                await Future.wait<void>([
                  if (clients != null)
                    ref.refresh(clientsProvider.future)
                        .then<void>((_) {})
                        .catchError((_) {}),
                  if (tasks != null)
                    ref.read(tasksProvider.notifier).refreshQuietly(),
                  if (activities != null)
                    ref.read(crmActivitiesProvider.notifier).refreshQuietly(),
                ]);
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(wide ? 30 : 16, 20, wide ? 30 : 16, 32),
          children: [
            Container(
              padding: EdgeInsets.all(wide ? 28 : constraints.maxWidth < 380 ? 16 : 20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                  colors: [Color(0xFF2563EB), Color(0xFF173B86), Color(0xFF080A0F)],
                ),
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF2563EB).withOpacity(.16),
                    blurRadius: 26,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(.14),
                          borderRadius: BorderRadius.circular(13),
                          border: Border.all(color: Colors.white.withOpacity(.18)),
                        ),
                        child: const Icon(Icons.grid_view_rounded, color: Colors.white, size: 21),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'CODEX · ${codexText(context, workspaceLabel)}',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.2,
                              ),
                            ),
                            SizedBox(height: 3),
                            Text(
                              codexText(context, 'مساحة عملك في مكان واحد'),
                              style: TextStyle(color: Color(0xFFDCE8FF), fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(.12),
                          borderRadius: BorderRadius.circular(30),
                          border: Border.all(color: Colors.white.withOpacity(.16)),
                        ),
                        child: Text(
                          roleBadge,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            letterSpacing: .8,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: wide ? 28 : constraints.maxWidth < 380 ? 18 : 23),
                  Text(
                    greeting,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: wide ? 30 : 25,
                      height: 1.25,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    codexText(context, 'تابع أعمالك وفريقك ومؤشرات الأداء من لوحة واحدة.'),
                    style: TextStyle(
                      color: Color(0xFFE2EAFA),
                      fontSize: 13,
                      height: 1.6,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Row(children: [
              Expanded(child: Text(codexText(context, 'نظرة عامة'), style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900))),
              Text(codexText(context, 'مساحة العمل'), style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            ]),
            const SizedBox(height: 12),
            LayoutBuilder(builder: (context, c) {
              final cols = c.maxWidth >= 1100 ? 4 : c.maxWidth >= 560 ? 2 : c.maxWidth >= 340 ? 2 : 1;
              final width = (c.maxWidth - (cols - 1) * 12) / cols;
              return Wrap(spacing: 12, runSpacing: 12, children: [
                if (clients != null)
                  SizedBox(width: width, child: _MetricCard(title: codexText(context, 'العملاء'), icon: Icons.people_alt_outlined, color: const Color(0xFF2563EB), value: clients.when(data: (v) => '${v.length}', loading: () => '…', error: (_,__) => '—'), foot: codexText(context, 'إجمالي العملاء المسجلين'), onRetry: clients.hasError ? () => ref.invalidate(clientsProvider) : null)),
                if (tasks != null) ...[
                  SizedBox(width: width, child: _MetricCard(title: codexText(context, 'كل المهام'), icon: Icons.task_alt_outlined, color: const Color(0xFF2563EB), value: tasks.when(data: (v) => '${v.length}', loading: () => '…', error: (_,__) => '—'), foot: codexText(context, 'كل المهام المسندة لفريقك'))),
                  SizedBox(width: width, child: _MetricCard(title: codexText(context, 'مهام مفتوحة'), icon: Icons.pending_actions_outlined, color: const Color(0xFF60A5FA), value: tasks.when(data: (v) => '${v.where((t) => t.status != TaskStatus.done && t.status != TaskStatus.cancelled).length}', loading: () => '…', error: (_,__) => '—'), foot: codexText(context, 'تحتاج متابعة'))),
                  SizedBox(width: width, child: _MetricCard(title: codexText(context, 'مهام متأخرة'), icon: Icons.warning_amber_rounded, color: const Color(0xFFDC2626), value: tasks.when(data: (v) => '${v.where((t) => t.dueAt?.isBefore(DateTime.now()) == true && t.status != TaskStatus.done && t.status != TaskStatus.cancelled).length}', loading: () => '…', error: (_,__) => '—'), foot: codexText(context, 'تحتاج تدخل'))),
                ],
                if (activities != null) ...[
                  SizedBox(width: width, child: _MetricCard(title: codexText(context, 'أنشطة CRM'), icon: Icons.hub_outlined, color: const Color(0xFF2563EB), value: activities.when(data: (v) => '${v.length}', loading: () => '…', error: (_,__) => '—'), foot: codexText(context, 'تفاعلات الفريق مع العملاء'))),
                  SizedBox(width: width, child: _MetricCard(title: codexText(context, 'متابعات معلقة'), icon: Icons.event_repeat_outlined, color: const Color(0xFF60A5FA), value: activities.when(data: (v) => '${v.where((a) => a.isFollowUp && a.status == CrmFollowUpStatus.pending).length}', loading: () => '…', error: (_,__) => '—'), foot: codexText(context, 'فرص لا تفقدها'))),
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
            if (tasks != null) ...[
              const SizedBox(height: 22),
              Text(codexText(context, 'المهام التي تحتاج انتباهك'), style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
              const SizedBox(height: 10),
              Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [Expanded(child: Text(codexText(context, 'أقرب المهام المفتوحة'), style: TextStyle(fontWeight: FontWeight.w800))), TextButton(onPressed: () => context.go('/tasks'), child: Text(codexText(context, 'عرض الكل')))]),
                tasks.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (_,__) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(codexText(context, 'تعذر تحميل المهام.')),
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: TextButton.icon(
                          onPressed: () => ref.read(tasksProvider.notifier).refreshQuietly(),
                          icon: const Icon(Icons.refresh_rounded, size: 17),
                          label: Text(codexText(context, 'إعادة المحاولة')),
                        ),
                      ),
                    ],
                  ),
                  data: (items) {
                    final open = items.where((t) => t.status != TaskStatus.done && t.status != TaskStatus.cancelled).toList()
                      ..sort((a, b) {
                        final aDue = a.dueAt;
                        final bDue = b.dueAt;
                        if (aDue == null) return bDue == null ? 0 : 1;
                        if (bDue == null) return -1;
                        return aDue.compareTo(bDue);
                      });
                    if (open.isEmpty) return Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text(codexText(context, 'لا توجد مهام مفتوحة حاليًا.')));
                    return Column(children: open.take(4).map((task) => ListTile(
                      dense: true, contentPadding: EdgeInsets.zero,
                      leading: Icon(task.dueAt?.isBefore(DateTime.now()) == true ? Icons.warning_amber_rounded : Icons.task_alt_rounded,
                        color: task.dueAt?.isBefore(DateTime.now()) == true ? Colors.red : theme.colorScheme.primary),
                      title: Text(task.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(task.dueAt == null
                          ? '${codexText(context, task.statusLabel)} • ${codexText(context, 'بدون موعد')}'
                          : '${codexText(context, task.statusLabel)} • ${task.dueAt!.toLocal().toString().substring(0,16)}'),
                      trailing: Text(codexText(context, task.priorityLabel), style: const TextStyle(fontSize: 10)),
                      onTap: () => context.go('/tasks'),
                    )).toList());
                  },
                ),
              ]))),
            ],
            if (activities != null) ...[
              const SizedBox(height: 10),
              Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [Expanded(child: Text(codexText(context, 'آخر نشاطات CRM'), style: TextStyle(fontWeight: FontWeight.w800))), TextButton(onPressed: () => context.go('/crm'), child: Text(codexText(context, 'عرض الكل')))]),
                activities.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (_,__) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(codexText(context, 'تعذر تحميل نشاطات CRM.')),
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: TextButton.icon(
                          onPressed: () => ref.read(crmActivitiesProvider.notifier).refreshQuietly(),
                          icon: const Icon(Icons.refresh_rounded, size: 17),
                          label: Text(codexText(context, 'إعادة المحاولة')),
                        ),
                      ),
                    ],
                  ),
                  data: (items) {
                    final recent = items.toList()..sort((a,b) => b.createdAt.compareTo(a.createdAt));
                    if (recent.isEmpty) return Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text(codexText(context, 'لا توجد نشاطات مسجلة بعد.')));
                    return Column(children: recent.take(4).map((activity) => ListTile(
                      dense: true, contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.history_rounded),
                      title: Text(activity.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text('${activity.clientName} • ${codexText(context, activity.typeLabel)}'),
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
              final cols = c.maxWidth >= 1000 ? 3 : c.maxWidth >= 560 ? 2 : c.maxWidth >= 380 ? 2 : 1;
              final width = (c.maxWidth - (cols - 1) * 12) / cols;
              final policy = access.valueOrNull;
              return Wrap(spacing: 12, runSpacing: 12, children: [
                if (policy?.allowsLocation('/clients') ?? false)
                  SizedBox(width: width, child: _ActionTile(icon: Icons.people_alt_outlined, title: codexText(context, 'إدارة العملاء'), subtitle: codexText(context, 'ملفات العملاء وبيانات التواصل'), onTap: () => context.go('/clients'))),
                if (policy?.allowsLocation('/crm') ?? false)
                  SizedBox(width: width, child: _ActionTile(icon: Icons.hub_outlined, title: codexText(context, 'CRM والمتابعات'), subtitle: codexText(context, 'سجل التواصل ومواعيد المتابعة'), onTap: () => context.go('/crm'))),
                if (policy?.allowsLocation('/sales') ?? false)
                  SizedBox(width: width, child: _ActionTile(icon: Icons.trending_up_rounded, title: codexText(context, 'مسار المبيعات'), subtitle: codexText(context, 'الفرص ومراحل إغلاق الصفقات'), onTap: () => context.go('/sales'))),
                if (policy?.allowsLocation('/projects') ?? false)
                  SizedBox(width: width, child: _ActionTile(icon: Icons.account_tree_outlined, title: codexText(context, 'المشروعات'), subtitle: codexText(context, 'متابعة التنفيذ والتسليمات'), onTap: () => context.go('/projects'))),
                if (policy?.allowsLocation('/calendar') ?? false)
                  SizedBox(width: width, child: _ActionTile(icon: Icons.calendar_month_outlined, title: codexText(context, 'التقويم'), subtitle: codexText(context, 'المواعيد والجدول اليومي'), onTap: () => context.go('/calendar'))),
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
    this.onRetry,
  });

  final String title;
  final IconData icon;
  final Color color;
  final String value;
  final String foot;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxWidth < 190;
      return Card(
        child: Padding(
          padding: EdgeInsets.all(compact ? 11 : 15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Container(
                  width: compact ? 32 : 38,
                  height: compact ? 32 : 38,
                  decoration: BoxDecoration(
                    color: color.withOpacity(.10),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: color, size: compact ? 17 : 20),
                ),
                const Spacer(),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerEnd,
                    child: Text(value, style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w900,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    )),
                  ),
                ),
              ]),
              SizedBox(height: compact ? 9 : 12),
              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: compact ? 11 : 13)),
              const SizedBox(height: 4),
              Text(foot, maxLines: 2, overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: compact ? 9 : 10)),
              if (onRetry != null) ...[
                const SizedBox(height: 6),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: compact
                      ? IconButton(
                          onPressed: onRetry,
                          tooltip: codexText(context, 'إعادة المحاولة'),
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                        )
                      : TextButton.icon(
                          onPressed: onRetry,
                          icon: const Icon(Icons.refresh_rounded, size: 15),
                          label: Text(codexText(context, 'إعادة المحاولة')),
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                        ),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({required this.icon, required this.title, required this.subtitle, required this.onTap});
  final IconData icon; final String title, subtitle; final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: colors.outlineVariant.withOpacity(.75)),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: colors.primary.withOpacity(.09),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: colors.primary),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontSize: 10,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Directionality.of(context) == TextDirection.rtl
                    ? Icons.arrow_back_ios_new_rounded
                    : Icons.arrow_forward_ios_rounded,
                size: 14,
                color: colors.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
