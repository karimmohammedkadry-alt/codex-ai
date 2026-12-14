import 'dart:ui' show FontFeature;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/theme/codex_theme.dart';
import '../../clients/presentation/clients_providers.dart';
import '../../tasks/presentation/tasks_providers.dart';
import '../../crm/presentation/crm_providers.dart';
import '../../crm/domain/crm_activity.dart';
import '../../tasks/domain/task_item.dart';
import '../../erp/presentation/finance_panels.dart';
import '../../../core/security/access_policy.dart';
import '../../../core/widgets/codex_loading_skeleton.dart';

class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hour = DateTime.now().hour;
    final greeting = hour < 12 ? 'صباح الخير' : hour < 17 ? 'نهارك سعيد' : 'مساء الخير';
    final access = ref.watch(accessPolicyProvider);
    final policy = access.valueOrNull;
    // Do not issue dashboard data requests for modules the current user cannot view.
    final clients = policy?.allows(CodexPermission.viewClients) == true
        ? ref.watch(clientsProvider) : null;
    final tasks = policy?.allows(CodexPermission.viewTasks) == true
        ? ref.watch(tasksProvider) : null;
    final activities = policy?.allows(CodexPermission.viewCrm) == true
        ? ref.watch(crmActivitiesProvider) : null;
    final theme = Theme.of(context);
    final initialLoading =
        (access.isLoading && !access.hasValue) ||
        (clients != null && clients.isLoading && !clients.hasValue) ||
        (tasks != null && tasks.isLoading && !tasks.hasValue) ||
        (activities != null && activities.isLoading && !activities.hasValue);
    return Directionality(textDirection: TextDirection.rtl, child: Scaffold(
      appBar: AppBar(
        title: const Text('CODEX SYSTEM', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1.1)),
        actions: [
          IconButton(onPressed: () => context.push('/notifications'), tooltip: 'الإشعارات', icon: const Icon(Icons.notifications_none_rounded)),
          IconButton(tooltip: 'تسجيل الخروج', icon: const Icon(Icons.logout_rounded), onPressed: () async {
            try { await ref.read(sessionRepositoryProvider).signOut(); if (context.mounted) context.go('/login'); }
            catch (_) { if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر تسجيل الخروج، حاول مرة أخرى'))); }
          }),
          const SizedBox(width: 8),
        ],
      ),
      body: initialLoading
          ? const CodexLoadingSkeleton(
              title: 'جارٍ تحميل لوحة التحكم',
              subtitle: 'بنجهّز مؤشرات الأداء والمهام والمتابعات الخاصة بحسابك…',
            )
          : LayoutBuilder(builder: (context, constraints) {
        final wide = constraints.maxWidth >= 1050;
        final pageWidth = constraints.maxWidth > 1500 ? 1450.0 : constraints.maxWidth;
        return Center(child: SizedBox(width: pageWidth, child: ListView(
          padding: EdgeInsets.fromLTRB(wide ? 30 : 16, 20, wide ? 30 : 16, 32),
          children: [
            _WelcomeBanner(greeting: greeting),
            const SizedBox(height: 18),
            Container(padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11), decoration: BoxDecoration(color: const Color(0xFFEFF8FF), border: Border.all(color: const Color(0xFFBFDBFE)), borderRadius: BorderRadius.circular(12)), child: const Row(children: [
              Icon(Icons.cloud_done_outlined, color: Color(0xFF087BFF), size: 18), SizedBox(width: 9),
              Expanded(child: Text('مصدر البيانات: قاعدة بيانات CODEX عبر Supabase. الأرقام المعروضة تعكس السجلات المتاحة لحسابك وصلاحياته.', style: TextStyle(color: Color(0xFF174A80), fontSize: 11, height: 1.4))),
            ])),
            const SizedBox(height: 24),
            Row(children: [
              Expanded(child: Text('نظرة عامة', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900))),
              Text('مساحة العمل', style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            ]),
            const SizedBox(height: 12),
            LayoutBuilder(builder: (context, c) {
              final cols = c.maxWidth >= 900 ? 4 : c.maxWidth >= 560 ? 2 : 2;
              final width = (c.maxWidth - (cols - 1) * 12) / cols;
              return Wrap(spacing: 12, runSpacing: 12, children: [
                if (clients != null)
                  SizedBox(width: width, child: _MetricCard(title: 'العملاء', icon: Icons.people_alt_outlined, color: const Color(0xFF2563EB), value: clients.when(data: (v) => '${v.length}', loading: () => '…', error: (_,__) => '—'), foot: 'سجلات قاعدة البيانات')),
                if (tasks != null) ...[
                  SizedBox(width: width, child: _MetricCard(title: 'كل المهام', icon: Icons.task_alt_outlined, color: const Color(0xFF0D9488), value: tasks.when(data: (v) => '${v.length}', loading: () => '…', error: (_,__) => '—'), foot: 'مهام قاعدة البيانات')),
                  SizedBox(width: width, child: _MetricCard(title: 'مهام مفتوحة', icon: Icons.pending_actions_outlined, color: const Color(0xFF7C3AED), value: tasks.when(data: (v) => '${v.where((t) => t.status != TaskStatus.done && t.status != TaskStatus.cancelled).length}', loading: () => '…', error: (_,__) => '—'), foot: 'تحتاج متابعة')),
                  SizedBox(width: width, child: _MetricCard(title: 'مهام متأخرة', icon: Icons.warning_amber_rounded, color: const Color(0xFFDC2626), value: tasks.when(data: (v) => '${v.where((t) => t.dueAt.isBefore(DateTime.now()) && t.status != TaskStatus.done && t.status != TaskStatus.cancelled).length}', loading: () => '…', error: (_,__) => '—'), foot: 'تحتاج تدخل')),
                ],
                if (activities != null) ...[
                  SizedBox(width: width, child: _MetricCard(title: 'أنشطة CRM', icon: Icons.hub_outlined, color: const Color(0xFFD97706), value: activities.when(data: (v) => '${v.length}', loading: () => '…', error: (_,__) => '—'), foot: 'أنشطة قاعدة البيانات')),
                  SizedBox(width: width, child: _MetricCard(title: 'متابعات معلقة', icon: Icons.event_repeat_outlined, color: const Color(0xFF0891B2), value: activities.when(data: (v) => '${v.where((a) => a.isFollowUp && a.status == CrmFollowUpStatus.pending).length}', loading: () => '…', error: (_,__) => '—'), foot: 'فرص لا تفقدها')),
                ],
              ]);
            }),
            if (access.maybeWhen(data: (p) => p.allows(CodexPermission.viewFinance) || p.allows(CodexPermission.manageFinance), orElse: () => false)) ...[
              const SizedBox(height: 18),
              const FinanceOperationsPanel(),
            ],
            if (tasks != null) ...[
              const SizedBox(height: 22),
              Text('المهام التي تحتاج انتباهك', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
              const SizedBox(height: 10),
              Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [const Expanded(child: Text('أقرب المهام المفتوحة', style: TextStyle(fontWeight: FontWeight.w800))), TextButton(onPressed: () => context.go('/tasks'), child: const Text('عرض الكل'))]),
                tasks.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (_,__) => const Text('تعذر تحميل المهام.'),
                  data: (items) {
                    final open = items.where((t) => t.status != TaskStatus.done && t.status != TaskStatus.cancelled).toList()
                      ..sort((a,b) => a.dueAt.compareTo(b.dueAt));
                    if (open.isEmpty) return const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('لا توجد مهام مفتوحة حاليًا.'));
                    return Column(children: open.take(4).map((task) => ListTile(
                      dense: true, contentPadding: EdgeInsets.zero,
                      leading: Icon(task.dueAt.isBefore(DateTime.now()) ? Icons.warning_amber_rounded : Icons.task_alt_rounded,
                        color: task.dueAt.isBefore(DateTime.now()) ? Colors.red : theme.colorScheme.primary),
                      title: Text(task.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text('${task.statusLabel} • ${task.dueAt.toLocal().toString().substring(0,16)}'),
                      trailing: Text(task.priorityLabel, style: const TextStyle(fontSize: 10)),
                      onTap: () => context.go('/tasks'),
                    )).toList());
                  },
                ),
              ]))),
            ],
            if (activities != null) ...[
              const SizedBox(height: 10),
              Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [const Expanded(child: Text('آخر نشاطات CRM', style: TextStyle(fontWeight: FontWeight.w800))), TextButton(onPressed: () => context.go('/crm'), child: const Text('عرض الكل'))]),
                activities.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (_,__) => const Text('تعذر تحميل نشاطات CRM.'),
                  data: (items) {
                    final recent = items.toList()..sort((a,b) => b.createdAt.compareTo(a.createdAt));
                    if (recent.isEmpty) return const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('لا توجد نشاطات مسجلة بعد.'));
                    return Column(children: recent.take(4).map((activity) => ListTile(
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
            Text('الوصول السريع', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
            const SizedBox(height: 12),
            LayoutBuilder(builder: (context, c) {
              final cols = c.maxWidth >= 900 ? 3 : c.maxWidth >= 560 ? 2 : 1;
              final width = (c.maxWidth - (cols - 1) * 12) / cols;
              final policy = access.valueOrNull;
              return Wrap(spacing: 12, runSpacing: 12, children: [
                if (policy?.allowsLocation('/clients') ?? false)
                  SizedBox(width: width, child: _ActionTile(icon: Icons.people_alt_outlined, title: 'إدارة العملاء', subtitle: 'ملفات العملاء وبيانات التواصل', onTap: () => context.go('/clients'))),
                if (policy?.allowsLocation('/crm') ?? false)
                  SizedBox(width: width, child: _ActionTile(icon: Icons.hub_outlined, title: 'CRM والمتابعات', subtitle: 'سجل التواصل ومواعيد المتابعة', onTap: () => context.go('/crm'))),
                if (policy?.allowsLocation('/tasks') ?? false)
                  SizedBox(width: width, child: _ActionTile(icon: Icons.task_alt_outlined, title: 'إدارة المهام', subtitle: 'تنظيم ومتابعة تنفيذ العمل', onTap: () => context.go('/tasks'))),
                if (policy?.allowsLocation('/chat') ?? false)
                  SizedBox(width: width, child: _ActionTile(icon: Icons.forum_outlined, title: 'مركز المحادثات', subtitle: 'تواصل الفريق من مكان واحد', onTap: () => context.go('/chat'))),
                if (policy?.allowsLocation('/erp') ?? false)
                  SizedBox(width: width, child: _ActionTile(icon: Icons.account_tree_outlined, title: 'المالية والتشغيل', subtitle: 'العمليات والمالية التشغيلية', onTap: () => context.go('/erp'))),
                if (policy?.allowsLocation('/reports') ?? false)
                  SizedBox(width: width, child: _ActionTile(icon: Icons.analytics_outlined, title: 'التقارير والتحليلات', subtitle: 'مراجعة مؤشرات الأداء', onTap: () => context.go('/reports'))),
              ]);
            }),
            const SizedBox(height: 26),
            if (wide) Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: _StatusPanel(title: 'حالة مساحة العمل', icon: Icons.verified_user_outlined, lines: const ['تسجيل الدخول مرتبط بخدمة Supabase.', 'بيانات العملاء والمهام وسجل CRM تُقرأ مباشرة من Supabase.', 'المشروعات والمالية التشغيلية والاشتراكات لها واجهات مرتبطة بقاعدة البيانات، وما زالت تحتاج اختبارات تشغيلية شاملة.'])),
              const SizedBox(width: 14),
              Expanded(child: _StatusPanel(title: 'الخطوة التالية', icon: Icons.rocket_launch_outlined, lines: const ['اختبار دورة العميل والمشروع والمهام من البداية للنهاية.', 'استكمال دورة المدفوعات والمصروفات والاشتراكات والتقارير.', 'تفعيل المراقبة والتشغيل الآلي والتكاملات بعد مراجعة الأمان.'])),
            ]) else Column(children: [
              _StatusPanel(title: 'حالة مساحة العمل', icon: Icons.verified_user_outlined, lines: const ['تسجيل الدخول مرتبط بخدمة Supabase.', 'بيانات العملاء والمهام وسجل CRM تُقرأ مباشرة من Supabase.', 'المشروعات والمالية التشغيلية والاشتراكات لها واجهات مرتبطة بقاعدة البيانات، وما زالت تحتاج اختبارات تشغيلية شاملة.']),
              const SizedBox(height: 12),
              _StatusPanel(title: 'الخطوة التالية', icon: Icons.rocket_launch_outlined, lines: const ['اختبار دورة العميل والمشروع والمهام من البداية للنهاية.', 'استكمال دورة المدفوعات والمصروفات والاشتراكات والتقارير.', 'تفعيل المراقبة والتشغيل الآلي والتكاملات بعد مراجعة الأمان.']),
            ]),
          ],
        )));
      }),
    ));
  }
}

