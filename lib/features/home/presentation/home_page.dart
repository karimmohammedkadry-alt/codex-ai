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

String _copy(BuildContext context, String ar, String en) =>
    Localizations.localeOf(context).languageCode == 'ar' ? ar : en;

class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hour = DateTime.now().hour;
    final greeting = hour < 12
        ? _copy(context, 'صباح الخير', 'Good morning')
        : hour < 17
            ? _copy(context, 'نهارك سعيد', 'Good afternoon')
            : _copy(context, 'مساء الخير', 'Good evening');
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    return Directionality(
      textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('C O ᗪ Ξ X', style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1.1)),
          actions: [
            IconButton(
              onPressed: () => context.push('/notifications'),
              tooltip: _copy(context, 'مركز الإشعارات', 'Notifications'),
              icon: const Icon(Icons.notifications_none),
            ),
            IconButton(
              tooltip: _copy(context, 'تسجيل الخروج', 'Sign out'),
              icon: const Icon(Icons.logout),
              onPressed: () async {
                try {
                  await ref.read(sessionRepositoryProvider).signOut();
                  if (context.mounted) context.go('/login');
                } catch (_) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Text(_copy(context, 'تعذر تسجيل الخروج، حاول مرة أخرى', 'Could not sign out. Please try again.')),
                    ));
                  }
                }
              },
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: SafeArea(
          child: LayoutBuilder(builder: (context, constraints) {
            final contentWidth = constraints.maxWidth >= 1200 ? 1120.0 : constraints.maxWidth;
            return Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: contentWidth,
                child: ListView(
                  padding: EdgeInsets.fromLTRB(
                    constraints.maxWidth < 480 ? 12 : 18,
                    constraints.maxWidth < 480 ? 12 : 16,
                    constraints.maxWidth < 480 ? 12 : 18,
                    28,
                  ),
                  children: [
                    _GreetingHeader(greeting: greeting),
                    const SizedBox(height: 24),
                    _SectionTitle(title: _copy(context, 'ملخص الأداء', 'Performance overview'), subtitle: _copy(context, 'مؤشرات مساحة العمل', 'Your workspace at a glance')),
                    const SizedBox(height: 12),
                    const _MetricsGrid(),
                    const SizedBox(height: 26),
                    _SectionTitle(title: _copy(context, 'إجراءات سريعة', 'Quick actions'), subtitle: _copy(context, 'اختصارات للمهام اليومية', 'Shortcuts for everyday work')),
                    const SizedBox(height: 12),
                    const _QuickActionsGrid(),
                    const SizedBox(height: 26),
                    const _TasksSection(),
                    const SizedBox(height: 22),
                    const _TeamSection(),
                    const SizedBox(height: 22),
                    const _InsightsSection(),
                    const SizedBox(height: 22),
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.assessment_outlined, color: CodexColors.primary),
                        title: Text(_copy(context, 'التقارير والتحليلات', 'Reports & analytics')),
                        subtitle: Text(_copy(context, 'مؤشرات العملاء والمهام وأداء الفريق', 'Client, task, and team performance metrics')),
                        trailing: Icon(isArabic ? Icons.chevron_left : Icons.chevron_right),
                        onTap: () => context.push('/reports'),
                      ),
                    ),
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.settings_outlined, color: CodexColors.primary),
                        title: Text(_copy(context, 'الإعدادات', 'Settings')),
                        subtitle: Text(_copy(context, 'الحساب واللغة والمظهر والإشعارات', 'Account, language, appearance, and notifications')),
                        trailing: Icon(isArabic ? Icons.chevron_left : Icons.chevron_right),
                        onTap: () => context.push('/settings'),
                      ),
                    ),
                    const SizedBox(height: 22),
                    const _ActivitySection(),
                  ],
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}

