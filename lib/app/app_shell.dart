import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../core/config/app_config.dart';
import '../core/theme/codex_theme.dart';

/// Single responsive navigation shell shared by every authenticated feature page.
class AppShell extends StatelessWidget {
  const AppShell({required this.child, super.key});
  final Widget child;

  List<_ShellDestination> _destinations(bool isArabic) => [
    _ShellDestination(label: isArabic ? 'الرئيسية' : 'Home', icon: Icons.home_outlined, selectedIcon: Icons.home, location: '/home'),
    _ShellDestination(label: isArabic ? 'العملاء' : 'Clients', icon: Icons.people_outline, selectedIcon: Icons.people, location: '/clients'),
    const _ShellDestination(label: 'CRM', icon: Icons.forum_outlined, selectedIcon: Icons.forum, location: '/crm'),
    _ShellDestination(label: isArabic ? 'المهام' : 'Tasks', icon: Icons.task_alt_outlined, selectedIcon: Icons.task_alt, location: '/tasks'),
  ];

  int _selectedIndex(String location, List<_ShellDestination> destinations) {
    for (var i = 0; i < destinations.length; i++) {
      if (location == destinations[i].location || location.startsWith('${destinations[i].location}/')) return i;
    }
    return destinations.length;
  }

  void _openMore(BuildContext context, bool isArabic) {
    final router = GoRouter.of(context);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: Directionality(
          textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheetContext).height * .8),
            child: ListView(
              shrinkWrap: true,
              children: [
                ListTile(title: Text(isArabic ? 'المزيد' : 'More', style: const TextStyle(fontWeight: FontWeight.w800))),
                _MoreItem(icon: Icons.account_balance_wallet_outlined, title: isArabic ? 'الإدارة المالية' : 'Finance', isArabic: isArabic, onTap: () => _navigate(sheetContext, router, '/finance')),
                _MoreItem(icon: Icons.badge_outlined, title: isArabic ? 'الموارد البشرية' : 'Human Resources', isArabic: isArabic, onTap: () => _navigate(sheetContext, router, '/people')),
                _MoreItem(icon: Icons.forum_outlined, title: 'CODEX Chat', isArabic: isArabic, onTap: () => _navigate(sheetContext, router, '/chat')),
                _MoreItem(icon: Icons.smart_toy_outlined, title: isArabic ? 'مساعدو CODEX AI' : 'CODEX AI Agents', isArabic: isArabic, onTap: () => _navigate(sheetContext, router, '/agents')),
                _MoreItem(icon: Icons.work_outline, title: isArabic ? 'المشاريع' : 'Projects', isArabic: isArabic, onTap: () => _navigate(sheetContext, router, '/projects')),
                _MoreItem(icon: Icons.notifications_outlined, title: isArabic ? 'الإشعارات' : 'Notifications', isArabic: isArabic, onTap: () => _navigate(sheetContext, router, '/notifications')),
                _MoreItem(icon: Icons.assessment_outlined, title: isArabic ? 'تقارير الأداء' : 'Reports', isArabic: isArabic, onTap: () => _navigate(sheetContext, router, '/reports')),
                _MoreItem(icon: Icons.person_outline, title: isArabic ? 'الملف الشخصي' : 'Profile', isArabic: isArabic, onTap: () => _navigate(sheetContext, router, '/profile')),
                _MoreItem(icon: Icons.manage_accounts_outlined, title: isArabic ? 'إدارة المستخدمين' : 'User management', isArabic: isArabic, onTap: () => _navigate(sheetContext, router, '/users')),
                _MoreItem(icon: Icons.settings_outlined, title: isArabic ? 'الإعدادات' : 'Settings', isArabic: isArabic, onTap: () => _navigate(sheetContext, router, '/settings')),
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
    return Column(children: [const _DemoModeNotice(), Expanded(child: content)]);
  }

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).matchedLocation;
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final destinations = _destinations(isArabic);
    final selectedIndex = _selectedIndex(location, destinations);
    final moreLabel = isArabic ? 'المزيد' : 'More';
    return Directionality(
      textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: LayoutBuilder(builder: (context, constraints) {
        if (constraints.maxWidth >= 900) {
          return Scaffold(
            body: Row(children: [
              NavigationRail(
                extended: constraints.maxWidth >= 1200,
                selectedIndex: selectedIndex,
                onDestinationSelected: (index) => index == destinations.length ? _openMore(context, isArabic) : context.go(destinations[index].location),
                destinations: [
                  for (final destination in destinations)
                    NavigationRailDestination(icon: Icon(destination.icon), selectedIcon: Icon(destination.selectedIcon), label: Text(destination.label)),
                  NavigationRailDestination(icon: const Icon(Icons.grid_view_outlined), label: Text(moreLabel)),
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
            height: CodexControlSize.navigationHeight,
            elevation: 0,
            backgroundColor: Theme.of(context).colorScheme.surface,
            indicatorColor: Theme.of(context).colorScheme.primaryContainer,
            labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
            selectedIndex: selectedIndex,
            onDestinationSelected: (index) => index == destinations.length ? _openMore(context, isArabic) : context.go(destinations[index].location),
            destinations: [
              for (final destination in destinations)
                NavigationDestination(icon: Icon(destination.icon), selectedIcon: Icon(destination.selectedIcon), label: destination.label),
              NavigationDestination(icon: const Icon(Icons.grid_view_outlined), label: moreLabel),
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
      child: Row(children: [
        Icon(Icons.science_outlined, size: 18, color: colors.onTertiaryContainer),
        const SizedBox(width: 8),
        Expanded(child: Text(
          isArabic
              ? 'وضع تجريبي: التغييرات محلية ومؤقتة ولن تُحفظ في قاعدة البيانات.'
              : 'Demo mode: changes are temporary and are not saved to the database.',
          style: TextStyle(color: colors.onTertiaryContainer, fontSize: 12, fontWeight: FontWeight.w600),
        )),
      ]),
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
  const _MoreItem({required this.icon, required this.title, required this.isArabic, required this.onTap});
  final IconData icon;
  final String title;
  final bool isArabic;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(icon),
    title: Text(title),
    trailing: Icon(isArabic ? Icons.chevron_left : Icons.chevron_right),
    onTap: onTap,
  );
}
