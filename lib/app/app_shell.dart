import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../core/widgets/codex_workspace_background.dart';

class AppShell extends StatelessWidget {
  const AppShell({required this.child, super.key});
  final Widget child;

  static const destinations = <_ShellDestination>[
    _ShellDestination(label: 'الرئيسية', icon: Icons.space_dashboard_outlined, selectedIcon: Icons.space_dashboard_rounded, location: '/home'),
    _ShellDestination(label: 'العملاء', icon: Icons.people_alt_outlined, selectedIcon: Icons.people_alt_rounded, location: '/clients'),
    _ShellDestination(label: 'CRM والمتابعات', icon: Icons.hub_outlined, selectedIcon: Icons.hub_rounded, location: '/crm'),
    _ShellDestination(label: 'المهام', icon: Icons.task_alt_outlined, selectedIcon: Icons.task_alt_rounded, location: '/tasks'),
    _ShellDestination(label: 'السوشيال', icon: Icons.campaign_outlined, selectedIcon: Icons.campaign, location: '/social'),
    _ShellDestination(label: 'مركز المحادثات', icon: Icons.forum_outlined, selectedIcon: Icons.forum_rounded, location: '/chat'),
    _ShellDestination(label: 'إدارة CODEX', icon: Icons.account_tree_outlined, selectedIcon: Icons.account_tree_rounded, location: '/erp'),
  ];

  int _selectedIndex(String location) {
    for (var i = 0; i < destinations.length; i++) {
      if (location == destinations[i].location || location.startsWith('${destinations[i].location}/')) return i;
    }
    return -1;
  }