class _GreetingHeader extends StatelessWidget {
  const _GreetingHeader({required this.greeting});
  final String greeting;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, constraints) {
    final compact = constraints.maxWidth < 380;
    return Card(
    color: CodexColors.primary,
    child: Padding(
      padding: EdgeInsets.all(compact ? 15 : 20),
      child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(greeting, style: TextStyle(color: Colors.white, fontSize: compact ? 21 : 23, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(_copy(context, 'نظرة عامة على أعمالك اليوم', 'Here is your business overview for today'), style: const TextStyle(color: Color(0xFFE6EEFF))),
          const SizedBox(height: 14),
          const Text('C O ᗪ Ξ X System', style: TextStyle(color: Colors.white70, fontSize: 12, letterSpacing: 1)),
        ])),
        SizedBox(width: compact ? 8 : 12),
        Container(
          width: compact ? 46 : 54,
          height: compact ? 46 : 54,
          decoration: BoxDecoration(color: Colors.white.withOpacity(.16), borderRadius: BorderRadius.circular(16)),
          child: const Icon(Icons.dashboard_customize_outlined, color: Colors.white, size: 30),
        ),
      ]),
    ),
  );
  });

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
      Text(subtitle!, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12)),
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
      final columns = constraints.maxWidth >= 900 ? 4 : constraints.maxWidth >= 560 ? 4 : 2;
      final cardWidth = (constraints.maxWidth - (columns - 1) * 10) / columns;
      final now = DateTime.now();
      final todayTasks = tasks.when(
        data: (items) => items.where((task) {
          final dueAt = task.dueAt;
          return task.status != TaskStatus.done && task.status != TaskStatus.cancelled &&
              dueAt != null && dueAt.year == now.year && dueAt.month == now.month && dueAt.day == now.day;
        }).length.toString(),
        loading: () => '…',
        error: (_, __) => '—',
      );
      final unavailable = _copy(context, 'تعذر تحميل البيانات', 'Unable to load data');
      final cards = <Widget>[
        _MetricCard(
          title: _copy(context, 'العملاء', 'Clients'),
          icon: Icons.people_alt_outlined,
          accent: CodexColors.primary,
          value: clients.when(data: (items) => '${items.length}', loading: () => '…', error: (_, __) => '—'),
          helper: clients.hasError ? unavailable : _copy(context, 'العملاء المتاحون لك', 'Clients available to you'),
        ),
        _MetricCard(
          title: _copy(context, 'عملاء محتملون جدد', 'New leads'),
          icon: Icons.person_search_outlined,
          accent: const Color(0xFF0D9488),
          value: clients.when(data: (items) => '${items.where((client) => client.status == ClientStatus.newLead).length}', loading: () => '…', error: (_, __) => '—'),
          helper: clients.hasError ? unavailable : _copy(context, 'بحالة جديد', 'New status'),
        ),
        _MetricCard(
          title: _copy(context, 'متابعات معلقة', 'Pending follow-ups'),
          icon: Icons.handshake_outlined,
          accent: const Color(0xFF7C3AED),
          value: activities.when(data: (items) => '${items.where((activity) => activity.type == CrmActivityType.followUp && activity.status == CrmFollowUpStatus.pending).length}', loading: () => '…', error: (_, __) => '—'),
          helper: activities.hasError ? unavailable : _copy(context, 'تحتاج إلى متابعة', 'Need your attention'),
        ),
        _MetricCard(
          title: _copy(context, 'مهام اليوم', "Today's tasks"),
          icon: Icons.task_alt_outlined,
          accent: CodexColors.warning,
          value: todayTasks,
          helper: tasks.hasError ? unavailable : _copy(context, 'موعدها اليوم', 'Due today'),
        ),
      ];
      return Wrap(spacing: 10, runSpacing: 10, children: cards.map((card) => SizedBox(width: cardWidth, child: card)).toList());
    });
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.title, required this.icon, required this.accent, required this.value, required this.helper});
  final String title;
  final IconData icon;
  final Color accent;
  final String value;
  final String helper;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(color: accent.withOpacity(.10), borderRadius: BorderRadius.circular(12)),
          child: Icon(icon, color: accent, size: 21),
        ),
        const SizedBox(height: 14),
        Text(value, style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.onSurface)),
        const SizedBox(height: 4),
        Text(title, style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant), maxLines: 2, overflow: TextOverflow.ellipsis),
        const SizedBox(height: 4),
        Text(helper, style: TextStyle(fontSize: 10, color: Theme.of(context).colorScheme.onSurfaceVariant), maxLines: 2, overflow: TextOverflow.ellipsis),
      ]),
    ),
  );
}

