import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/localization/codex_localization.dart';
import '../../../core/security/access_policy.dart';
import '../../../core/widgets/codex_loading_skeleton.dart';
import '../../tasks/domain/task_item.dart';
import '../../tasks/presentation/tasks_providers.dart';
import 'home_page.dart';

/// Keeps the existing management dashboard for Owner/Admin and gives Members
/// a focused employee landing page. Every destination is filtered through the
/// current per-user access policy; Supabase RLS remains authoritative.
class RoleBasedHomePage extends ConsumerWidget {
  const RoleBasedHomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final policy = ref.watch(accessPolicyProvider);
    return policy.when(
      loading: () => CodexLoadingSkeleton(
        title: 'CODEX WORKSPACE',
        subtitle: codexText(context, 'جارٍ تحميل صلاحيات الحساب...'),
      ),
      error: (_, __) => Scaffold(
        appBar: AppBar(title: const Text('CODEX SYSTEM')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 58,
                        height: 58,
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.primary.withOpacity(.09),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Icon(
                          Icons.cloud_sync_outlined,
                          size: 29,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        codexText(context, 'تعذر تحميل صلاحيات الحساب'),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        codexText(context, 'مشكلة اتصال مؤقتة منعت تجهيز مساحة العمل. بياناتك لم تتغير.'),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: () => ref.invalidate(accessPolicyProvider),
                          icon: const Icon(Icons.refresh_rounded),
                          label: Text(codexText(context, 'إعادة المحاولة')),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      data: (value) => value.role == CodexRole.member
          ? const EmployeeWorkspacePage()
          : const HomePage(),
    );
  }
}

class EmployeeWorkspacePage extends ConsumerWidget {
  const EmployeeWorkspacePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final policy = ref.watch(accessPolicyProvider).valueOrNull;
    final uid = ref.watch(supabaseClientProvider)?.auth.currentUser?.id;
    final canTasks = (policy?.allows(CodexPermission.viewTasks) ?? false) ||
        (policy?.allows(CodexPermission.manageTasks) ?? false);
    final tasks = canTasks ? ref.watch(tasksProvider) : null;
    final theme = Theme.of(context);
    final department = policy?.department;
    final departmentTitle = switch (department) {
      'sales' => 'مساحة المبيعات',
      'marketing' => 'مساحة التسويق',
      'social' => 'مساحة الميديا',
      _ => 'مساحة الموظف',
    };
    final departmentSubtitle = switch (department) {
      'sales' => 'العملاء وفرص البيع والمتابعات اليومية.',
      'marketing' => 'تنظيم الحملات والمشروعات ومتابعة الأداء.',
      'social' => 'تنفيذ المحتوى ومهام الميديا ومتابعة التسليمات.',
      _ => 'مهامك ومتابعتك اليومية حسب الصلاحيات الممنوحة لك.',
    };
    final departmentDestinations = <_EmployeeDestination>[
      if (department == 'sales' && (policy?.allowsLocation('/clients') ?? false))
        const _EmployeeDestination('العملاء', 'إدارة العملاء المسندين إليك', Icons.people_alt_outlined, '/clients'),
      if (department == 'sales' && (policy?.allowsLocation('/crm') ?? false))
        const _EmployeeDestination('متابعات CRM', 'تسجيل التواصل والنتائج', Icons.hub_outlined, '/crm'),
      if (department == 'sales' && (policy?.allowsLocation('/sales') ?? false))
        const _EmployeeDestination('فرص البيع', 'متابعة مراحل البيع والعروض', Icons.trending_up_rounded, '/sales'),
      if (department == 'marketing' && (policy?.allowsLocation('/social') ?? false))
        const _EmployeeDestination('قنوات المحتوى', 'متابعة مساحة السوشيال الحالية', Icons.campaign_outlined, '/social'),
      if (department == 'marketing' && (policy?.allowsLocation('/projects') ?? false))
        const _EmployeeDestination('المشروعات', 'تنظيم وتنفيذ خطط التسويق', Icons.account_tree_outlined, '/projects'),
      if (department == 'social' && (policy?.allowsLocation('/social') ?? false))
        const _EmployeeDestination('مساحة الميديا', 'متابعة قنوات ومهام المحتوى', Icons.video_library_outlined, '/social'),
      if (department == 'social' && (policy?.allowsLocation('/projects') ?? false))
        const _EmployeeDestination('مشروعات الإنتاج', 'متابعة مراحل تسليم العمل', Icons.movie_creation_outlined, '/projects'),
    ];

    final destinations = <_EmployeeDestination>[...departmentDestinations,
      if (policy?.allowsLocation('/tasks') ?? false)
        const _EmployeeDestination('مهامي', 'تابع المهام المسندة إليك', Icons.task_alt_rounded, '/tasks'),
      if (policy?.allowsLocation('/approvals') ?? false)
        const _EmployeeDestination('الموافقات', 'راجع الطلبات التي تحتاج قرارك', Icons.fact_check_outlined, '/approvals'),
      if (policy?.allowsLocation('/attendance') ?? false) ...[
        const _EmployeeDestination('الحضور والانصراف', 'تسجيل ومراجعة حضورك', Icons.access_time_rounded, '/attendance'),
        const _EmployeeDestination('جدول دوامي', 'اعرف مواعيد الشيفت وأيام العمل', Icons.calendar_month_outlined, '/attendance/shifts'),
      ],
      if (policy?.allowsLocation('/targets') ?? false)
        const _EmployeeDestination('أهدافي', 'تابع أهدافك والإنجازات المرسلة', Icons.track_changes_rounded, '/targets'),
      if (policy?.allowsLocation('/knowledge') ?? false)
        const _EmployeeDestination('قاعدة المعرفة', 'المقالات والمعلومات المتاحة', Icons.menu_book_rounded, '/knowledge'),
      if (policy?.allowsLocation('/notifications') ?? false)
        const _EmployeeDestination('الإشعارات', 'آخر التنبيهات والتحديثات', Icons.notifications_active_outlined, '/notifications'),
      if (policy?.allowsLocation('/chat') ?? false)
        const _EmployeeDestination('المحادثات', 'تواصل مع فريق العمل', Icons.forum_outlined, '/chat'),
      if (policy?.allowsLocation('/profile') ?? false)
        const _EmployeeDestination('ملفي الشخصي', 'بيانات حسابك وإعداداته', Icons.person_outline_rounded, '/profile'),
    ];

    return Directionality(
      textDirection: Directionality.of(context),
      child: Scaffold(
        appBar: AppBar(
          title: Text(codexText(context, departmentTitle), style: const TextStyle(fontWeight: FontWeight.w900)),
          actions: [
            IconButton(
              tooltip: codexText(context, 'الإشعارات'),
              onPressed: (policy?.allows(CodexPermission.viewNotifications) ?? false)
                  ? () => context.push('/notifications') : null,
              icon: const Icon(Icons.notifications_none_rounded),
            ),
            IconButton(
              tooltip: codexText(context, 'تسجيل الخروج'),
              icon: const Icon(Icons.logout_rounded),
              onPressed: () async {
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
              },
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: () async {
            if (canTasks) ref.invalidate(tasksProvider);
            ref.invalidate(accessPolicyProvider);
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 32),
            children: [
              _EmployeeWorkspaceHero(
                title: departmentTitle,
                subtitle: codexText(context, departmentSubtitle),
                department: department,
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(child: Text(codexText(context, department == 'sales' ? 'مهام ومتابعات البيع' : department == 'marketing' ? 'مهام التسويق الحالية' : department == 'social' ? 'مهام إنتاج الميديا' : 'مهامك الحالية'), style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900))),
                  if (canTasks)
                    TextButton(onPressed: () => context.push('/tasks'), child: Text(codexText(context, 'عرض الكل'))),
                ],
              ),
              const SizedBox(height: 8),
              if (!canTasks)
                const _EmployeeEmptyCard(message: 'قسم المهام غير متاح لحسابك حاليًا.')
              else
                tasks!.when(
                  loading: () => const _EmployeeEmptyCard(message: 'جارٍ تحميل المهام...'),
                  error: (_, __) => _EmployeeEmptyCard(
                    message: 'تعذر تحميل المهام.',
                    action: TextButton(onPressed: () => ref.invalidate(tasksProvider), child: Text(codexText(context, 'إعادة المحاولة'))),
                  ),
                  data: (items) {
                    final mine = items.where((task) => uid != null && task.assignedToUid == uid && task.status != TaskStatus.done && task.status != TaskStatus.cancelled).toList()
                      ..sort((a, b) {
        final aDue = a.dueAt;
        final bDue = b.dueAt;
        if (aDue == null) return bDue == null ? 0 : 1;
        if (bDue == null) return -1;
        return aDue.compareTo(bDue);
      });
                    if (mine.isEmpty) return const _EmployeeEmptyCard(message: 'مفيش مهام مفتوحة مسندة ليك حاليًا.');
                    return Column(
                      children: mine.take(4).map((task) => _EmployeeTaskCard(task: task)).toList(),
                    );
                  },
                ),
              const SizedBox(height: 22),
              Text(codexText(context, 'مساحة العمل'), style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
              const SizedBox(height: 10),
              if (destinations.isEmpty)
                const _EmployeeEmptyCard(message: 'لا توجد أقسام متاحة لحسابك حاليًا. تواصل مع مسؤول الشركة إذا كنت تحتاج إلى صلاحيات إضافية.')
              else
                LayoutBuilder(builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 680 ? 3 : 2;
                  final width = (constraints.maxWidth - (columns - 1) * 10) / columns;
                  return Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: destinations.map((item) => SizedBox(
                      width: width,
                      child: _EmployeeActionCard(
                        destination: item,
                        onTap: () => context.push(item.route),
                      ),
                    )).toList(),
                  );
                }),
              const SizedBox(height: 16),
              Text(
                codexText(context, 'تظهر هنا الأقسام والأدوات المتاحة حسب دورك في الشركة.'),
                style: const TextStyle(fontSize: 11, color: Colors.grey, height: 1.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmployeeDestination {
  const _EmployeeDestination(this.title, this.subtitle, this.icon, this.route);
  final String title;
  final String subtitle;
  final IconData icon;
  final String route;
}

class _EmployeeActionCard extends StatelessWidget {
  const _EmployeeActionCard({required this.destination, required this.onTap});
  final _EmployeeDestination destination;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: colors.outlineVariant.withOpacity(.75)),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: colors.primary.withOpacity(.09),
                  borderRadius: BorderRadius.circular(13),
                ),
                alignment: Alignment.center,
                child: Icon(
                  destination.icon,
                  size: 23,
                  color: colors.primary,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                codexText(context, destination.title),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 5),
              Text(
                codexText(context, destination.subtitle),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmployeeTaskCard extends StatelessWidget {
  const _EmployeeTaskCard({required this.task});
  final TaskItem task;

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      leading: Icon(
        task.priority == TaskPriority.urgent || task.priority == TaskPriority.high
            ? Icons.priority_high_rounded : Icons.circle_outlined,
        color: task.priority == TaskPriority.urgent ? Colors.red : null,
      ),
      title: Text(task.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(task.dueAt == null
          ? '${codexText(context, task.statusLabel)} · ${codexText(context, 'بدون موعد')}'
          : '${codexText(context, task.statusLabel)} · ${codexText(context, 'الاستحقاق ')}${task.dueAt!.toLocal().day}/${task.dueAt!.toLocal().month}'),
      trailing: Icon(
        Directionality.of(context) == TextDirection.rtl
            ? Icons.chevron_left_rounded
            : Icons.chevron_right_rounded,
      ),
      onTap: () => context.push('/tasks'),
    ),
  );
}

class _EmployeeEmptyCard extends StatelessWidget {
  const _EmployeeEmptyCard({required this.message, this.action});
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Text(codexText(context, message), textAlign: TextAlign.center),
          if (action != null) action!,
        ],
      ),
    ),
  );
}


class _EmployeeWorkspaceHero extends StatelessWidget {
  const _EmployeeWorkspaceHero({required this.title, required this.subtitle, required this.department});
  final String title;
  final String subtitle;
  final String? department;

  @override
  Widget build(BuildContext context) {
    final icon = switch (department) {
      'sales' => Icons.trending_up_rounded,
      'marketing' => Icons.campaign_rounded,
      'social' => Icons.video_library_rounded,
      _ => Icons.workspaces_rounded,
    };
    final label = switch (department) {
      'sales' => 'SALES WORKSPACE',
      'marketing' => 'MARKETING WORKSPACE',
      'social' => 'MEDIA WORKSPACE',
      _ => 'TEAM WORKSPACE',
    };
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 430;
        final iconTile = Container(
          width: compact ? 44 : 50,
          height: compact ? 44 : 50,
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(.14),
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: Colors.white.withOpacity(.18)),
          ),
          child: Icon(icon, color: Colors.white, size: compact ? 23 : 26),
        );
        final copy = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Color(0xFFDCE8FF),
                fontSize: 9,
                letterSpacing: 1.2,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              codexText(context, title),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white,
                fontSize: compact ? 18 : 20,
                height: 1.2,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Color(0xFFDCE8FF),
                fontSize: 11,
                height: 1.45,
              ),
            ),
          ],
        );
        return Container(
          width: double.infinity,
          padding: EdgeInsets.all(compact ? 17 : 22),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: const LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: [
                Color(0xFF2563EB),
                Color(0xFF173B86),
                Color(0xFF080A0F),
              ],
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF2563EB).withOpacity(.15),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: compact
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [iconTile, const SizedBox(height: 14), copy],
                )
              : Row(
                  children: [
                    iconTile,
                    const SizedBox(width: 14),
                    Expanded(child: copy),
                  ],
                ),
        );
      },
    );
  }
}
