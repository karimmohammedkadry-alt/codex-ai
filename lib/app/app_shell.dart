import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../core/config/app_config.dart';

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
          textDirection: TextDirection.rtl,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheetContext).height * .8),
            child: ListView(
              shrinkWrap: true,
              children: [
                const ListTile(title: Text('المزيد', style: TextStyle(fontWeight: FontWeight.w800))),
                _MoreItem(icon: Icons.work_outline, title: 'المشاريع', onTap: () => _navigate(sheetContext, router, '/projects')),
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

  Widget _withDemoNotice(BuildContext context, Widget content) {
    if (!AppConfig.useDemoData) return content;
    return Column(
      children: [
        const _DemoModeNotice(),
        Expanded(child: content),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).matchedLocation;
    final selectedIndex = _selectedIndex(location);
    final isRtl = Localizations.localeOf(context).languageCode == 'ar';
    return Directionality(
      textDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
      child: LayoutBuilder(builder: (context, constraints) {
        if (constraints.maxWidth >= 900) {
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
              Expanded(child: _withDemoNotice(context, child)),
            ]),
          );
        }
        return Scaffold(
          body: _withDemoNotice(context, child),
          bottomNavigationBar: NavigationBar(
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

class _DemoModeNotice extends StatelessWidget {
  const _DemoModeNotice();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
      color: colors.tertiaryContainer,
      child: Row(
        children: [
          Icon(Icons.science_outlined, size: 18, color: colors.onTertiaryContainer),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              isArabic
                  ? 'وضع تجريبي: التغييرات محلية ومؤقتة ولن تُحفظ في قاعدة البيانات.'
                  : 'Demo mode: changes are temporary and are not saved to the database.',
              style: TextStyle(color: colors.onTertiaryContainer, fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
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