class _QuickActionsGrid extends StatelessWidget {
  const _QuickActionsGrid();

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, constraints) {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final actions = <(String, String, IconData)>[
      (_copy(context, 'العملاء', 'Clients'), '/clients', Icons.people_outline),
      (_copy(context, 'سجل التواصل', 'CRM activity'), '/crm', Icons.forum_outlined),
      (_copy(context, 'المهام', 'Tasks'), '/tasks', Icons.task_alt),
      (_copy(context, 'المشاريع', 'Projects'), '/projects', Icons.work_outline),
      (_copy(context, 'تقارير الأداء', 'Reports'), '/reports', Icons.analytics_outlined),
    ];
    final columns = constraints.maxWidth >= 700 ? 3 : 2;
    final width = (constraints.maxWidth - (columns - 1) * 10) / columns;
    return Wrap(spacing: 10, runSpacing: 10, children: [
      for (final action in actions)
        SizedBox(
          width: width,
          child: OutlinedButton.icon(
            onPressed: () => context.push(action.$2),
            icon: Icon(action.$3, size: 19),
            label: Text(action.$1, maxLines: 1, overflow: TextOverflow.ellipsis),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 48),
              alignment: isArabic ? Alignment.centerRight : Alignment.centerLeft,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
            ),
          ),
        ),
    ]);
  });
}

class _TasksSection extends StatelessWidget {
  const _TasksSection();

  @override
  Widget build(BuildContext context) {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _SectionTitle(title: _copy(context, 'مهام اليوم', "Today's tasks"), subtitle: _copy(context, 'المهام المستحقة والمتأخرة', 'Upcoming and overdue work')),
      const SizedBox(height: 10),
      Card(child: ListTile(
        leading: const Icon(Icons.task_alt, color: CodexColors.primary),
        title: Text(_copy(context, 'إدارة المهام والأنشطة', 'Tasks & activities')),
        subtitle: Text(_copy(context, 'افتح قائمة المهام وأنشئ متابعة جديدة', 'Open tasks and create a new follow-up')),
        trailing: Icon(isArabic ? Icons.chevron_left : Icons.chevron_right),
        onTap: () => context.go('/tasks'),
      )),
    ]);
  }
}

class _TeamSection extends StatelessWidget {
  const _TeamSection();

  @override
  Widget build(BuildContext context) {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _SectionTitle(title: _copy(context, 'إدارة الفريق', 'Team workspace'), subtitle: _copy(context, 'تنظيم المهام ومتابعة تنفيذ العمل', 'Coordinate work and track delivery')),
      const SizedBox(height: 10),
      Card(child: ListTile(
        leading: const Icon(Icons.groups_outlined, color: CodexColors.primary),
        title: Text(_copy(context, 'المهام ومسؤوليات الفريق', 'Team tasks & ownership')),
        subtitle: Text(_copy(context, 'تابع المهام الحالية ومواعيد التسليم', 'Track active work and due dates')),
        trailing: Icon(isArabic ? Icons.chevron_left : Icons.chevron_right),
        onTap: () => context.go('/tasks'),
      )),
      Card(child: ListTile(
        leading: const Icon(Icons.forum_outlined, color: CodexColors.primary),
        title: Text(_copy(context, 'تواصل العملاء', 'Client communication')),
        subtitle: Text(_copy(context, 'راجع سجل المكالمات والمتابعات', 'Review calls and follow-up history')),
        trailing: Icon(isArabic ? Icons.chevron_left : Icons.chevron_right),
        onTap: () => context.go('/crm'),
      )),
    ]);
  }
}