  void _openMore(BuildContext context) {
    final current = GoRouterState.of(context).matchedLocation;
    showModalBottomSheet<void>(
      context: context, showDragHandle: true, isScrollControlled: true,
      builder: (sheetContext) => SafeArea(child: Directionality(
        textDirection: TextDirection.rtl,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheetContext).height * .82),
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.only(bottom: 12), children: [
            const Padding(padding: EdgeInsets.fromLTRB(20, 8, 20, 12), child: Text('مساحة العمل', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
            _MoreItem(icon: Icons.people_alt_outlined, title: 'العملاء', selected: current.startsWith('/clients'), onTap: () => _navigate(sheetContext, '/clients')),
            _MoreItem(icon: Icons.hub_outlined, title: 'CRM والمتابعات', selected: current.startsWith('/crm'), onTap: () => _navigate(sheetContext, '/crm')),
            _MoreItem(icon: Icons.task_alt_outlined, title: 'المهام', selected: current.startsWith('/tasks'), onTap: () => _navigate(sheetContext, '/tasks')),
            _MoreItem(icon: Icons.forum_outlined, title: 'مركز المحادثات', selected: current.startsWith('/chat'), onTap: () => _navigate(sheetContext, '/chat')),
            _MoreItem(icon: Icons.account_tree_outlined, title: 'المشروعات', selected: current.startsWith('/projects'), onTap: () => _navigate(sheetContext, '/projects')),
            _MoreItem(icon: Icons.description_outlined, title: 'عقود العملاء', selected: current.startsWith('/contracts'), onTap: () => _navigate(sheetContext, '/contracts')),
            _MoreItem(icon: Icons.menu_book_outlined, title: 'قاعدة المعرفة', selected: current.startsWith('/knowledge'), onTap: () => _navigate(sheetContext, '/knowledge')),
            _MoreItem(icon: Icons.point_of_sale_outlined, title: 'المبيعات وعروض الأسعار', selected: current.startsWith('/sales'), onTap: () => _navigate(sheetContext, '/sales')),
            _MoreItem(icon: Icons.track_changes_outlined, title: 'أهداف الموظفين والأداء', selected: current.startsWith('/targets'), onTap: () => _navigate(sheetContext, '/targets')),
            _MoreItem(icon: Icons.bolt_outlined, title: 'الأتمتة', selected: current.startsWith('/automation'), onTap: () => _navigate(sheetContext, '/automation')),
            _MoreItem(icon: Icons.auto_awesome_outlined, title: 'مساعد CODEX', selected: current.startsWith('/ai'), onTap: () => _navigate(sheetContext, '/ai')),
            _MoreItem(icon: Icons.api_outlined, title: 'تكاملات API', selected: current.startsWith('/integrations'), onTap: () => _navigate(sheetContext, '/integrations')),
            _MoreItem(icon: Icons.monitor_heart_outlined, title: 'مراقبة البنية التحتية', selected: current.startsWith('/infrastructure'), onTap: () => _navigate(sheetContext, '/infrastructure')),
            _MoreItem(icon: Icons.security_outlined, title: 'سجل المراجعة', selected: current.startsWith('/audit'), onTap: () => _navigate(sheetContext, '/audit')),
            _MoreItem(icon: Icons.receipt_long_outlined, title: 'فواتير العملاء', selected: current.startsWith('/invoices'), onTap: () => _navigate(sheetContext, '/invoices')),
            _MoreItem(icon: Icons.account_tree_outlined, title: 'إدارة CODEX', selected: current.startsWith('/erp'), onTap: () => _navigate(sheetContext, '/erp')),
            const Divider(height: 18),
            _MoreItem(icon: Icons.campaign_outlined, title: 'إدارة السوشيال', selected: current.startsWith('/social'), onTap: () => _navigate(sheetContext, '/social')),
            _MoreItem(icon: Icons.access_time_rounded, title: 'الحضور والانصراف', selected: current.startsWith('/attendance'), onTap: () => _navigate(sheetContext, '/attendance')),
            _MoreItem(icon: Icons.notifications_none_rounded, title: 'الإشعارات', selected: current.startsWith('/notifications'), onTap: () => _navigate(sheetContext, '/notifications')),
            _MoreItem(icon: Icons.assessment_outlined, title: 'التقارير والتحليلات', selected: current.startsWith('/reports'), onTap: () => _navigate(sheetContext, '/reports')),
            _MoreItem(icon: Icons.groups_2_outlined, title: 'إدارة المستخدمين', selected: current.startsWith('/users'), onTap: () => _navigate(sheetContext, '/users')),
            _MoreItem(icon: Icons.person_outline_rounded, title: 'الملف الشخصي', selected: current.startsWith('/profile'), onTap: () => _navigate(sheetContext, '/profile')),
            _MoreItem(icon: Icons.settings_outlined, title: 'الإعدادات', selected: current.startsWith('/settings'), onTap: () => _navigate(sheetContext, '/settings')),
          ]),
        ),
      )),
    );
  }

  void _navigate(BuildContext context, String path) {
    Navigator.of(context).pop();
    GoRouter.of(context).go(path);
  }

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).matchedLocation;
    final selected = _selectedIndex(location);
    final rtl = Localizations.localeOf(context).languageCode == 'ar';
    return Directionality(textDirection: rtl ? TextDirection.rtl : TextDirection.ltr, child: LayoutBuilder(builder: (context, constraints) {
      if (constraints.maxWidth >= 1120) {
        return Scaffold(body: Row(children: [
          _DesktopSidebar(selected: selected, onSelect: (path) => context.go(path)),
          Expanded(child: CodexWorkspaceBackground(child: child)),
        ]));
      }
      if (constraints.maxWidth >= 850) {
        return Scaffold(body: Row(children: [
          NavigationRail(
            backgroundColor: Theme.of(context).colorScheme.surface,
            selectedIndex: selected < 0 ? 0 : selected,
            onDestinationSelected: (i) => context.go(destinations[i].location),
            labelType: NavigationRailLabelType.all, groupAlignment: -.85,
            destinations: [for (final d in destinations) NavigationRailDestination(icon: Icon(d.icon), selectedIcon: Icon(d.selectedIcon), label: Text(d.label))],
          ),
          const VerticalDivider(width: 1), Expanded(child: CodexWorkspaceBackground(child: child)),
        ]));
      }
      final phoneIndex = switch (location) {
        '/home' => 0, '/crm' => 1, '/chat' => 2, '/erp' => 3, '/social' => 4, _ => 4,
      };
      return Scaffold(
        body: CodexWorkspaceBackground(child: child),
        bottomNavigationBar: NavigationBar(
          height: 68, selectedIndex: phoneIndex,
          onDestinationSelected: (i) {
            if (i == 4) { _openMore(context); return; }
            const paths = ['/home', '/crm', '/chat', '/erp'];
            context.go(paths[i]);
          },
          destinations: const [
            NavigationDestination(icon: Icon(Icons.space_dashboard_outlined), selectedIcon: Icon(Icons.space_dashboard_rounded), label: 'الرئيسية'),
            NavigationDestination(icon: Icon(Icons.hub_outlined), selectedIcon: Icon(Icons.hub_rounded), label: 'CRM'),
            NavigationDestination(icon: Icon(Icons.forum_outlined), selectedIcon: Icon(Icons.forum_rounded), label: 'Chat'),
            NavigationDestination(icon: Icon(Icons.account_tree_outlined), selectedIcon: Icon(Icons.account_tree_rounded), label: 'إدارة'),
            NavigationDestination(icon: Icon(Icons.grid_view_rounded), label: 'المزيد'),
          ],
        ),
      );
    }));
  }
}

