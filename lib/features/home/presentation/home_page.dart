import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/theme/codex_theme.dart';
import '../../clients/domain/client.dart';
import '../../clients/presentation/clients_providers.dart';
import '../../crm/domain/crm_activity.dart';
import '../../crm/presentation/crm_providers.dart';
import '../../tasks/domain/task_item.dart';
import '../../tasks/presentation/tasks_providers.dart';

class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hour = DateTime.now().hour;
    final greeting = hour < 12 ? 'صباح الخير' : hour < 17 ? 'نهارك سعيد' : 'مساء الخير';
    return Directionality(
      textDirection: Localizations.localeOf(context).languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('C O ᗪ Ξ X', style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1.1)),
          actions: [
            IconButton(onPressed: () => context.push('/notifications'), tooltip: 'مركز الإشعارات', icon: const Icon(Icons.notifications_none)),
            IconButton(
              tooltip: 'تسجيل الخروج',
              icon: const Icon(Icons.logout),
              onPressed: () async {
                try {
                  await ref.read(sessionRepositoryProvider).signOut();
                  if (context.mounted) context.go('/login');
                } catch (_) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('تعذر تسجيل الخروج، حاول مرة أخرى')),
                    );
                  }
                }
              },
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
            children: [
              _GreetingHeader(greeting: greeting),
              const SizedBox(height: 22),
              const _SectionTitle(title: 'ملخص الأداء', subtitle: 'مؤشرات مساحة العمل'),
              const SizedBox(height: 12),
              const _MetricsGrid(),
              const SizedBox(height: 24),
              const _SectionTitle(title: 'إجراءات سريعة', subtitle: 'اختصارات للمهام اليومية'),
              const SizedBox(height: 12),
              const _QuickActionsGrid(),
              const SizedBox(height: 24),
              const _TasksSection(),
              const SizedBox(height: 24),
              const _TeamSection(),
              const SizedBox(height: 24),
              const _InsightsSection(),
              const SizedBox(height: 24),
              Card(child: ListTile(leading: const Icon(Icons.assessment_outlined, color: CodexColors.primary), title: const Text('التقارير والتحليلات'), subtitle: const Text('مؤشرات العملاء والمهام وأداء الفريق'), trailing: const Icon(Icons.arrow_forward_ios, size: 16), onTap: () => context.push('/reports'))),
              const SizedBox(height: 10),
              Card(child: ListTile(leading: const Icon(Icons.settings_outlined, color: CodexColors.primary), title: const Text('الإعدادات'), subtitle: const Text('الحساب واللغة والمظهر والإشعارات'), trailing: const Icon(Icons.arrow_forward_ios, size: 16), onTap: () => context.push('/settings'))),
              const SizedBox(height: 24),
              const _ActivitySection(),
            ],
          ),
        ),
      ),
    );
  }
}

class _GreetingHeader extends StatelessWidget {
  const _GreetingHeader({required this.greeting});
  final String greeting;
  @override
  Widget build(BuildContext context) => Card(
    color: CodexColors.primary,
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(greeting, style: const TextStyle(color: Colors.white, fontSize: 23, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          const Text('نظرة عامة على أعمالك اليوم', style: TextStyle(color: Color(0xFFE6EEFF))),
          const SizedBox(height: 14),
          const Text('C O ᗪ Ξ X System', style: TextStyle(color: Colors.white70, fontSize: 12, letterSpacing: 1)),
        ])),
        const SizedBox(width: 12),
        Container(
          width: 54, height: 54,
          decoration: BoxDecoration(color: Colors.white.withOpacity(.16), borderRadius: BorderRadius.circular(16)),
          child: const Icon(Icons.dashboard_customize_outlined, color: Colors.white, size: 30),
        ),
      ]),
    ),
  );
}


class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, this.subtitle});
  final String title;
  final String? subtitle;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.onSurface)),
    if (subtitle != null) ...[
      const SizedBox(height: 3),
      Text(subtitle!, style: const TextStyle(color: CodexColors.secondary, fontSize: 12)),
    ],
  ]);
}


class _MetricsGrid extends ConsumerWidget {
  const _MetricsGrid();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final clients = ref.watch(clientsProvider);
    final activities = ref.watch(crmActivitiesProvider);
    final tasks = ref.watch(tasksProvider);
    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      final columns = width >= 620 ? 4 : 2;
      final cardWidth = (width - (columns - 1) * 10) / columns;
      final now = DateTime.now();
      final todayTasks = tasks.when(
        data: (items) => items.where((task) {
          final dueAt = task.dueAt;
          return task.status != TaskStatus.done &&
              task.status != TaskStatus.cancelled &&
              dueAt != null &&
              dueAt.year == now.year &&
              dueAt.month == now.month &&
              dueAt.day == now.day;
        }).length.toString(),
        loading: () => '…',
        error: (_, __) => '—',
      );
      final cards = <Widget>[
        _MetricCard(
          title: 'العملاء',
          icon: Icons.people_alt_outlined,
          accent: CodexColors.primary,
          value: clients.when(data: (items) => '${items.length}', loading: () => '…', error: (_, __) => '—'),
          helper: clients.hasError ? 'تعذر تحميل البيانات' : 'العملاء المتاحون لك',
        ),
        _MetricCard(
          title: 'Leads جديدة',
          icon: Icons.person_search_outlined,
          accent: const Color(0xFF0D9488),
          value: clients.when(
            data: (items) => '${items.where((client) => client.status == ClientStatus.newLead).length}',
            loading: () => '…',
            error: (_, __) => '—',
          ),
          helper: clients.hasError ? 'تعذر تحميل البيانات' : 'بحالة جديد',
        ),
        _MetricCard(
          title: 'متابعات معلقة',
          icon: Icons.handshake_outlined,
          accent: const Color(0xFF7C3AED),
          value: activities.when(
            data: (items) => '${items.where((activity) => activity.type == CrmActivityType.followUp && activity.status == CrmFollowUpStatus.pending).length}',
            loading: () => '…',
            error: (_, __) => '—',
          ),
          helper: activities.hasError ? 'تعذر تحميل البيانات' : 'تحتاج إلى متابعة',
        ),
        _MetricCard(
          title: 'مهام اليوم',
          icon: Icons.task_alt_outlined,
          accent: CodexColors.warning,
          value: todayTasks,
          helper: tasks.hasError ? 'تعذر تحميل البيانات' : 'موعدها اليوم',
        ),
      ];
      return Wrap(
        spacing: 10,
        runSpacing: 10,
        children: cards.map((card) => SizedBox(width: cardWidth, child: card)).toList(),
      );
    });
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.title,
    required this.icon,
    required this.accent,
    required this.value,
    required this.helper,
  });

  final String title;
  final IconData icon;
  final Color accent;
  final String value;
  final String helper;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: accent.withOpacity(.10), borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: accent, size: 21),
          ),
          const SizedBox(height: 14),
          Text(value, style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.onSurface)),
          const SizedBox(height: 4),
          Text(title, style: const TextStyle(fontSize: 12, color: CodexColors.secondary), maxLines: 2),
          const SizedBox(height: 4),
          Text(helper, style: const TextStyle(fontSize: 10, color: CodexColors.secondary)),
        ],
      ),
    ),
  );
}