class _InsightsSection extends ConsumerWidget {
  const _InsightsSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tasks = ref.watch(tasksProvider);
    final activities = ref.watch(crmActivitiesProvider);
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _SectionTitle(title: _copy(context, 'تنبيهات ذكية', 'Smart insights'), subtitle: _copy(context, 'متابعات تحتاج انتباهك', 'Items that may need your attention')),
      const SizedBox(height: 10),
      if (tasks.isLoading || activities.isLoading)
        const _EmptyPanel(icon: Icons.hourglass_empty, message: '…'),
      if (tasks.hasError || activities.hasError)
        _EmptyPanel(icon: Icons.error_outline, message: _copy(context, 'تعذر تحميل بعض مؤشرات التنبيه', 'Some insight data could not be loaded')),
      if (tasks.hasValue && activities.hasValue)
        Builder(builder: (context) {
          final overdue = tasks.value!.where((task) {
            final dueAt = task.dueAt;
            return task.status != TaskStatus.done && task.status != TaskStatus.cancelled &&
                dueAt != null && dueAt.isBefore(today);
          }).length;
          final pending = activities.value!.where((activity) =>
              activity.isFollowUp && activity.status == CrmFollowUpStatus.pending).length;
          if (overdue == 0 && pending == 0) {
            return _EmptyPanel(icon: Icons.check_circle_outline, message: _copy(context, 'لا توجد تنبيهات عاجلة حاليًا', 'No urgent items need attention right now'));
          }
          return Column(children: [
            if (overdue > 0)
              Card(child: ListTile(
                leading: const Icon(Icons.warning_amber_outlined, color: CodexColors.warning),
                title: Text(_copy(context, 'مهام متأخرة', 'Overdue tasks')),
                subtitle: Text(_copy(context, '${overdue} مهمة تجاوزت موعدها', '${overdue} tasks are past their due date')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/tasks'),
              )),
            if (pending > 0)
              Card(child: ListTile(
                leading: const Icon(Icons.pending_actions_outlined, color: CodexColors.primary),
                title: Text(_copy(context, 'متابعات معلقة', 'Pending follow-ups')),
                subtitle: Text(_copy(context, '${pending} متابعة تحتاج إجراء', '${pending} follow-ups need action')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/crm'),
              )),
          ]);
        }),
    ]);
  }
}

class _ActivitySection extends ConsumerWidget {
  const _ActivitySection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activities = ref.watch(crmActivitiesProvider);
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _SectionTitle(title: _copy(context, 'آخر النشاطات', 'Recent activity'), subtitle: _copy(context, 'أحدث سجلات التواصل المسجلة', 'Latest recorded communication activity')),
      const SizedBox(height: 10),
      activities.when(
        loading: () => const _EmptyPanel(icon: Icons.hourglass_empty, message: '…'),
        error: (_, __) => _EmptyPanel(icon: Icons.error_outline, message: _copy(context, 'تعذر تحميل سجل النشاط', 'Could not load activity history')),
        data: (items) {
          final recent = [...items]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
          if (recent.isEmpty) {
            return _EmptyPanel(icon: Icons.history, message: _copy(context, 'لا توجد نشاطات مسجلة بعد', 'No activity has been recorded yet'));
          }
          return Column(children: [
            for (final activity in recent.take(5))
              Card(child: ListTile(
                leading: const Icon(Icons.history, color: CodexColors.primary),
                title: Text(activity.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text([
                  if (activity.clientName.trim().isNotEmpty) activity.clientName,
                  isArabic ? activity.typeLabel : switch (activity.type) {
                    CrmActivityType.call => 'Call',
                    CrmActivityType.whatsapp => 'WhatsApp',
                    CrmActivityType.email => 'Email',
                    CrmActivityType.meeting => 'Meeting',
                    CrmActivityType.note => 'Note',
                    CrmActivityType.followUp => 'Follow-up',
                  },
                  '${activity.createdAt.year}-${activity.createdAt.month.toString().padLeft(2, '0')}-${activity.createdAt.day.toString().padLeft(2, '0')}',
                ].join(' • ')),
              )),
          ]);
        },
      ),
    ]);
  }
}

class _EmptyPanel extends StatelessWidget {
  const _EmptyPanel({required this.icon, required this.message});
  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Row(children: [
        Icon(icon, color: Theme.of(context).colorScheme.onSurfaceVariant),
        const SizedBox(width: 12),
        Expanded(child: Text(message, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13))),
      ]),
    ),
  );
}