class _DesktopSidebar extends StatelessWidget {
  const _DesktopSidebar({required this.selected, required this.onSelect});
  final int selected; final ValueChanged<String> onSelect;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(width: 276, decoration: BoxDecoration(color: theme.colorScheme.surface, border: Border(left: BorderSide(color: theme.dividerColor.withOpacity(.65)))), child: SafeArea(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.fromLTRB(20, 22, 20, 24), child: Row(children: [
        Container(width: 42, height: 42, decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF168BFF), Color(0xFF1646C7)]), borderRadius: BorderRadius.circular(13)), child: const Icon(Icons.code_rounded, color: Colors.white, size: 25)),
        const SizedBox(width: 11), const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('CODEX', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, letterSpacing: 1.5)),
          Text('نظام إدارة الأعمال', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Color(0xFF718096))),
        ]),
      ])),
      const Padding(padding: EdgeInsets.fromLTRB(20, 0, 20, 9), child: Text('مساحة العمل', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF8A96A8)))),
      Expanded(child: ListView(padding: const EdgeInsets.symmetric(horizontal: 12), children: [
        for (var i = 0; i < AppShell.destinations.length; i++)
          _SidebarItem(destination: AppShell.destinations[i], selected: selected == i, onTap: () => onSelect(AppShell.destinations[i].location)),
        const Padding(padding: EdgeInsets.fromLTRB(8, 18, 8, 9), child: Divider()),
        const Padding(padding: EdgeInsets.fromLTRB(8, 0, 8, 8), child: Text('الإدارة والإعدادات', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF8A96A8)))),
        _SidebarUtility(icon: Icons.campaign_outlined, label: 'إدارة السوشيال', onTap: () => onSelect('/social')),
        _SidebarUtility(icon: Icons.access_time_rounded, label: 'الحضور والانصراف', onTap: () => onSelect('/attendance')),
        _SidebarUtility(icon: Icons.account_tree_outlined, label: 'المشروعات', onTap: () => onSelect('/projects')),
        _SidebarUtility(icon: Icons.description_outlined, label: 'عقود العملاء', onTap: () => onSelect('/contracts')),
        _SidebarUtility(icon: Icons.menu_book_outlined, label: 'قاعدة المعرفة', onTap: () => onSelect('/knowledge')),
        _SidebarUtility(icon: Icons.point_of_sale_outlined, label: 'المبيعات وعروض الأسعار', onTap: () => onSelect('/sales')),
        _SidebarUtility(icon: Icons.bolt_outlined, label: 'الأتمتة', onTap: () => onSelect('/automation')),
        _SidebarUtility(icon: Icons.auto_awesome_outlined, label: 'مساعد CODEX', onTap: () => onSelect('/ai')),
        _SidebarUtility(icon: Icons.api_outlined, label: 'تكاملات API', onTap: () => onSelect('/integrations')),
        _SidebarUtility(icon: Icons.monitor_heart_outlined, label: 'مراقبة البنية التحتية', onTap: () => onSelect('/infrastructure')),
        _SidebarUtility(icon: Icons.security_outlined, label: 'سجل المراجعة', onTap: () => onSelect('/audit')),
        _SidebarUtility(icon: Icons.receipt_long_outlined, label: 'فواتير العملاء', onTap: () => onSelect('/invoices')),
        _SidebarUtility(icon: Icons.notifications_none_rounded, label: 'الإشعارات', onTap: () => onSelect('/notifications')),
        _SidebarUtility(icon: Icons.analytics_outlined, label: 'التقارير والتحليلات', onTap: () => onSelect('/reports')),
        _SidebarUtility(icon: Icons.groups_2_outlined, label: 'إدارة المستخدمين', onTap: () => onSelect('/users')),
        _SidebarUtility(icon: Icons.person_outline_rounded, label: 'الملف الشخصي', onTap: () => onSelect('/profile')),
        _SidebarUtility(icon: Icons.settings_outlined, label: 'الإعدادات', onTap: () => onSelect('/settings')),
      ])),
      Padding(padding: const EdgeInsets.all(14), child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [theme.colorScheme.primary.withOpacity(.12), theme.colorScheme.primary.withOpacity(.035)]),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: theme.colorScheme.primary.withOpacity(.12)),
        ),
        child: const Row(children: [
          Icon(Icons.shield_outlined, color: Color(0xFF2563EB)), SizedBox(width: 9),
          Expanded(child: Text('مساحة عمل CODEX الآمنة', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800))),
        ]),
      )),
    ])));
  }
}

