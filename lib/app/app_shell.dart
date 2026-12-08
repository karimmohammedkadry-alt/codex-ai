import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../core/layout/responsive.dart';

/// Single navigation shell. Feature pages must not add their own app-wide navigation bars.
class AppShell extends StatelessWidget {
  const AppShell({required this.child, super.key});
  final Widget child;

  static const _destinations = <_ShellDestination>[
    _ShellDestination(label: 'الرئيسية', icon: Icons.home_outlined, selectedIcon: Icons.home, location: '/home'),
    _ShellDestination(label: 'العملاء', icon: Icons.people_outline, selectedIcon: Icons.people, location: '/clients'),
    _ShellDestination(label: 'CRM', icon: Icons.forum_outlined, selectedIcon: Icons.forum, location: '/crm'),
    _ShellDestination(label: 'المهام', icon: Icons.task_alt_outlined, selectedIcon: Icons.task_alt, location: '/tasks'),
  ];

  int _selectedIndex(String location) {
    for (var i = 0; i < _destinations.length; i++) {
      if (location == _destinations[i].location || location.startsWith('${_destinations[i].location}/')) return i;
    }
    return 4;
  }

  void _openMore(BuildContext context) {
    final router = GoRouter.of(context);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: Directionality(
          textDirection: Directionality.of(sheetContext),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheetContext).height * .8),
            child: ListView(
              shrinkWrap: true,
              children: [
                const ListTile(title: Text('المزيد', style: TextStyle(fontWeight: FontWeight.w800))),
                _MoreItem(icon: Icons.folder_outlined, title: 'المشاريع (غير مفعّلة)', onTap: () => _navigate(sheetContext, router, '/projects')),
                _MoreItem(icon: Icons.account_balance_wallet_outlined, title: 'المالية', onTap: () => _navigate(sheetContext, router, '/finance')),
                _MoreItem(icon: Icons.badge_outlined, title: 'الموارد البشرية', onTap: () => _navigate(sheetContext, router, '/hr')),
                _MoreItem(icon: Icons.forum_outlined, title: 'التواصل الداخلي', onTap: () => _navigate(sheetContext, router, '/chat')),
                _MoreItem(icon: Icons.auto_awesome_outlined, title: 'مساعد CODEX الذكي', onTap: () => _navigate(sheetContext, router, '/ai')),
                _MoreItem(icon: Icons.notifications_outlined, title: 'الإشعارات', onTap: () => _navigate(sheetContext, router, '/notifications')),
                _MoreItem(icon: Icons.assessment_outlined, title: 'تقارير الأداء', onTap: () => _navigate(sheetContext, router, '/reports')),
                _MoreItem(icon: Icons.person_outline, title: 'الملف الشخصي', onTap: () => _navigate(sheetContext, router, '/profile')),
                _MoreItem(icon: Icons.manage_accounts_outlined, title: 'إدارة المستخدمين', onTap: () => _navigate(sheetContext, router, '/users')),
                _MoreItem(icon: Icons.settings_outlined, title: 'الإعدادات', onTap: () => _navigate(sheetContext, router, '/settings')),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _navigate(BuildContext sheetContext, GoRouter router, String location) {
    Navigator.of(sheetContext).pop();
    router.go(location);
  }

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).matchedLocation;
    final selectedIndex = _selectedIndex(location);
    final isRtl = Localizations.localeOf(context).languageCode == 'ar';
    return Directionality(
      textDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
      child: LayoutBuilder(builder: (context, constraints) {
        if (constraints.maxWidth >= 700) {
          return Scaffold(
            body: Row(children: [
              NavigationRail(
                extended: constraints.maxWidth >= 1200,
                selectedIndex: selectedIndex,
                onDestinationSelected: (index) => index == 4 ? _openMore(context) : context.go(_destinations[index].location),
                destinations: [
                  for (final destination in _destinations)
                    NavigationRailDestination(icon: Icon(destination.icon), selectedIcon: Icon(destination.selectedIcon), label: Text(destination.label)),
                  const NavigationRailDestination(icon: Icon(Icons.grid_view_outlined), label: Text('المزيد')),
                ],
              ),
              const VerticalDivider(width: 1),
              Expanded(child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1680), child: child))),
            ]),
          );
        }
        return Scaffold(
          body: child,
          bottomNavigationBar: NavigationBar(
            height: constraints.maxWidth < 360 ? 64 : 80,
            labelBehavior: constraints.maxWidth < 360 ? NavigationDestinationLabelBehavior.alwaysHide : NavigationDestinationLabelBehavior.alwaysShow,
            selectedIndex: selectedIndex,
            onDestinationSelected: (index) => index == 4 ? _openMore(context) : context.go(_destinations[index].location),
            destinations: [
              for (final destination in _destinations)
                NavigationDestination(icon: Icon(destination.icon), selectedIcon: Icon(destination.selectedIcon), label: destination.label),
              const NavigationDestination(icon: Icon(Icons.grid_view_outlined), label: 'المزيد'),
            ],
          ),
        );
      }),
    );
  }
}

class _ShellDestination {
  const _ShellDestination({required this.label, required this.icon, required this.selectedIcon, required this.location});
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final String location;
}

class _MoreItem extends StatelessWidget {
  const _MoreItem({required this.icon, required this.title, required this.onTap});
  final IconData icon;
  final String title;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => ListTile(leading: Icon(icon), title: Text(title), trailing: const Icon(Icons.chevron_left), onTap: onTap);
}