class _WelcomeBanner extends StatelessWidget {
  const _WelcomeBanner({required this.greeting});
  final String greeting;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, constraints) {
    final compact = constraints.maxWidth < 520;
    return Container(
      padding: EdgeInsets.all(compact ? 20 : 27),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF06152B), Color(0xFF0D3470), Color(0xFF087BCE)],
        ),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: const Color(0xFF58B8FF).withOpacity(.24)),
        boxShadow: [BoxShadow(color: const Color(0xFF1264C8).withOpacity(.18), blurRadius: 28, offset: const Offset(0, 12))],
      ),
      child: Stack(children: [
        Positioned(top: -52, left: compact ? -42 : 8, child: Container(
          width: compact ? 120 : 180, height: compact ? 120 : 180,
          decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white.withOpacity(.08), width: 1.5)),
        )),
        Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(color: Colors.white.withOpacity(.10), borderRadius: BorderRadius.circular(30), border: Border.all(color: Colors.white.withOpacity(.14))),
              child: const Text('CODEX WORKSPACE', style: TextStyle(color: Color(0xFFB9DDFF), fontSize: 9, letterSpacing: 1.5, fontWeight: FontWeight.w900)),
            ),
            const SizedBox(height: 13),
            Text(greeting, style: TextStyle(color: Colors.white, fontSize: compact ? 21 : 27, fontWeight: FontWeight.w900)),
            const SizedBox(height: 7),
            Text('كل أعمالك وفريقك في مساحة واحدة.', style: TextStyle(color: Colors.white.withOpacity(.88), fontSize: compact ? 12 : 14, fontWeight: FontWeight.w600)),
            const SizedBox(height: 7),
            Text('Software built to help your business grow.', style: TextStyle(color: const Color(0xFFDCEBFF).withOpacity(.78), fontSize: compact ? 10 : 12)),
          ])),
          SizedBox(width: compact ? 10 : 22),
          Container(
            width: compact ? 54 : 76, height: compact ? 54 : 76,
            decoration: BoxDecoration(
              gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF35B9FF), Color(0xFF0756D9)]),
              borderRadius: BorderRadius.circular(compact ? 17 : 23),
              border: Border.all(color: Colors.white.withOpacity(.35), width: 1.2),
              boxShadow: [BoxShadow(color: const Color(0xFF26A8FF).withOpacity(.28), blurRadius: 22, spreadRadius: 1)],
            ),
            child: Icon(Icons.code_rounded, color: Colors.white, size: compact ? 30 : 43),
          ),
        ]),
      ]),
    );
  });
}
class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.title, required this.value, required this.icon, required this.color, required this.foot});
  final String title, value, foot;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(CodexColors.spacingLg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: color.withOpacity(.10),
                  borderRadius: BorderRadius.circular(CodexColors.radiusMd),
                ),
                child: Icon(icon, color: color, size: 21),
              ),
              const SizedBox(width: CodexColors.spacingMd),
              Expanded(child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(fontSize: 12, fontWeight: FontWeight.w800),
              )),
            ]),
            const SizedBox(height: CodexColors.spacingLg),
            Text(value, style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w900,
              fontFeatures: const [FontFeature.tabularFigures()],
            )),
            const SizedBox(height: CodexColors.spacingXs),
            Text(foot, maxLines: 2, overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }
}
class _ActionTile extends StatelessWidget {
  const _ActionTile({required this.icon, required this.title, required this.subtitle, required this.onTap});
  final IconData icon; final String title, subtitle; final VoidCallback onTap;
  @override Widget build(BuildContext context) => Card(child: InkWell(borderRadius: BorderRadius.circular(16), onTap: onTap, child: Padding(padding: const EdgeInsets.all(16), child: Row(children: [
    Container(width: 44, height: 44, decoration: BoxDecoration(color: Theme.of(context).colorScheme.primary.withOpacity(.08), borderRadius: BorderRadius.circular(13)), child: Icon(icon, color: Theme.of(context).colorScheme.primary)),
    const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)), const SizedBox(height: 4), Text(subtitle, style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 10))])),
    const Icon(Icons.arrow_back_ios_new_rounded, size: 14),
  ]))));
}
class _StatusPanel extends StatelessWidget {
  const _StatusPanel({required this.title, required this.icon, required this.lines});
  final String title; final IconData icon; final List<String> lines;
  @override Widget build(BuildContext context) => Card(child: Padding(padding: const EdgeInsets.all(17), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Row(children: [Icon(icon, color: Theme.of(context).colorScheme.primary), const SizedBox(width: 9), Text(title, style: const TextStyle(fontWeight: FontWeight.w900))]),
    const SizedBox(height: 12), for (final line in lines) Padding(padding: const EdgeInsets.only(bottom: 9), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [const Icon(Icons.circle, size: 6, color: Color(0xFF2583E8)), const SizedBox(width: 9), Expanded(child: Text(line, style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.5)))])),
  ])));
}