class _SidebarItem extends StatelessWidget {
  const _SidebarItem({required this.destination, required this.selected, required this.onTap});
  final _ShellDestination destination; final bool selected; final VoidCallback onTap;
  @override Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Padding(padding: const EdgeInsets.only(bottom: 4), child: Material(color: selected ? primary.withOpacity(.10) : Colors.transparent, borderRadius: BorderRadius.circular(12), child: InkWell(
      borderRadius: BorderRadius.circular(12), onTap: onTap,
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12), child: Row(children: [
        Icon(selected ? destination.selectedIcon : destination.icon, size: 20, color: selected ? primary : Theme.of(context).colorScheme.onSurfaceVariant),
        const SizedBox(width: 12), Expanded(child: Text(destination.label, style: TextStyle(fontSize: 13, fontWeight: selected ? FontWeight.w800 : FontWeight.w600, color: selected ? primary : null))),
        if (selected) Container(width: 6, height: 6, decoration: BoxDecoration(color: primary, shape: BoxShape.circle)),
      ])),
    )));
  }
}
class _SidebarUtility extends StatelessWidget {
  const _SidebarUtility({required this.icon, required this.label, required this.onTap});
  final IconData icon; final String label; final VoidCallback onTap;
  @override Widget build(BuildContext context) => ListTile(dense: true, minLeadingWidth: 22, leading: Icon(icon, size: 19), title: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)), onTap: onTap, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)));
}
class _MoreItem extends StatelessWidget {
  const _MoreItem({required this.icon, required this.title, required this.selected, required this.onTap});
  final IconData icon; final String title; final bool selected; final VoidCallback onTap;
  @override Widget build(BuildContext context) => ListTile(selected: selected, leading: Icon(icon), title: Text(title), trailing: const Icon(Icons.chevron_left), onTap: onTap);
}
class _ShellDestination {
  const _ShellDestination({required this.label, required this.icon, required this.selectedIcon, required this.location});
  final String label; final IconData icon; final IconData selectedIcon; final String location;
}