class _QuickActionsGrid extends StatelessWidget {
  const _QuickActionsGrid();
  @override
  Widget build(BuildContext context) => Wrap(spacing: 10, runSpacing: 10, children: const [
    _QuickAction(label: 'العملاء', icon: Icons.people_outline),
    _QuickAction(label: 'سجل التواصل', icon: Icons.forum_outlined),
    _QuickAction(label: 'المهام', icon: Icons.task_alt),
    _QuickAction(label: 'المشاريع', icon: Icons.work_outline),
    _QuickAction(label: 'تقارير الأداء', icon: Icons.analytics_outlined),
  ]);
}
class _QuickAction extends StatelessWidget {
  const _QuickAction({required this.label, required this.icon});
  final String label;
  final IconData icon;

  String get _location {
    switch (label) {
      case 'العملاء':
        return '/clients';
      case 'سجل التواصل':
        return '/crm';
      case 'المهام':
        return '/tasks';
      case 'المشاريع':
        return '/projects';
      case 'تقارير الأداء':
        return '/reports';
      default:
        return '/home';
    }
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: (MediaQuery.sizeOf(context).width - 46) / 2,
    child: OutlinedButton.icon(
      onPressed: () => context.push(_location),
      icon: Icon(icon, size: 19),
      label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        alignment: Alignment.centerRight,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
      ),
    ),
  );
}


class _TasksSection extends StatelessWidget {
  const _TasksSection();
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    const _SectionTitle(title: 'مهام اليوم', subtitle: 'المهام المستحقة والمتأخرة'),
    const SizedBox(height: 10),
    Card(child: ListTile(leading: const Icon(Icons.task_alt, color: CodexColors.primary), title: const Text('إدارة المهام والأنشطة'), subtitle: const Text('افتح قائمة المهام وأنشئ متابعة جديدة'), trailing: const Icon(Icons.arrow_forward_ios, size: 16), onTap: () => context.go('/tasks'))),
  ]);
}
class _TeamSection extends StatelessWidget {
  const _TeamSection();
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    const _SectionTitle(title: 'إدارة الفريق', subtitle: 'تنظيم المهام ومتابعة تنفيذ العمل'),
    const SizedBox(height: 10),
    Card(child: ListTile(leading: const Icon(Icons.groups_outlined, color: CodexColors.primary), title: const Text('المهام ومسؤوليات الفريق'), subtitle: const Text('تابع المهام الحالية ومواعيد التسليم'), trailing: const Icon(Icons.arrow_forward_ios, size: 16), onTap: () => context.go('/tasks'))),
    Card(child: ListTile(leading: const Icon(Icons.forum_outlined, color: CodexColors.primary), title: const Text('تواصل العملاء'), subtitle: const Text('راجع سجل المكالمات والمتابعات'), trailing: const Icon(Icons.arrow_forward_ios, size: 16), onTap: () => context.go('/crm'))),
  ]);
}
class _InsightsSection extends StatelessWidget {
  const _InsightsSection();
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    const _SectionTitle(title: 'تنبيهات ذكية', subtitle: 'متابعات تحتاج انتباهك'),
    const SizedBox(height: 10),
    const _EmptyPanel(icon: Icons.lightbulb_outline, message: 'ستظهر التنبيهات بعد تفعيل قواعد المتابعة وربط البيانات'),
  ]);
}
class _ActivitySection extends StatelessWidget {
  const _ActivitySection();
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    const _SectionTitle(title: 'آخر النشاطات', subtitle: 'سجل التحديثات الأخيرة'),
    const SizedBox(height: 10),
    const _EmptyPanel(icon: Icons.history, message: 'لا يوجد سجل نشاط متصل حاليًا'),
  ]);
}
class _EmptyPanel extends StatelessWidget {
  const _EmptyPanel({required this.icon, required this.message});
  final IconData icon;
  final String message;
  @override
  Widget build(BuildContext context) => Card(child: Padding(padding: const EdgeInsets.all(16), child: Row(children: [
    Icon(icon, color: CodexColors.secondary), const SizedBox(width: 12), Expanded(child: Text(message, style: const TextStyle(color: CodexColors.secondary, fontSize: 13))),
  ])));
}
