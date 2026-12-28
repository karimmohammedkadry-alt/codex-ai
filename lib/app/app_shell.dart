import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../core/widgets/codex_workspace_background.dart';
import '../core/providers/core_providers.dart';
import '../core/security/access_policy.dart';
import '../core/theme/codex_theme.dart';
import '../core/widgets/codex_brand_mark.dart';
import '../core/widgets/codex_loading_skeleton.dart';
import '../core/widgets/codex_error_state.dart';
import '../core/widgets/connection_status_banner.dart';
import '../core/widgets/codex_custom_cursor.dart';

class AppShell extends ConsumerWidget {
  const AppShell({required this.child, super.key});
  final Widget child;

  static const destinations = <_ShellDestination>[
    _ShellDestination(label: 'الرئيسية', icon: Icons.space_dashboard_outlined, selectedIcon: Icons.space_dashboard_rounded, location: '/home'),
    _ShellDestination(label: 'الأعمال', icon: Icons.people_alt_outlined, selectedIcon: Icons.people_alt_rounded, location: '/business-center'),
    _ShellDestination(label: 'التشغيل', icon: Icons.work_outline_rounded, selectedIcon: Icons.work_rounded, location: '/operations-center'),
    _ShellDestination(label: 'السوشيال', icon: Icons.campaign_outlined, selectedIcon: Icons.campaign_rounded, location: '/social'),
    _ShellDestination(label: 'AI Center', icon: Icons.auto_awesome_outlined, selectedIcon: Icons.auto_awesome_rounded, location: '/ai-center'),
    _ShellDestination(label: 'الفريق', icon: Icons.groups_2_outlined, selectedIcon: Icons.groups_2_rounded, location: '/people-center'),
    _ShellDestination(label: 'التحكم', icon: Icons.admin_panel_settings_outlined, selectedIcon: Icons.admin_panel_settings_rounded, location: '/control-center'),
    _ShellDestination(label: 'المالية', icon: Icons.account_balance_wallet_outlined, selectedIcon: Icons.account_balance_wallet_rounded, location: '/finance-center'),
  ];

  int _selectedIndex(String location) {
    if (location == '/home' || location == '/') return 0;
    // Resolve canonical center routes before legacy aliases so a child page
    // always highlights its owning center (not a similarly named old route).
    if (location.startsWith('/business-center')) return 1;
    if (location.startsWith('/operations-center')) return 2;
    if (location.startsWith('/social')) return 3;
    if (location.startsWith('/ai-center')) return 4;
    if (location.startsWith('/people-center')) return 5;
    if (location.startsWith('/control-center')) return 6;
    if (location.startsWith('/finance-center')) return 7;

    // Backward-compatible selection for legacy deep links while redirects
    // finish migrating callers to canonical nested routes.
    if (location.startsWith('/clients') || location.startsWith('/crm') ||
        location.startsWith('/sales') || location.startsWith('/contracts')) return 1;
    if (location.startsWith('/tasks') || location.startsWith('/calendar') ||
        location.startsWith('/projects')) return 2;
    if (location.startsWith('/ai') || location.startsWith('/integrations') ||
        location.startsWith('/knowledge') || location.startsWith('/automation')) return 4;
    if (location.startsWith('/chat') || location.startsWith('/attendance') ||
        location.startsWith('/targets') || location.startsWith('/users')) return 5;
    if (location.startsWith('/invoices') || location.startsWith('/erp')) return 7;
    if (location.startsWith('/settings') || location.startsWith('/reports') ||
        location.startsWith('/profile') || location.startsWith('/notifications') ||
        location.startsWith('/infrastructure') || location.startsWith('/audit') ||
        location.startsWith('/approvals')) return 6;
    return -1;
  }

  Widget _pageTransition(BuildContext context, Widget child, String location) {
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    return TweenAnimationBuilder<double>(
      key: ValueKey(location),
      tween: Tween<double>(begin: reduceMotion ? 1 : 0, end: 1),
      duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      child: child,
      builder: (context, value, page) {
        final progress = value.clamp(0.0, 1.0).toDouble();
        return Opacity(
          opacity: progress,
          child: Transform.translate(
            offset: reduceMotion ? Offset.zero : Offset(0, (1 - progress) * 10),
            child: Transform.scale(
              scale: reduceMotion ? 1 : .992 + (.008 * progress),
              child: page,
            ),
          ),
        );
      },
    );
  }

  void _openMore(BuildContext context, WidgetRef ref) {
    final current = GoRouterState.of(context).matchedLocation;
    final policy = ref.read(accessPolicyProvider).valueOrNull;
    bool canOpen(String path) => policy?.allowsLocation(path) ?? false;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) {
        final isArabic = Localizations.localeOf(sheetContext).languageCode == 'ar';
        return SafeArea(
        child: Directionality(
          textDirection: Localizations.localeOf(sheetContext).languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheetContext).height * .86),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.only(bottom: 12),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                  child: Text(isArabic ? 'مساحة العمل' : 'Workspace', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                ),
                ListTile(
                  leading: const Icon(Icons.search_rounded),
                  title: Text(isArabic ? 'بحث في صفحات النظام' : 'Search workspace'),
                  subtitle: Text(isArabic ? 'ابحث عن أي قسم متاح لحسابك' : 'Find a section available to your account'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _openWorkspaceSearch(context, ref);
                  },
                ),
                if (['/business-center/clients','/business-center/crm','/business-center/sales','/business-center/contracts','/business-center/support'].any(canOpen))
                  _MoreGroup(
                  title: isArabic ? 'مركز الأعمال' : 'Business',
                  icon: Icons.handshake_outlined,
                  expanded: ['/business-center/clients','/business-center/crm','/business-center/sales','/business-center/contracts','/business-center/support','/finance-center/invoices'].any(current.startsWith),
                  children: [
                    if (canOpen('/business-center')) _MoreItem(icon: Icons.dashboard_outlined, title: 'لوحة مركز الأعمال', selected: current == '/business-center', onTap: () => _navigate(sheetContext, '/business-center')),
                    if (canOpen('/business-center/clients')) _MoreItem(icon: Icons.people_alt_outlined, title: 'العملاء', selected: current.startsWith('/business-center/clients'), onTap: () => _navigate(sheetContext, '/business-center/clients')),
                    if (canOpen('/business-center/crm')) _MoreItem(icon: Icons.hub_outlined, title: 'CRM والمتابعات', selected: current.startsWith('/business-center/crm'), onTap: () => _navigate(sheetContext, '/business-center/crm')),
                    if (canOpen('/business-center/sales')) _MoreItem(icon: Icons.point_of_sale_outlined, title: 'المبيعات وعروض الأسعار', selected: current.startsWith('/business-center/sales'), onTap: () => _navigate(sheetContext, '/business-center/sales')),
                    if (canOpen('/business-center/contracts')) _MoreItem(icon: Icons.description_outlined, title: 'العقود', selected: current.startsWith('/business-center/contracts'), onTap: () => _navigate(sheetContext, '/business-center/contracts')),
                    if (canOpen('/business-center/support')) _MoreItem(icon: Icons.support_agent_outlined, title: 'تذاكر الدعم', selected: current.startsWith('/business-center/support'), onTap: () => _navigate(sheetContext, '/business-center/support')),
                    if (canOpen('/finance-center/invoices')) _MoreItem(icon: Icons.receipt_long_outlined, title: 'فواتير العملاء', selected: current.startsWith('/finance-center/invoices'), onTap: () => _navigate(sheetContext, '/finance-center/invoices')),
                  ],
                ),
                if (['/operations-center/tasks','/operations-center/calendar','/operations-center/projects'].any(canOpen))
                  _MoreGroup(
                  title: isArabic ? 'مركز التشغيل' : 'Operations',
                  icon: Icons.work_outline_rounded,
                  expanded: ['/operations-center/tasks','/operations-center/calendar','/operations-center/projects'].any(current.startsWith),
                  children: [
                    if (canOpen('/operations-center')) _MoreItem(icon: Icons.dashboard_outlined, title: 'لوحة مركز التشغيل', selected: current == '/operations-center', onTap: () => _navigate(sheetContext, '/operations-center')),
                    if (canOpen('/operations-center/tasks')) _MoreItem(icon: Icons.task_alt_outlined, title: 'المهام', selected: current.startsWith('/operations-center/tasks'), onTap: () => _navigate(sheetContext, '/operations-center/tasks')),
                    if (canOpen('/operations-center/calendar')) _MoreItem(icon: Icons.calendar_month_outlined, title: 'التقويم الموحد', selected: current.startsWith('/operations-center/calendar'), onTap: () => _navigate(sheetContext, '/operations-center/calendar')),
                    if (canOpen('/operations-center/projects')) _MoreItem(icon: Icons.account_tree_outlined, title: 'المشروعات', selected: current.startsWith('/operations-center/projects'), onTap: () => _navigate(sheetContext, '/operations-center/projects')),
                  ],
                ),
                if (['/people-center/chat','/people-center/attendance','/people-center/targets','/people-center/users'].any(canOpen))
                  _MoreGroup(
                  title: isArabic ? 'مركز الفريق' : 'Team',
                  icon: Icons.groups_2_outlined,
                  expanded: ['/people-center/chat','/people-center/attendance','/people-center/targets','/people-center/users'].any(current.startsWith),
                  children: [
                    if (canOpen('/people-center')) _MoreItem(icon: Icons.dashboard_outlined, title: 'لوحة مركز الفريق', selected: current == '/people-center', onTap: () => _navigate(sheetContext, '/people-center')),
                    if (canOpen('/people-center/chat')) _MoreItem(icon: Icons.forum_outlined, title: 'مركز المحادثات', selected: current.startsWith('/people-center/chat'), onTap: () => _navigate(sheetContext, '/people-center/chat')),
                    if (canOpen('/people-center/targets')) _MoreItem(icon: Icons.track_changes_outlined, title: 'الأهداف والأداء', selected: current.startsWith('/people-center/targets'), onTap: () => _navigate(sheetContext, '/people-center/targets')),
                    if (canOpen('/people-center/attendance')) _MoreItem(icon: Icons.access_time_rounded, title: 'الحضور والانصراف', selected: current == '/people-center/attendance', onTap: () => _navigate(sheetContext, '/people-center/attendance')),
                    if (canOpen('/people-center/attendance/shifts')) _MoreItem(icon: Icons.calendar_month_outlined, title: 'الشيفتات وجداول الدوام', selected: current.startsWith('/people-center/attendance/shifts'), onTap: () => _navigate(sheetContext, '/people-center/attendance/shifts')),
                    if (canOpen('/people-center/users')) _MoreItem(icon: Icons.manage_accounts_outlined, title: 'إدارة المستخدمين', selected: current.startsWith('/people-center/users'), onTap: () => _navigate(sheetContext, '/people-center/users')),
                  ],
                ),
                if (canOpen('/ai-center'))
                  _MoreGroup(
                    title: isArabic ? 'AI Center' : 'AI Center',
                    icon: Icons.auto_awesome_outlined,
                    expanded: current.startsWith('/ai-center'),
                    children: [
                      _MoreItem(icon: Icons.dashboard_outlined, title: 'لوحة AI Center', selected: current == '/ai-center', onTap: () => _navigate(sheetContext, '/ai-center')),
                      if (canOpen('/ai-center/agents')) _MoreItem(icon: Icons.smart_toy_outlined, title: 'AI Agents & Runs', selected: current.startsWith('/ai-center/agents'), onTap: () => _navigate(sheetContext, '/ai-center/agents')),
                      if (canOpen('/ai-center/assistant')) _MoreItem(icon: Icons.smart_toy_outlined, title: 'المساعد الذكي', selected: current.startsWith('/ai-center/assistant'), onTap: () => _navigate(sheetContext, '/ai-center/assistant')),
                      if (canOpen('/ai-center/automation')) _MoreItem(icon: Icons.bolt_outlined, title: 'أتمتة AI', selected: current.startsWith('/ai-center/automation'), onTap: () => _navigate(sheetContext, '/ai-center/automation')),
                      if (canOpen('/ai-center/knowledge')) _MoreItem(icon: Icons.menu_book_outlined, title: 'معرفة AI', selected: current.startsWith('/ai-center/knowledge'), onTap: () => _navigate(sheetContext, '/ai-center/knowledge')),
                      if (canOpen('/ai-center/integrations')) _MoreItem(icon: Icons.integration_instructions_outlined, title: 'تكاملات AI', selected: current.startsWith('/ai-center/integrations'), onTap: () => _navigate(sheetContext, '/ai-center/integrations')),
                    ],
                  ),
                if (canOpen('/finance-center'))
                  _MoreGroup(
                    title: isArabic ? 'المركز المالي' : 'Finance',
                    icon: Icons.account_balance_wallet_outlined,
                    expanded: current.startsWith('/finance-center'),
                    children: [
                      _MoreItem(icon: Icons.dashboard_outlined, title: 'لوحة المركز المالي', selected: current == '/finance-center', onTap: () => _navigate(sheetContext, '/finance-center')),
                      if (canOpen('/finance-center/invoices')) _MoreItem(icon: Icons.receipt_long_outlined, title: 'فواتير المركز المالي', selected: current.startsWith('/finance-center/invoices'), onTap: () => _navigate(sheetContext, '/finance-center/invoices')),
                      ],
                  ),
                if (canOpen('/social'))
                  _MoreGroup(
                    title: isArabic ? 'مركز السوشيال' : 'Social',
                    icon: Icons.campaign_outlined,
                    expanded: current.startsWith('/social'),
                    children: [
                      _MoreItem(
                        icon: Icons.campaign_outlined,
                        title: 'مركز السوشيال',
                        selected: current.startsWith('/social'),
                        onTap: () => _navigate(sheetContext, '/social'),
                      ),
                    ],
                  ),
                if (['/control-center','/control-center/reports','/control-center/infrastructure','/control-center/audit','/control-center/approvals','/control-center/settings/excel-training','/control-center/settings'].any(canOpen))
                  _MoreGroup(
                  title: isArabic ? 'مركز التحكم' : 'Control',
                  icon: Icons.settings_suggest_outlined,
                  expanded: ['/control-center','/control-center/reports','/control-center/infrastructure','/control-center/audit','/control-center/approvals','/control-center/settings/excel-training','/control-center/settings'].any(current.startsWith),
                  children: [
                    if (canOpen('/control-center')) _MoreItem(icon: Icons.dashboard_outlined, title: 'لوحة مركز التحكم', selected: current == '/control-center', onTap: () => _navigate(sheetContext, '/control-center')),
                    if (canOpen('/control-center/approvals')) _MoreItem(icon: Icons.fact_check_outlined, title: 'مركز الموافقات', selected: current.startsWith('/control-center/approvals'), onTap: () => _navigate(sheetContext, '/control-center/approvals')),
                    if (canOpen('/control-center/reports')) _MoreItem(icon: Icons.assessment_outlined, title: 'التقارير والتحليلات', selected: current.startsWith('/control-center/reports'), onTap: () => _navigate(sheetContext, '/control-center/reports')),
                    if (canOpen('/control-center/infrastructure')) _MoreItem(icon: Icons.monitor_heart_outlined, title: 'مراقبة البنية التحتية', selected: current.startsWith('/control-center/infrastructure'), onTap: () => _navigate(sheetContext, '/control-center/infrastructure')),
                    if (canOpen('/control-center/audit')) _MoreItem(icon: Icons.security_outlined, title: 'سجل المراجعة', selected: current.startsWith('/control-center/audit'), onTap: () => _navigate(sheetContext, '/control-center/audit')),
                    if (canOpen('/control-center/settings')) _MoreItem(icon: Icons.settings_outlined, title: 'الإعدادات', selected: current == '/control-center/settings', onTap: () => _navigate(sheetContext, '/control-center/settings')),
                    if (canOpen('/control-center/settings/excel-training')) _MoreItem(icon: Icons.upload_file_outlined, title: 'استيراد العملاء Excel', selected: current.startsWith('/control-center/settings/excel-training'), onTap: () => _navigate(sheetContext, '/control-center/settings/excel-training')),
                  ],
                ),
                if (['/notifications','/profile'].any(canOpen))
                  _MoreGroup(
                    title: isArabic ? 'الحساب' : 'Account',
                    icon: Icons.person_outline_rounded,
                    expanded: ['/notifications','/profile'].any(current.startsWith),
                    children: [
                      if (canOpen('/notifications')) _MoreItem(icon: Icons.notifications_none_rounded, title: 'الإشعارات', selected: current.startsWith('/notifications'), onTap: () => _navigate(sheetContext, '/notifications')),
                      if (canOpen('/profile')) _MoreItem(icon: Icons.person_outline_rounded, title: 'الملف الشخصي', selected: current.startsWith('/profile'), onTap: () => _navigate(sheetContext, '/profile')),
                    ],
                  ),
                const Divider(height: 20),
                StatefulBuilder(builder: (context, setSheetState) => SwitchListTile(
                  value: _CodexUiEffects.soundEnabled,
                  onChanged: (value) {
                    _CodexUiEffects.soundEnabled = value;
                    setSheetState(() {});
                    if (value) _CodexUiEffects.tap();
                  },
                  secondary: const Icon(Icons.volume_up_outlined),
                  title: Text(isArabic ? 'أصوات الواجهة' : 'Interface sounds'),
                  subtitle: Text(isArabic ? 'مؤثر نقر خفيف — مغلق افتراضيًا' : 'Subtle click sound — off by default'),
                )),
              ],
            ),
          ),
        ),
      );
      },
    );
  }

  void _navigate(BuildContext context, String path) {
    final router = GoRouter.of(context);
    Navigator.of(context).pop();
    _CodexUiEffects.tap();
    router.go(path);
  }

  Future<void> _openWorkspaceSearch(BuildContext context, WidgetRef ref) async {
    final policy = ref.read(accessPolicyProvider).valueOrNull;
    final entries = _workspaceSearchItems
        .where((item) => policy?.allowsLocation(item.location) ?? false)
        .toList();
    var query = '';
    var recordMatches = <Map<String, dynamic>>[];
    var searchingRecords = false;
    var recordSearchFailed = false;
    var dialogOpen = true;
    try {
      await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final normalized = query.trim().toLowerCase();
          final matches = entries.where((item) =>
              normalized.isEmpty ||
              item.label.toLowerCase().contains(normalized) ||
              item.keywords.toLowerCase().contains(normalized)).toList();
          final quickActions = <_WorkspaceSearchItem>[
            if (policy?.allowsLocation('/business-center/clients') ?? false)
              const _WorkspaceSearchItem('فتح العملاء', '/business-center/clients', Icons.person_add_alt_1_outlined, ''),
            if (policy?.allowsLocation('/business-center/sales') ?? false)
              const _WorkspaceSearchItem('فتح المبيعات', '/business-center/sales', Icons.add_chart_outlined, ''),
            if (policy?.allowsLocation('/operations-center/projects') ?? false)
              const _WorkspaceSearchItem('فتح المشروعات', '/operations-center/projects', Icons.create_new_folder_outlined, ''),
            if (policy?.allowsLocation('/operations-center/tasks') ?? false)
              const _WorkspaceSearchItem('فتح المهام', '/operations-center/tasks', Icons.add_task_outlined, ''),
            if (policy?.allowsLocation('/finance-center/invoices') ?? false)
              const _WorkspaceSearchItem('فتح الفواتير', '/finance-center/invoices', Icons.post_add_outlined, ''),
          ];

          Future<void> searchWorkspaceRecords(String value) async {
            final term = value.trim().replaceAll(RegExp(r'[%_,()]'), '');
            final canSearchClients = policy?.allowsLocation('/business-center/clients') ?? false;
            final canSearchTasks = (policy?.allows(CodexPermission.viewTasks) ?? false) ||
                (policy?.allows(CodexPermission.manageTasks) ?? false);
            final canSearchProjects = (policy?.allows(CodexPermission.viewProjects) ?? false) ||
                (policy?.allows(CodexPermission.manageProjects) ?? false);
            final canSearchSales = (policy?.allows(CodexPermission.viewSales) ?? false) ||
                (policy?.allows(CodexPermission.manageSales) ?? false);
            final canSearchContracts = (policy?.allows(CodexPermission.viewContracts) ?? false) ||
                (policy?.allows(CodexPermission.manageContracts) ?? false);
            // Invoice SELECT is granted by finance.view; manage-only is not a read grant.
            final canSearchInvoices = policy?.allows(CodexPermission.viewFinance) ?? false;
            if (term.length < 2 ||
                (!canSearchClients && !canSearchTasks && !canSearchProjects &&
                 !canSearchSales && !canSearchContracts && !canSearchInvoices)) {
              setDialogState(() {
                recordMatches = [];
                searchingRecords = false;
                recordSearchFailed = false;
              });
              return;
            }
            setDialogState(() {
              searchingRecords = true;
              recordSearchFailed = false;
            });
            try {
              final db = ref.read(supabaseClientProvider);
              if (db == null) {
                if (dialogOpen && query.trim() == value.trim()) {
                  setDialogState(() {
                    recordMatches = [];
                    recordSearchFailed = true;
                  });
                }
                return;
              }
              final pattern = '%$term%';
              final queries = <Future<List<dynamic>>>[];
              if (canSearchClients) {
                queries.addAll([
                  db.from('clients')
                      .select('id,full_name,company_name,phone')
                      .eq('is_archived', false)
                      .ilike('full_name', pattern)
                      .order('created_at', ascending: false)
                      .limit(5),
                  db.from('clients')
                      .select('id,full_name,company_name,phone')
                      .eq('is_archived', false)
                      .ilike('company_name', pattern)
                      .order('created_at', ascending: false)
                      .limit(5),
                  db.from('clients')
                      .select('id,full_name,company_name,phone')
                      .eq('is_archived', false)
                      .ilike('phone', pattern)
                      .order('created_at', ascending: false)
                      .limit(5),
                ]);
              }
              if (canSearchTasks) {
                queries.addAll([
                  db.from('tasks')
                      .select('id,title,description,project_id,client_id')
                      .ilike('title', pattern)
                      .order('due_at', ascending: true)
                      .limit(5),
                  db.from('tasks')
                      .select('id,title,description,project_id,client_id')
                      .ilike('description', pattern)
                      .order('due_at', ascending: true)
                      .limit(5),
                ]);
              }
              if (canSearchProjects) {
                queries.addAll([
                  db.from('projects')
                      .select('id,name,description,status')
                      .ilike('name', pattern)
                      .order('created_at', ascending: false)
                      .limit(5),
                  db.from('projects')
                      .select('id,name,description,status')
                      .ilike('description', pattern)
                      .order('created_at', ascending: false)
                      .limit(5),
                ]);
              }
              if (canSearchSales) {
                queries.add(db.from('sales_opportunities')
                    .select('id,title,client_id')
                    .ilike('title', pattern)
                    .order('updated_at', ascending: false)
                    .limit(10));
                queries.add(db.from('sales_quotations')
                    .select('id,quote_number,client_id,status')
                    .ilike('quote_number', pattern)
                    .order('created_at', ascending: false)
                    .limit(10));
              }
              if (canSearchContracts) {
                queries.add(db.from('client_contracts')
                    .select('id,title,contract_number,client_id')
                    .ilike('title', pattern)
                    .order('created_at', ascending: false)
                    .limit(10));
                queries.add(db.from('client_contracts')
                    .select('id,title,contract_number,client_id')
                    .ilike('contract_number', pattern)
                    .order('created_at', ascending: false)
                    .limit(10));
              }
              if (canSearchInvoices) {
                queries.add(db.from('client_invoices')
                    .select('id,invoice_number,client_id,status')
                    .ilike('invoice_number', pattern)
                    .order('created_at', ascending: false)
                    .limit(10));
              }
              final results = await Future.wait(queries);
              if (!dialogOpen || query.trim() != value.trim()) return;
              final unique = <String, Map<String, dynamic>>{};
              var resultIndex = 0;
              if (canSearchClients) {
                for (var i = 0; i < 3; i++) {
                  for (final row in results[resultIndex++]) {
                    final item = Map<String, dynamic>.from(row)..['_kind'] = 'client';
                    unique['client:${item['id']}'] = item;
                  }
                }
              }
              if (canSearchTasks) {
                for (var i = 0; i < 2; i++) {
                  for (final row in results[resultIndex++]) {
                    final item = Map<String, dynamic>.from(row)..['_kind'] = 'task';
                    unique['task:${item['id']}'] = item;
                  }
                }
              }
              if (canSearchProjects) {
                for (var i = 0; i < 2; i++) {
                  for (final row in results[resultIndex++]) {
                    final item = Map<String, dynamic>.from(row)..['_kind'] = 'project';
                    unique['project:${item['id']}'] = item;
                  }
                }
              }
              if (canSearchSales) {
                for (final row in results[resultIndex++]) {
                  final item = Map<String, dynamic>.from(row)..['_kind'] = 'sale';
                  unique['sale:${item['id']}'] = item;
                }
                for (final row in results[resultIndex++]) {
                  final item = Map<String, dynamic>.from(row)..['_kind'] = 'quotation';
                  unique['quotation:${item['id']}'] = item;
                }
              }
              if (canSearchContracts) {
                for (var i = 0; i < 2; i++) {
                  for (final row in results[resultIndex++]) {
                    final item = Map<String, dynamic>.from(row)..['_kind'] = 'contract';
                    unique['contract:${item['id']}'] = item;
                  }
                }
              }
              if (canSearchInvoices) {
                for (final row in results[resultIndex++]) {
                  final item = Map<String, dynamic>.from(row)..['_kind'] = 'invoice';
                  unique['invoice:${item['id']}'] = item;
                }
              }
              setDialogState(() => recordMatches = unique.values.toList());
            } catch (_) {
              if (dialogOpen && query.trim() == value.trim()) {
                setDialogState(() {
                  recordMatches = [];
                  recordSearchFailed = true;
                });
              }
            } finally {
              if (dialogOpen && query.trim() == value.trim()) {
                setDialogState(() => searchingRecords = false);
              }
            }
          }

          return AlertDialog(
            backgroundColor: Theme.of(dialogContext).colorScheme.surface,
            surfaceTintColor: Colors.transparent,
            elevation: 18,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
              side: BorderSide(color: Theme.of(dialogContext).colorScheme.outlineVariant.withOpacity(.75)),
            ),
            titlePadding: const EdgeInsets.fromLTRB(22, 22, 22, 8),
            contentPadding: const EdgeInsets.fromLTRB(22, 8, 22, 8),
            actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            title: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Theme.of(dialogContext).colorScheme.primary.withOpacity(.18),
                        Theme.of(dialogContext).colorScheme.secondary.withOpacity(.12),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(Icons.manage_search_rounded, color: Theme.of(dialogContext).colorScheme.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _localizedMenuText('لوحة الأوامر', Localizations.localeOf(dialogContext).languageCode),
                        style: Theme.of(dialogContext).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _localizedMenuText('الصفحات والسجلات المتاحة لحسابك', Localizations.localeOf(dialogContext).languageCode),
                        style: Theme.of(dialogContext).textTheme.bodySmall?.copyWith(color: Theme.of(dialogContext).colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: (MediaQuery.sizeOf(dialogContext).width - 64).clamp(0.0, 480.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    autofocus: true,
                    onChanged: (value) {
                      setDialogState(() => query = value);
                      searchWorkspaceRecords(value);
                    },
                    textDirection: Localizations.localeOf(dialogContext).languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr,
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search_rounded),
                      hintText: _localizedMenuText('ابحث عن صفحة أو قسم...', Localizations.localeOf(dialogContext).languageCode),
                    ),
                  ),
                  if (query.trim().isEmpty && quickActions.isNotEmpty) ...[
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        _localizedMenuText('إجراءات سريعة', Localizations.localeOf(dialogContext).languageCode),
                        style: Theme.of(dialogContext).textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w900,
                          color: Theme.of(dialogContext).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: quickActions.map((action) => ActionChip(
                        avatar: Icon(action.icon, size: 17),
                        label: Text(_localizedMenuText(action.label, Localizations.localeOf(dialogContext).languageCode)),
                        onPressed: () {
                          Navigator.of(dialogContext).pop();
                          _CodexUiEffects.tap();
                          context.go(action.location);
                        },
                      )).toList(),
                    ),
                  ],
                  const SizedBox(height: 12),
                  SizedBox(
                    height: (MediaQuery.sizeOf(dialogContext).height * .42).clamp(160.0, 320.0),
                    child: matches.isEmpty && recordMatches.isEmpty && !searchingRecords
                        ? Center(child: Text(recordSearchFailed
                            ? _localizedMenuText('تعذر البحث في السجلات الآن. تحقق من الاتصال والصلاحيات ثم حاول مرة أخرى.', Localizations.localeOf(dialogContext).languageCode)
                            : _localizedMenuText('لا توجد نتائج مطابقة.', Localizations.localeOf(dialogContext).languageCode)))
                        : ListView.builder(
                            itemCount: recordMatches.length +
                                matches.length + (searchingRecords ? 1 : 0),
                            itemBuilder: (itemContext, index) {
                              if (index < recordMatches.length) {
                                final record = recordMatches[index];
                                final kind = record['_kind'] as String;
                                final title = switch (kind) {
                                  'client' => (record['full_name'] as String?)?.trim().isNotEmpty == true
                                      ? (record['full_name'] as String).trim()
                                      : _localizedMenuText('عميل بدون اسم', Localizations.localeOf(dialogContext).languageCode),
                                  'task' => record['title']?.toString() ?? _localizedMenuText('مهمة بدون عنوان', Localizations.localeOf(dialogContext).languageCode),
                                  'sale' => record['title']?.toString() ?? _localizedMenuText('فرصة بيع', Localizations.localeOf(dialogContext).languageCode),
                                  'quotation' => record['quote_number']?.toString() ?? _localizedMenuText('عرض سعر', Localizations.localeOf(dialogContext).languageCode),
                                  'contract' => record['title']?.toString() ?? _localizedMenuText('عقد بدون عنوان', Localizations.localeOf(dialogContext).languageCode),
                                  'invoice' => record['invoice_number']?.toString() ?? _localizedMenuText('فاتورة', Localizations.localeOf(dialogContext).languageCode),
                                  _ => record['name']?.toString() ?? _localizedMenuText('مشروع بدون اسم', Localizations.localeOf(dialogContext).languageCode),
                                };
                                final subtitle = switch (kind) {
                                  'client' => [
                                      if ((record['company_name'] as String?)?.trim().isNotEmpty == true)
                                        (record['company_name'] as String).trim(),
                                      if ((record['phone'] as String?)?.trim().isNotEmpty == true)
                                        (record['phone'] as String).trim(),
                                    ].join(' • '),
                                  'task' => (record['description']?.toString() ?? '').trim(),
                                  'sale' => _localizedMenuText('فرصة في مسار المبيعات', Localizations.localeOf(dialogContext).languageCode),
                                  'quotation' => (record['status']?.toString() ?? '').trim(),
                                  'contract' => (record['contract_number']?.toString() ?? '').trim(),
                                  'invoice' => (record['status']?.toString() ?? '').trim(),
                                  _ => [
                                      if ((record['status']?.toString() ?? '').isNotEmpty)
                                        record['status'].toString(),
                                      if ((record['description']?.toString() ?? '').trim().isNotEmpty)
                                        record['description'].toString().trim(),
                                    ].join(' • '),
                                };
                                final icon = switch (kind) {
                                  'client' => Icons.person_search_outlined,
                                  'task' => Icons.task_alt_outlined,
                                  'sale' || 'quotation' => Icons.trending_up_rounded,
                                  'contract' => Icons.description_outlined,
                                  'invoice' => Icons.receipt_long_outlined,
                                  _ => Icons.account_tree_outlined,
                                };
                                return ListTile(
                                  leading: Icon(icon),
                                  title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
                                  subtitle: subtitle.isEmpty ? null : Text(
                                    _localizedMenuText(subtitle, Localizations.localeOf(dialogContext).languageCode), maxLines: 1, overflow: TextOverflow.ellipsis,
                                  ),
                                  trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14),
                                  onTap: () {
                                    Navigator.of(dialogContext).pop();
                                    _CodexUiEffects.tap();
                                    final id = Uri.encodeComponent(record['id'] as String);
                                    final destination = switch (kind) {
                                      'client' => '/business-center/clients/$id',
                                      'task' => '/tasks?taskId=$id',
                                      'sale' || 'quotation' => '/business-center/sales',
                                      'contract' => '/business-center/contracts',
                                      'invoice' => '/finance-center/invoices',
                                      _ => '/operations-center/projects/$id/lifecycle',
                                    };
                                    context.go(destination);
                                  },
                                );
                              }
                              if (searchingRecords && index == recordMatches.length) {
                                return const Padding(
                                  padding: EdgeInsets.all(12),
                                  child: Center(child: CircularProgressIndicator()),
                                );
                              }
                              final item = matches[index - recordMatches.length -
                                  (searchingRecords ? 1 : 0)];
                              return ListTile(
                                leading: Icon(item.icon),
                                title: Text(_localizedMenuText(item.label, Localizations.localeOf(dialogContext).languageCode)),
                                trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14),
                                onTap: () {
                                  Navigator.of(dialogContext).pop();
                                  _CodexUiEffects.tap();
                                  context.go(item.location);
                                },
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(Localizations.localeOf(dialogContext).languageCode == 'ar' ? 'إغلاق' : 'Close'),
              ),
            ],
          );
        },
      ),
      );
    } finally {
      dialogOpen = false;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accessPolicyState = ref.watch(accessPolicyProvider);
    final policy = accessPolicyState.valueOrNull;
    final pageChild = accessPolicyState.isLoading
        ? CodexLoadingSkeleton(
            title: 'CODEX WORKSPACE',
            subtitle: _localizedMenuText('جارٍ تحميل صلاحيات الحساب وتجهيز مساحة العمل…', Localizations.localeOf(context).languageCode),
          )
        : accessPolicyState.hasError
            ? CodexErrorState(
                title: _localizedMenuText('تعذر تحميل مساحة العمل', Localizations.localeOf(context).languageCode),
                message: _localizedMenuText('الاتصال بالخادم ضعيف أو غير متاح. أعد المحاولة عند استقرار الإنترنت.', Localizations.localeOf(context).languageCode),
                onRetry: () => ref.invalidate(accessPolicyProvider),
              )
            : child;
    final location = GoRouterState.of(context).matchedLocation;
    final selected = _selectedIndex(location);
    final visibleDestinations = destinations
        .where((destination) => policy?.allowsLocation(destination.location) ?? false)
        .toList();
    // If a restricted account can open only a secondary module (for example
    // Reports or Attendance), never show an inaccessible Home shortcut.
    final fallbackDestination = _ShellDestination(
      label: _localizedMenuText('الملف الشخصي', Localizations.localeOf(context).languageCode),
      icon: Icons.person_outline_rounded,
      selectedIcon: Icons.person_rounded,
      location: '/profile',
    );
    final safeVisibleDestinations = visibleDestinations.isEmpty
        ? <_ShellDestination>[fallbackDestination]
        : visibleDestinations;
    final selectedPath = selected < 0 ? null : destinations[selected].location;
    final visibleSelected = safeVisibleDestinations.indexWhere((destination) => destination.location == selectedPath);
    // Keep the primary phone navigation focused on daily work. Social
    // remains available from More, while Team gets a first-class tab.
    const phonePriority = <String>[
      '/home',
      '/business-center',
      '/operations-center',
      '/people-center',
    ];
    final allowedPhoneDestinations = phonePriority
        .map((location) => destinations.firstWhere((destination) => destination.location == location))
        .where((destination) => policy?.allowsLocation(destination.location) ?? false)
        .toList();
    final phoneDestinations = allowedPhoneDestinations.isEmpty
        ? <_ShellDestination>[safeVisibleDestinations.first]
        : allowedPhoneDestinations;
    // The phone bar is a filtered subset, so it needs its own selected index.
    // Reusing visibleSelected can highlight the wrong tab when earlier routes
    // are hidden by the user's permission policy.
    final phoneSelected = selectedPath == null
        ? -1
        : phoneDestinations.indexWhere((destination) => destination.location == selectedPath);
    final rtl = Localizations.localeOf(context).languageCode == 'ar';
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): () => _openWorkspaceSearch(context, ref),
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true): () => _openWorkspaceSearch(context, ref),
        const SingleActivator(LogicalKeyboardKey.keyP, control: true, shift: true): () => _openWorkspaceSearch(context, ref),
      },
      child: Focus(
        autofocus: true,
        child: Directionality(
          textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
          child: CodexCustomCursor(
            child: LayoutBuilder(builder: (context, constraints) {
        if (constraints.maxWidth >= 1120) {
          return Scaffold(body: Row(children: [
            _DesktopSidebar(selected: selected, onSelect: (path) {
              _CodexUiEffects.tap();
              context.go(path);
            }),
            Expanded(child: Column(children: [
              _WorkspaceTopBar(onSearch: () => _openWorkspaceSearch(context, ref)),
              Expanded(child: Column(children: [
                _HubNavigationBar(location: location, policy: policy),
                const ConnectionStatusBanner(),
                Expanded(child: CodexWorkspaceBackground(child: _pageTransition(context, pageChild, location))),
              ])),
            ])),
          ]));
        }
        if (constraints.maxWidth >= 850) {
          // Keep portrait/small tablets compact; use a labelled rail when
          // landscape space is available without squeezing the workspace.
          final extendedRail = constraints.maxWidth >= 1000;
          return Scaffold(body: Row(children: [
            Material(
              color: Theme.of(context).colorScheme.surface,
              child: NavigationRail(
                backgroundColor: Colors.transparent,
                selectedIndex: visibleSelected < 0 ? null : visibleSelected,
                onDestinationSelected: (i) {
                  _CodexUiEffects.tap();
                  context.go(safeVisibleDestinations[i].location);
                },
                extended: extendedRail,
                minWidth: CodexColors.desktopSidebarCollapsedWidth,
                minExtendedWidth: 208,
                labelType: extendedRail ? NavigationRailLabelType.none : NavigationRailLabelType.all,
                groupAlignment: -.82,
                useIndicator: true,
                destinations: [
                  for (final d in safeVisibleDestinations)
                    NavigationRailDestination(
                      icon: Icon(d.icon),
                      selectedIcon: Icon(d.selectedIcon),
                      label: Text(_localizedMenuText(d.label, Localizations.localeOf(context).languageCode)),
                    ),
                ],
              ),
            ),
            const VerticalDivider(width: 1),
            Expanded(child: Column(children: [
              _WorkspaceTopBar(onSearch: () => _openWorkspaceSearch(context, ref)),
              Expanded(child: Column(children: [
                _HubNavigationBar(location: location, policy: policy),
                const ConnectionStatusBanner(),
                Expanded(child: CodexWorkspaceBackground(child: _pageTransition(context, pageChild, location))),
              ])),
            ])),
          ]));
        }
        final phoneIndex = phoneSelected >= 0 ? phoneSelected : phoneDestinations.length;
        return Scaffold(
          body: Column(children: [
                _HubNavigationBar(location: location, policy: policy),
                const ConnectionStatusBanner(),
                Expanded(child: CodexWorkspaceBackground(child: _pageTransition(context, pageChild, location))),
              ]),
          bottomNavigationBar: NavigationBar(
            height: 74,
            elevation: 0,
            labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
            selectedIndex: phoneIndex,
            onDestinationSelected: (i) {
              if (i == phoneDestinations.length) {
                _openMore(context, ref);
                return;
              }
              _CodexUiEffects.tap();
              context.go(phoneDestinations[i].location);
            },
            destinations: [
              for (final d in phoneDestinations)
                NavigationDestination(icon: Icon(d.icon), selectedIcon: Icon(d.selectedIcon), label: _localizedMenuText(d.label, Localizations.localeOf(context).languageCode)),
              NavigationDestination(icon: const Icon(Icons.grid_view_rounded), label: _localizedMenuText('المزيد', Localizations.localeOf(context).languageCode)),
            ],
          ),
        );
            }),
          ),
        ),
      ),
    );
  }
}

class _HubNavItem {
  const _HubNavItem(this.label, this.location, this.icon);
  final String label;
  final String location;
  final IconData icon;
}

List<_HubNavItem> _hubItemsForLocation(String location) {
  if (['/business-center','/clients','/crm','/sales','/contracts'].any(location.startsWith)) {
    return const [
      _HubNavItem('نظرة عامة', '/business-center', Icons.dashboard_outlined),
      _HubNavItem('العملاء', '/business-center/clients', Icons.people_alt_outlined),
      _HubNavItem('CRM والمتابعات', '/business-center/crm', Icons.hub_outlined),
      _HubNavItem('المبيعات', '/business-center/sales', Icons.trending_up_rounded),
      _HubNavItem('العقود', '/business-center/contracts', Icons.description_outlined),
    ];
  }
  if (['/operations-center','/tasks','/calendar','/projects','/knowledge','/automation'].any(location.startsWith)) {
    return const [
      _HubNavItem('نظرة عامة', '/operations-center', Icons.dashboard_outlined),
      _HubNavItem('المشروعات', '/operations-center/projects', Icons.account_tree_outlined),
      _HubNavItem('المهام', '/operations-center/tasks', Icons.task_alt_outlined),
      _HubNavItem('التقويم', '/operations-center/calendar', Icons.calendar_month_outlined),
    ];
  }
  if (['/people-center','/chat','/attendance','/targets','/users'].any(location.startsWith)) {
    return const [
      _HubNavItem('نظرة عامة', '/people-center', Icons.dashboard_outlined),
      _HubNavItem('إدارة الفريق', '/people-center/users', Icons.groups_2_outlined),
      _HubNavItem('الحضور', '/people-center/attendance', Icons.access_time_rounded),
      _HubNavItem('الأهداف', '/people-center/targets', Icons.track_changes_outlined),
      _HubNavItem('المحادثات', '/people-center/chat', Icons.forum_outlined),
    ];
  }
  if (['/finance-center','/erp','/invoices'].any(location.startsWith)) {
    return const [
      _HubNavItem('نظرة عامة', '/finance-center', Icons.dashboard_outlined),
      _HubNavItem('الفواتير', '/finance-center/invoices', Icons.receipt_long_outlined),
    ];
  }
  if (['/ai-center','/ai','/automation','/knowledge','/integrations'].any(location.startsWith)) {
    return const [
      _HubNavItem('نظرة عامة', '/ai-center', Icons.dashboard_outlined),
      _HubNavItem('المساعد الذكي', '/ai-center/assistant', Icons.auto_awesome_outlined),
      _HubNavItem('AI Agents & Runs', '/ai-center/agents', Icons.smart_toy_outlined),
      _HubNavItem('الأتمتة', '/ai-center/automation', Icons.bolt_outlined),
      _HubNavItem('قاعدة المعرفة', '/ai-center/knowledge', Icons.menu_book_outlined),
      _HubNavItem('التكاملات', '/ai-center/integrations', Icons.integration_instructions_outlined),
    ];
  }
  if (['/control-center','/reports','/infrastructure','/audit','/approvals','/settings'].any(location.startsWith)) {
    return const [
      _HubNavItem('نظرة عامة', '/control-center', Icons.dashboard_outlined),
      _HubNavItem('المراقبة', '/control-center/infrastructure', Icons.monitor_heart_outlined),
      _HubNavItem('التقارير', '/control-center/reports', Icons.assessment_outlined),
      _HubNavItem('الموافقات', '/control-center/approvals', Icons.fact_check_outlined),
      _HubNavItem('سجل التدقيق', '/control-center/audit', Icons.policy_outlined),
      _HubNavItem('الإعدادات', '/control-center/settings', Icons.settings_outlined),
      _HubNavItem('سجل النظام', '/control-center/settings/system-logs', Icons.receipt_long_outlined),
    ];
  }
  if (location.startsWith('/social')) {
    return const [_HubNavItem('نظرة عامة', '/social', Icons.campaign_outlined)];
  }
  return const [];
}

class _HubNavigationBar extends StatelessWidget {
  const _HubNavigationBar({required this.location, required this.policy});
  final String location;
  final AccessPolicy? policy;

  @override
  Widget build(BuildContext context) {
    final items = _hubItemsForLocation(location)
        .where((item) => policy?.allowsLocation(item.location) ?? false)
        .toList();
    if (items.length < 2) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final language = Localizations.localeOf(context).languageCode;
    return Material(
      color: theme.colorScheme.surface,
      child: SizedBox(
        height: 54,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
          itemCount: items.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (context, index) {
            final item = items[index];
            final isCenterRoot = item.location.endsWith('-center');
            final selected = location == item.location ||
                (!isCenterRoot && location.startsWith('${item.location}/'));
            final label = language == 'en' ? switch (item.label) {
              'نظرة عامة' => 'Overview',
              'العملاء' => 'Clients',
              'CRM والمتابعات' => 'CRM & Follow-ups',
              'المبيعات' => 'Sales',
              'العقود' => 'Contracts',
              'الفواتير' => 'Invoices',
              'المشروعات' => 'Projects',
              'المهام' => 'Tasks',
              'التقويم' => 'Calendar',
              'قاعدة المعرفة' => 'Knowledge',
              'الأتمتة' => 'Automation',
              'الفريق' => 'Team',
              'الحضور' => 'Attendance',
              'الأهداف' => 'Targets',
              'المحادثات' => 'Chat',
              'المالية' => 'Finance',
              'التقارير' => 'Reports',
              'التكاملات' => 'Integrations',
              'المراقبة' => 'Monitoring',
              'الموافقات' => 'Approvals',
              'الإعدادات' => 'Settings',
              'سجل النظام' => 'System logs',
              _ => item.label,
            } : item.label;
            return ChoiceChip(
              avatar: Icon(
                item.icon,
                size: 17,
                color: selected ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant,
              ),
              label: Text(
                label,
                style: TextStyle(
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected ? theme.colorScheme.primary : theme.colorScheme.onSurface,
                ),
              ),
              selected: selected,
              selectedColor: theme.colorScheme.primary.withOpacity(.12),
              backgroundColor: theme.colorScheme.surface,
              side: BorderSide(
                color: selected ? theme.colorScheme.primary.withOpacity(.45) : theme.colorScheme.outlineVariant,
              ),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              showCheckmark: false,
              onSelected: (_) {
                if (!selected) {
                  _CodexUiEffects.tap();
                  context.go(item.location);
                }
              },
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
            );
          },
        ),
      ),
    );
  }
}

class _WorkspaceTopBar extends ConsumerWidget {
  const _WorkspaceTopBar({required this.onSearch});
  final VoidCallback onSearch;

  Future<void> _confirmSignOut(BuildContext context, WidgetRef ref) async {
    final languageCode = Localizations.localeOf(context).languageCode;
    final english = languageCode == 'en';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.logout_rounded),
        title: Text(english ? 'Sign out' : 'تسجيل الخروج'),
        content: Text(english
            ? 'Are you sure you want to sign out of your CODEX workspace?'
            : 'هل أنت متأكد أنك تريد تسجيل الخروج من مساحة عمل CODEX؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(english ? 'Cancel' : 'إلغاء'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            icon: const Icon(Icons.logout_rounded, size: 18),
            label: Text(english ? 'Sign out' : 'تسجيل الخروج'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await ref.read(sessionRepositoryProvider).signOut();
      if (context.mounted) context.go('/login');
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(english
              ? 'Could not sign out. Please try again.'
              : 'تعذر تسجيل الخروج، حاول مرة أخرى.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final languageCode = Localizations.localeOf(context).languageCode;
    final policy = ref.watch(accessPolicyProvider).valueOrNull;
    final canViewNotifications = policy?.allowsLocation('/notifications') ?? false;
    final canViewProfile = policy?.allowsLocation('/profile') ?? false;
    return Material(
      color: theme.colorScheme.surface,
      child: LayoutBuilder(builder: (context, constraints) {
        final compact = constraints.maxWidth < 980;
        return Container(
          height: CodexColors.topBarHeight,
          padding: EdgeInsets.symmetric(horizontal: compact ? 16 : 24),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: theme.dividerColor.withOpacity(.85))),
          ),
          child: Row(children: [
            const CodexBrandMark(size: 38),
            const SizedBox(width: 12),
            Expanded(child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CODEX WORKSPACE',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 9,
                    letterSpacing: 1.25,
                    fontWeight: FontWeight.w900,
                    color: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _localizedMenuText(_workspaceTitleForLocation(GoRouterState.of(context).matchedLocation), languageCode),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900),
                ),
              ],
            )),
            const SizedBox(width: 12),
            if (compact)
              IconButton.filledTonal(
                tooltip: _localizedMenuText('بحث في الصفحات', languageCode),
                onPressed: onSearch,
                icon: const Icon(Icons.search_rounded),
              )
            else
              OutlinedButton.icon(
                onPressed: onSearch,
                icon: const Icon(Icons.search_rounded, size: 18),
                label: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(_localizedMenuText('بحث في الصفحات', languageCode)),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest.withOpacity(.7),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: theme.colorScheme.outlineVariant),
                    ),
                    child: Text('Ctrl K', style: theme.textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w800)),
                  ),
                ]),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(176, CodexColors.mobileTapTarget),
                  foregroundColor: theme.colorScheme.onSurface,
                  backgroundColor: theme.colorScheme.surface,
                  side: BorderSide(color: theme.dividerColor),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                ),
              ),
            const SizedBox(width: 8),
            if (canViewNotifications)
              IconButton(
                tooltip: _localizedMenuText('الإشعارات', languageCode),
                onPressed: () => context.go('/notifications'),
                icon: const Icon(Icons.notifications_none_rounded),
              ),
            if (canViewProfile)
              IconButton(
                tooltip: _localizedMenuText('الملف الشخصي', languageCode),
                onPressed: () => context.go('/profile'),
                icon: const Icon(Icons.account_circle_outlined),
              ),
            IconButton(
              tooltip: _localizedMenuText('تسجيل الخروج', languageCode),
              onPressed: () => _confirmSignOut(context, ref),
              icon: const Icon(Icons.logout_rounded),
            ),
          ]),
        );
      }),
    );
  }
}

String _workspaceTitleForLocation(String location) {
  if (location == '/' || location.startsWith('/home')) return 'الرئيسية';
  if (location.startsWith('/business-center/clients')) return 'العملاء';
  if (location.startsWith('/business-center/crm')) return 'CRM والمتابعات';
  if (location.startsWith('/business-center/sales')) return 'المبيعات وعروض الأسعار';
  if (location.startsWith('/business-center/contracts')) return 'العقود';
  if (location.startsWith('/operations-center/projects')) return 'المشروعات';
  if (location.startsWith('/operations-center/tasks')) return 'المهام';
  if (location.startsWith('/operations-center/calendar')) return 'التقويم الموحد';
  if (location.startsWith('/operations-center/knowledge')) return 'قاعدة المعرفة';
  if (location.startsWith('/operations-center/automation')) return 'الأتمتة';
  if (location.startsWith('/people-center/chat')) return 'مركز المحادثات';
  if (location.startsWith('/people-center/users')) return 'الموظفون والصلاحيات';
  if (location.startsWith('/people-center/attendance')) return 'الحضور والانصراف';
  if (location.startsWith('/people-center/targets')) return 'الأهداف والأداء';
  if (location.startsWith('/finance-center')) return 'المركز المالي';
  if (location.startsWith('/ai-center/agents')) return 'AI Agents & Runs';
  if (location.startsWith('/ai-center/assistant')) return 'مساعد CODEX';
  if (location.startsWith('/ai-center/integrations')) return 'تكاملات AI';
  if (location.startsWith('/ai-center/automation')) return 'أتمتة AI';
  if (location.startsWith('/ai-center/knowledge')) return 'معرفة AI';
  if (location.startsWith('/control-center/infrastructure')) return 'مراقبة البنية التحتية';
  if (location.startsWith('/control-center/reports')) return 'التقارير والتحليلات';
  if (location.startsWith('/control-center/approvals')) return 'مركز الموافقات';
  if (location.startsWith('/control-center/audit')) return 'سجل المراجعة';
  if (location.startsWith('/control-center/settings')) return 'الإعدادات';
  if (location.startsWith('/clients')) return 'العملاء';
  if (location.startsWith('/crm')) return 'CRM والمتابعات';
  if (location.startsWith('/sales')) return 'المبيعات وعروض الأسعار';
  if (location.startsWith('/contracts')) return 'العقود';
  if (location.startsWith('/invoices')) return 'الفواتير';
  if (location.startsWith('/projects')) return 'المشروعات';
  if (location.startsWith('/tasks')) return 'المهام';
  if (location.startsWith('/calendar')) return 'التقويم الموحد';
  if (location.startsWith('/chat')) return 'مركز المحادثات';
  if (location.startsWith('/users')) return 'الموظفون والصلاحيات';
  if (location.startsWith('/attendance')) return 'الحضور والانصراف';
  if (location.startsWith('/targets')) return 'الأهداف والأداء';
  if (location.startsWith('/reports')) return 'التقارير والتحليلات';
  if (location.startsWith('/approvals')) return 'مركز الموافقات';
  if (location.startsWith('/notifications')) return 'الإشعارات';
  if (location.startsWith('/profile')) return 'الملف الشخصي';
  if (location.startsWith('/settings')) return 'الإعدادات';
  if (location.startsWith('/ai')) return 'مساعد CODEX';
  if (location.startsWith('/erp')) return 'المالية والتشغيل';
  if (location.startsWith('/infrastructure')) return 'مراقبة البنية التحتية';
  if (location.startsWith('/audit')) return 'سجل المراجعة';
  if (location.startsWith('/integrations')) return 'التكاملات';
  if (location.startsWith('/automation')) return 'الأتمتة';
  if (location.startsWith('/knowledge')) return 'قاعدة المعرفة';
  if (location.startsWith('/social')) return 'مركز السوشيال';
  return 'منصة إدارة الأعمال';
}

class _WorkspaceSearchItem {
  const _WorkspaceSearchItem(this.label, this.location, this.icon, this.keywords);
  final String label;
  final String location;
  final IconData icon;
  final String keywords;
}

const _workspaceSearchItems = <_WorkspaceSearchItem>[
  _WorkspaceSearchItem('الرئيسية', '/home', Icons.home_outlined, 'dashboard overview'),
  _WorkspaceSearchItem('العملاء', '/business-center/clients', Icons.people_alt_outlined, 'customers clients'),
  _WorkspaceSearchItem('CRM والمتابعات', '/business-center/crm', Icons.hub_outlined, 'crm follow up'),
  _WorkspaceSearchItem('المبيعات وعروض الأسعار', '/business-center/sales', Icons.point_of_sale_outlined, 'sales pipeline quotations'),
  _WorkspaceSearchItem('المشروعات', '/operations-center/projects', Icons.account_tree_outlined, 'projects'),
  _WorkspaceSearchItem('المهام', '/operations-center/tasks', Icons.task_alt_outlined, 'tasks'),
  _WorkspaceSearchItem('قاعدة المعرفة', '/ai-center/knowledge', Icons.menu_book_outlined, 'knowledge'),
  _WorkspaceSearchItem('الفواتير', '/finance-center/invoices', Icons.receipt_long_outlined, 'invoices'),
  _WorkspaceSearchItem('العقود', '/business-center/contracts', Icons.description_outlined, 'contracts'),
  _WorkspaceSearchItem('المركز المالي', '/finance-center', Icons.account_balance_wallet_outlined, 'erp finance expenses'),
  _WorkspaceSearchItem('مركز المحادثات', '/people-center/chat', Icons.forum_outlined, 'chat messages'),
  _WorkspaceSearchItem('الموظفون والصلاحيات', '/people-center/users', Icons.manage_accounts_outlined, 'users employees permissions'),
  _WorkspaceSearchItem('الحضور والانصراف', '/people-center/attendance', Icons.access_time_outlined, 'attendance'),
  _WorkspaceSearchItem('الشيفتات وجداول الدوام', '/people-center/attendance/shifts', Icons.calendar_month_outlined, 'attendance shifts schedule'),
  _WorkspaceSearchItem('الأهداف والأداء', '/people-center/targets', Icons.track_changes_outlined, 'targets performance'),
  _WorkspaceSearchItem('التقارير والتحليلات', '/control-center/reports', Icons.assessment_outlined, 'reports analytics'),
  _WorkspaceSearchItem('الإشعارات', '/notifications', Icons.notifications_none_outlined, 'notifications'),
  _WorkspaceSearchItem('مساعد CODEX', '/ai-center/assistant', Icons.auto_awesome_outlined, 'ai assistant agents'),
  _WorkspaceSearchItem('التكاملات', '/ai-center/integrations', Icons.api_outlined, 'integrations api'),
  _WorkspaceSearchItem('الأتمتة', '/ai-center/automation', Icons.bolt_outlined, 'automation'),
  _WorkspaceSearchItem('مراقبة البنية التحتية', '/control-center/infrastructure', Icons.monitor_heart_outlined, 'infrastructure monitoring'),
  _WorkspaceSearchItem('سجل المراجعة', '/control-center/audit', Icons.security_outlined, 'audit logs'),
  _WorkspaceSearchItem('الإعدادات', '/control-center/settings', Icons.settings_outlined, 'settings'),
  _WorkspaceSearchItem('استيراد العملاء Excel', '/control-center/settings/excel-training', Icons.upload_file_outlined, 'excel import clients'),
  _WorkspaceSearchItem('الملف الشخصي', '/profile', Icons.person_outline_rounded, 'profile account'),
  _WorkspaceSearchItem('مركز السوشيال', '/social', Icons.campaign_outlined, 'social media marketing'),
];

class _DesktopSidebar extends ConsumerStatefulWidget {
  const _DesktopSidebar({required this.selected, required this.onSelect});
  final int selected;
  final ValueChanged<String> onSelect;

  @override
  ConsumerState<_DesktopSidebar> createState() => _DesktopSidebarState();
}

class _DesktopSidebarState extends ConsumerState<_DesktopSidebar> {
  bool _collapsed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final policy = ref.watch(accessPolicyProvider).valueOrNull;
    final currentLocation = GoRouterState.of(context).matchedLocation;
    bool canOpen(String path) => policy?.allowsLocation(path) ?? false;
    return Theme(
      data: theme.copyWith(
        colorScheme: theme.colorScheme.copyWith(
          primary: CodexColors.sidebarAccent,
          surface: CodexColors.navy,
          onSurface: Colors.white,
          onSurfaceVariant: const Color(0xFFB7C5D8),
        ),
        textTheme: theme.textTheme.apply(bodyColor: Colors.white, displayColor: Colors.white),
        dividerColor: CodexColors.sidebarBorder,
        iconTheme: const IconThemeData(color: Color(0xFFB7C5D8)),
      ),
      child: AnimatedContainer(
        width: _collapsed ? CodexColors.desktopSidebarCollapsedWidth : CodexColors.desktopSidebarWidth,
        duration: MediaQuery.of(context).disableAnimations
            ? Duration.zero
            : const Duration(milliseconds: 260),
        curve: Curves.easeInOutCubic,
        decoration: const BoxDecoration(
          color: CodexColors.navy,
          border: Border(left: BorderSide(color: CodexColors.sidebarBorder)),
        ),
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(_collapsed ? 10 : 20, 18, _collapsed ? 10 : 20, 18),
                child: Row(
                  mainAxisAlignment: _collapsed ? MainAxisAlignment.center : MainAxisAlignment.start,
                  children: [
                    const CodexBrandMark(size: 42),
                    if (!_collapsed) ...[
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('CODEX', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, letterSpacing: 1.5)),
                            Text(_localizedMenuText('نظام إدارة الأعمال', Localizations.localeOf(context).languageCode), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Color(0xFF718096))),
                          ],
                        ),
                      ),
                    ],
                    if (!_collapsed)
                      IconButton(
                        tooltip: _localizedMenuText('طي القائمة الجانبية', Localizations.localeOf(context).languageCode),
                        onPressed: () => setState(() => _collapsed = true),
                        icon: const Icon(Icons.keyboard_double_arrow_right_rounded),
                      )
                    else
                      const SizedBox.shrink(),
                  ],
                ),
              ),
              if (_collapsed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: IconButton(
                    tooltip: _localizedMenuText('توسيع القائمة الجانبية', Localizations.localeOf(context).languageCode),
                    onPressed: () => setState(() => _collapsed = false),
                    icon: const Icon(Icons.keyboard_double_arrow_left_rounded, color: CodexColors.sidebarAccent),
                  ),
                ),
              Expanded(
                child: _collapsed
                    ? ListView(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        children: [
                          for (final item in _workspaceSearchItems.where(
                            (item) => policy?.allowsLocation(item.location) ?? false,
                          ))
                            Padding(
                              padding: const EdgeInsets.only(bottom: 7),
                              child: Tooltip(
                                message: _localizedMenuText(item.label, Localizations.localeOf(context).languageCode),
                                preferBelow: false,
                                child: IconButton(
                                  onPressed: () => widget.onSelect(item.location),
                                  style: IconButton.styleFrom(
                                    backgroundColor: currentLocation == item.location || currentLocation.startsWith('${item.location}/')
                                        ? CodexColors.sidebarSelected
                                        : Colors.transparent,
                                    foregroundColor: currentLocation == item.location || currentLocation.startsWith('${item.location}/')
                                        ? CodexColors.sidebarAccent
                                        : const Color(0xFFB7C5D8),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                                  ),
                                  icon: Icon(item.icon, size: 21),
                                ),
                              ),
                            ),
                        ],
                      )
                    : ListView(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        children: [
                          if (policy?.allowsLocation('/home') ?? false)
                            _SidebarItem(
                              destination: AppShell.destinations[0],
                              selected: widget.selected == 0,
                              onTap: () => widget.onSelect('/home'),
                            ),
                          if (['/business-center/clients','/business-center/crm','/business-center/sales','/business-center/contracts','/finance-center/invoices'].any(canOpen)) _SidebarGroup(title: 'مركز الأعمال', icon: Icons.handshake_outlined, children: [
                            if (canOpen('/business-center/clients')) _SidebarUtility(icon: Icons.people_alt_outlined, label: 'العملاء', onTap: () => widget.onSelect('/business-center/clients')),
                            if (canOpen('/business-center/crm')) _SidebarUtility(icon: Icons.hub_outlined, label: 'CRM والمتابعات', onTap: () => widget.onSelect('/business-center/crm')),
                            if (canOpen('/business-center/sales')) _SidebarUtility(icon: Icons.point_of_sale_outlined, label: 'المبيعات والعروض', onTap: () => widget.onSelect('/business-center/sales')),
                            if (canOpen('/business-center/contracts')) _SidebarUtility(icon: Icons.description_outlined, label: 'العقود', onTap: () => widget.onSelect('/business-center/contracts')),
                          ]),
                          if (['/operations-center/tasks','/operations-center/calendar','/operations-center/projects'].any(canOpen)) _SidebarGroup(title: 'مركز التشغيل', icon: Icons.work_outline_rounded, children: [
                            if (canOpen('/operations-center/tasks')) _SidebarUtility(icon: Icons.task_alt_outlined, label: 'المهام', onTap: () => widget.onSelect('/operations-center/tasks')),
                            if (canOpen('/operations-center/calendar')) _SidebarUtility(icon: Icons.calendar_month_outlined, label: 'التقويم الموحد', onTap: () => widget.onSelect('/operations-center/calendar')),
                            if (canOpen('/operations-center/projects')) _SidebarUtility(icon: Icons.account_tree_outlined, label: 'المشروعات', onTap: () => widget.onSelect('/operations-center/projects')),
                          ]),
                          if (['/people-center/chat','/people-center/targets','/people-center/attendance','/people-center/users'].any(canOpen)) _SidebarGroup(title: 'مركز الفريق', icon: Icons.groups_2_outlined, children: [
                            if (canOpen('/people-center/chat')) _SidebarUtility(icon: Icons.forum_outlined, label: 'مركز المحادثات', onTap: () => widget.onSelect('/people-center/chat')),
                            if (canOpen('/people-center/targets')) _SidebarUtility(icon: Icons.track_changes_outlined, label: 'الأهداف والأداء', onTap: () => widget.onSelect('/people-center/targets')),
                            if (canOpen('/people-center/attendance')) _SidebarUtility(icon: Icons.access_time_rounded, label: 'الحضور والانصراف', onTap: () => widget.onSelect('/people-center/attendance')),
                            if (canOpen('/people-center/attendance/shifts')) _SidebarUtility(icon: Icons.calendar_month_outlined, label: 'الشيفتات وجداول الدوام', onTap: () => widget.onSelect('/people-center/attendance/shifts')),
                            if (canOpen('/people-center/users')) _SidebarUtility(icon: Icons.manage_accounts_outlined, label: 'المستخدمون', onTap: () => widget.onSelect('/people-center/users')),
                          ]),
                          if (canOpen('/social')) _SidebarGroup(title: 'مركز السوشيال', icon: Icons.campaign_outlined, children: [
                            _SidebarUtility(icon: Icons.campaign_outlined, label: 'مركز السوشيال', onTap: () => widget.onSelect('/social')),
                          ]),
                          if (['/ai-center','/ai-center/assistant','/ai-center/agents','/ai-center/automation','/ai-center/knowledge','/ai-center/integrations'].any(canOpen)) _SidebarGroup(title: 'AI Center', icon: Icons.auto_awesome_outlined, children: [
                            if (canOpen('/ai-center')) _SidebarUtility(icon: Icons.dashboard_outlined, label: 'نظرة عامة', onTap: () => widget.onSelect('/ai-center')),
                            if (canOpen('/ai-center/assistant')) _SidebarUtility(icon: Icons.auto_awesome_outlined, label: 'المساعد الذكي', onTap: () => widget.onSelect('/ai-center/assistant')),
                            if (canOpen('/ai-center/agents')) _SidebarUtility(icon: Icons.smart_toy_outlined, label: 'الوكلاء وعمليات التشغيل', onTap: () => widget.onSelect('/ai-center/agents')),
                            if (canOpen('/ai-center/automation')) _SidebarUtility(icon: Icons.bolt_outlined, label: 'الأتمتة', onTap: () => widget.onSelect('/ai-center/automation')),
                            if (canOpen('/ai-center/knowledge')) _SidebarUtility(icon: Icons.menu_book_outlined, label: 'قاعدة المعرفة', onTap: () => widget.onSelect('/ai-center/knowledge')),
                            if (canOpen('/ai-center/integrations')) _SidebarUtility(icon: Icons.integration_instructions_outlined, label: 'التكاملات', onTap: () => widget.onSelect('/ai-center/integrations')),
                          ]),
                          if (['/finance-center','/finance-center/invoices'].any(canOpen)) _SidebarGroup(title: 'المركز المالي', icon: Icons.account_balance_wallet_outlined, children: [
                            if (canOpen('/finance-center')) _SidebarUtility(icon: Icons.dashboard_outlined, label: 'نظرة عامة', onTap: () => widget.onSelect('/finance-center')),
                            if (canOpen('/finance-center/invoices')) _SidebarUtility(icon: Icons.receipt_long_outlined, label: 'الفواتير والتحصيل', onTap: () => widget.onSelect('/finance-center/invoices')),
                          ]),
                          if (['/control-center','/control-center/reports','/control-center/approvals','/control-center/infrastructure','/control-center/audit','/control-center/settings','/control-center/settings/excel-training'].any(canOpen)) _SidebarGroup(title: 'مركز التحكم', icon: Icons.admin_panel_settings_outlined, children: [
                            if (canOpen('/control-center')) _SidebarUtility(icon: Icons.dashboard_outlined, label: 'نظرة عامة', onTap: () => widget.onSelect('/control-center')),
                            if (canOpen('/control-center/approvals')) _SidebarUtility(icon: Icons.fact_check_outlined, label: 'الموافقات', onTap: () => widget.onSelect('/control-center/approvals')),
                            if (canOpen('/control-center/reports')) _SidebarUtility(icon: Icons.assessment_outlined, label: 'التقارير والتحليلات', onTap: () => widget.onSelect('/control-center/reports')),
                            if (canOpen('/control-center/infrastructure')) _SidebarUtility(icon: Icons.monitor_heart_outlined, label: 'مراقبة البنية التحتية', onTap: () => widget.onSelect('/control-center/infrastructure')),
                            if (canOpen('/control-center/audit')) _SidebarUtility(icon: Icons.security_outlined, label: 'سجل المراجعة', onTap: () => widget.onSelect('/control-center/audit')),
                            if (canOpen('/control-center/settings')) _SidebarUtility(icon: Icons.settings_outlined, label: 'الإعدادات', onTap: () => widget.onSelect('/control-center/settings')),
                            if (canOpen('/control-center/settings/excel-training')) _SidebarUtility(icon: Icons.upload_file_outlined, label: 'استيراد العملاء Excel', onTap: () => widget.onSelect('/control-center/settings/excel-training')),
                          ]),
                          if (canOpen('/notifications') || canOpen('/profile')) _SidebarGroup(title: 'الحساب', icon: Icons.person_outline_rounded, children: [
                            if (canOpen('/notifications')) _SidebarUtility(icon: Icons.notifications_none_rounded, label: 'الإشعارات', onTap: () => widget.onSelect('/notifications')),
                            if (canOpen('/profile')) _SidebarUtility(icon: Icons.person_outline_rounded, label: 'الملف الشخصي', onTap: () => widget.onSelect('/profile')),
                          ]),
                        ],
                      ),
              ),
              if (!_collapsed)
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                        colors: [theme.colorScheme.primary.withOpacity(.12), theme.colorScheme.primary.withOpacity(.035)],
                      ),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: theme.colorScheme.primary.withOpacity(.12)),
                    ),
                    child: Row(children: [
                      const Icon(Icons.shield_outlined, color: Color(0xFF2563EB)),
                      const SizedBox(width: 9),
                      Expanded(child: Text(_localizedMenuText('مساحة عمل CODEX الآمنة', Localizations.localeOf(context).languageCode), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800))),
                    ]),
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Tooltip(message: _localizedMenuText('مساحة عمل CODEX الآمنة', Localizations.localeOf(context).languageCode), child: Icon(Icons.shield_outlined, color: Color(0xFF2563EB))),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SidebarItem extends StatelessWidget {
  const _SidebarItem({required this.destination, required this.selected, required this.onTap});
  final _ShellDestination destination;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Padding(padding: const EdgeInsets.only(bottom: 4), child: AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      decoration: BoxDecoration(color: selected ? primary.withOpacity(.10) : Colors.transparent, borderRadius: BorderRadius.circular(12)),
      child: Material(color: Colors.transparent, child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12), child: Row(children: [
          Icon(selected ? destination.selectedIcon : destination.icon, size: 20, color: selected ? primary : Theme.of(context).colorScheme.onSurfaceVariant),
          const SizedBox(width: 12),
          Expanded(child: Text(_localizedMenuText(destination.label, Localizations.localeOf(context).languageCode), style: TextStyle(fontSize: 13, fontWeight: selected ? FontWeight.w800 : FontWeight.w600, color: selected ? primary : null))),
          if (selected) Container(width: 6, height: 6, decoration: BoxDecoration(color: primary, shape: BoxShape.circle)),
        ])),
      )),
    ));
  }
}

class _SidebarGroup extends ConsumerWidget {
  const _SidebarGroup({required this.title, required this.icon, required this.children});
  final String title;
  final IconData icon;
  final List<Widget> children;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final policy = ref.watch(accessPolicyProvider).valueOrNull;
    final visibleChildren = children.where((child) {
      if (child is _SidebarUtility) {
        return policy?.allowsLocation(_menuRoute(child.label)) ?? false;
      }
      return true;
    }).toList();
    if (visibleChildren.isEmpty) return const SizedBox.shrink();
    final currentLocation = GoRouterState.of(context).matchedLocation;
    final hasActiveChild = visibleChildren.any((child) {
      if (child is! _SidebarUtility) return false;
      final route = _menuRoute(child.label);
      return currentLocation == route || currentLocation.startsWith('$route/');
    });
    return Material(
      color: Colors.transparent,
      child: Theme(
        data: Theme.of(context).copyWith(
          dividerColor: Colors.transparent,
          splashColor: Theme.of(context).colorScheme.primary.withOpacity(.06),
        ),
        child: ExpansionTile(
          key: ValueKey('${title}_${hasActiveChild}'),
          initiallyExpanded: hasActiveChild,
          leading: Icon(icon, size: 19),
          title: Text(_localizedMenuText(title, Localizations.localeOf(context).languageCode), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
          tilePadding: const EdgeInsets.symmetric(horizontal: 8),
          childrenPadding: const EdgeInsets.only(right: 12),
          children: visibleChildren,
        ),
      ),
    );
  }
}

class _SidebarUtility extends ConsumerWidget {
  const _SidebarUtility({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final route = _menuRoute(label);
    final allowed = ref.watch(accessPolicyProvider).maybeWhen(
      data: (policy) => policy.allowsLocation(route),
      orElse: () => false,
    );
    if (!allowed) return const SizedBox.shrink();
    final currentLocation = GoRouterState.of(context).matchedLocation;
    final selected = currentLocation == route || currentLocation.startsWith('$route/');
    return Material(
      color: Colors.transparent,
      child: ListTile(
        dense: true,
        minLeadingWidth: 22,
        selected: selected,
        selectedColor: CodexColors.sidebarAccent,
        selectedTileColor: CodexColors.sidebarSelected,
        leading: Icon(icon, size: 18),
        title: Text(_localizedMenuText(label, Localizations.localeOf(context).languageCode), style: TextStyle(fontSize: 12, fontWeight: selected ? FontWeight.w800 : FontWeight.w600)),
        onTap: onTap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }
}

String _localizedMenuText(String label, String languageCode) {
  if (languageCode == 'ar') return label;
  return switch (label) {
    'مساحة العمل' => 'Workspace',
    'ابحث عن أي قسم متاح لحسابك' => 'Find a section available to your account',
    'ابحث عن صفحة أو قسم...' => 'Search for a page or section...',
    'تعذر البحث في السجلات الآن. تحقق من الاتصال والصلاحيات ثم حاول مرة أخرى.' => 'Records could not be searched. Check your connection and permissions, then try again.',
    'لا توجد نتائج مطابقة.' => 'No matching results.',
    'عميل بدون اسم' => 'Unnamed client',
    'مهمة بدون عنوان' => 'Untitled task',
    'فرصة بيع' => 'Sales opportunity',
    'عرض سعر' => 'Quotation',
    'عقد بدون عنوان' => 'Untitled contract',
    'فاتورة' => 'Invoice',
    'مشروع بدون اسم' => 'Unnamed project',
    'فرصة في مسار المبيعات' => 'Opportunity in the sales pipeline',
    'جارٍ تحميل صلاحيات الحساب وتجهيز مساحة العمل…' => 'Loading account permissions and preparing your workspace…',
    'تعذر تحميل مساحة العمل' => 'Could not load workspace',
    'الاتصال بالخادم ضعيف أو غير متاح. أعد المحاولة عند استقرار الإنترنت.' => 'The server connection is unavailable or unstable. Try again when your connection is restored.',
    'المزيد' => 'More',
    'نظام إدارة الأعمال' => 'Business management system',
    'طي القائمة الجانبية' => 'Collapse sidebar',
    'توسيع القائمة الجانبية' => 'Expand sidebar',
    'مساحة عمل CODEX الآمنة' => 'Secure CODEX workspace',
    'الموظفون والصلاحيات' => 'Employees & permissions',
    'التكاملات' => 'Integrations',
    'مركز السوشيال' => 'Social hub',
    'إدارة CODEX / ERP' => 'CODEX / ERP management',
    'الرئيسية' => 'Home',
    'الأعمال' => 'Business',
    'التشغيل' => 'Operations',
    'السوشيال' => 'Social',
    'الفريق' => 'Team',
    'التحكم' => 'Control',
    'AI Center' => 'AI Center',
    'المالية' => 'Finance',
    'المركز المالي' => 'Finance center',
    'لوحة مركز الأعمال' => 'Business overview',
    'لوحة مركز التشغيل' => 'Operations overview',
    'لوحة مركز الفريق' => 'Team overview',
    'لوحة مركز التحكم' => 'Control overview',
    'لوحة AI Center' => 'AI Center overview',
    'المساعد الذكي' => 'AI Assistant',
    'AI Agents & Runs' => 'AI Agents & Runs',
    'أتمتة AI' => 'AI Automation',
    'معرفة AI' => 'AI Knowledge',
    'تكاملات AI' => 'AI Integrations',
    'لوحة المركز المالي' => 'Finance overview',
    'فواتير المركز المالي' => 'Finance invoices',
    'تقارير المركز المالي' => 'Finance reports',
    'مركز الأعمال' => 'Business center',
    'مركز التشغيل' => 'Operations center',
    'مركز الفريق' => 'Team center',
    'مركز التحكم' => 'Control center',
    'العملاء' => 'Clients',
    'CRM والمتابعات' => 'CRM & follow-ups',
    'المبيعات وعروض الأسعار' || 'المبيعات والعروض' => 'Sales & quotations',
    'العقود' => 'Contracts',
    'فواتير العملاء' || 'الفواتير' => 'Client invoices',
    'المهام' => 'Tasks',
    'التقويم الموحد' => 'Unified calendar',
    'المشروعات' => 'Projects',
    'قاعدة المعرفة' => 'Knowledge base',
    'الأتمتة' => 'Automation',
    'مركز المحادثات' => 'Chat center',
    'الأهداف والأداء' => 'Goals & performance',
    'الحضور والانصراف' => 'Attendance',
    'الشيفتات وجداول الدوام' => 'Shifts & schedules',
    'إدارة المستخدمين' || 'المستخدمون' => 'User management',
    'المالية والتشغيل' || 'إدارة CODEX / ERP' => 'Finance & operations',
    'التقارير والتحليلات' => 'Reports & analytics',
    'مركز الموافقات' => 'Approvals center',
    'الإشعارات' => 'Notifications',
    'مساعد CODEX' => 'CODEX assistant',
    'تكاملات API' => 'API integrations',
    'مراقبة البنية التحتية' => 'Infrastructure monitoring',
    'سجل المراجعة' => 'Audit log',
    'الملف الشخصي' => 'Profile',
    'الإعدادات' => 'Settings',
    'استيراد العملاء Excel' => 'Excel client import',
    'لوحة الأوامر' => 'Command Palette',
    'إجراءات سريعة' => 'Quick actions',
    'فتح العملاء' => 'Open clients',
    'فتح المبيعات' => 'Open sales',
    'فتح المشروعات' => 'Open projects',
    'فتح المهام' => 'Open tasks',
    'فتح الفواتير' => 'Open invoices',
    'بحث في صفحات النظام' || 'بحث في الصفحات' => 'Search pages',
    'أصوات الواجهة' => 'Interface sounds',
    'منصة إدارة الأعمال' => 'Business management platform',
    'CRM والمتابعات' => 'CRM & follow-ups',
    'المبيعات وعروض الأسعار' => 'Sales & quotations',
    'العقود' => 'Contracts',
    'المالية والتشغيل' => 'Finance & operations',
    'التقارير والتحليلات' => 'Reports & analytics',
    'مراقبة البنية التحتية' => 'Infrastructure monitoring',
    'سجل المراجعة' => 'Audit log',
    'التكاملات' => 'Integrations',
    'الأتمتة' => 'Automation',
    'قاعدة المعرفة' => 'Knowledge base',
    'مركز المحادثات' => 'Chat center',
    'إدارة CODEX / ERP' => 'CODEX / ERP management',
    _ => label,
  };
}

String _menuRoute(String label) => switch (label) {
  'لوحة مركز الأعمال' => '/business-center',
  'لوحة مركز التشغيل' => '/operations-center',
  'لوحة مركز الفريق' => '/people-center',
  'لوحة مركز التحكم' => '/control-center',
  'لوحة AI Center' => '/ai-center',
  'المساعد الذكي' => '/ai-center/assistant',
  'AI Agents & Runs' => '/ai-center/agents',
  'أتمتة AI' => '/ai-center/automation',
  'معرفة AI' => '/ai-center/knowledge',
  'تكاملات AI' => '/ai-center/integrations',
  'لوحة المركز المالي' => '/finance-center',
  'المالية' => '/finance-center',
  'فواتير المركز المالي' => '/finance-center/invoices',
  'تقارير المركز المالي' => '/finance-center/reports',
  'العملاء' => '/business-center/clients',
  'CRM والمتابعات' => '/business-center/crm',
  'المبيعات وعروض الأسعار' || 'المبيعات والعروض' => '/business-center/sales',
  'العقود' => '/business-center/contracts',
  'فواتير العملاء' || 'الفواتير' => '/finance-center/invoices',
  'المهام' => '/operations-center/tasks',
  'المشروعات' => '/operations-center/projects',
  'قاعدة المعرفة' => '/ai-center/knowledge',
  'الأتمتة' => '/ai-center/automation',
  'مركز المحادثات' => '/people-center/chat',
  'الأهداف والأداء' => '/people-center/targets',
  'الحضور والانصراف' => '/people-center/attendance',
  'الشيفتات وجداول الدوام' => '/people-center/attendance/shifts',
  'إدارة المستخدمين' || 'المستخدمون' => '/people-center/users',
  'إدارة CODEX / ERP' || 'المالية والتشغيل' => '/finance-center',
  'التقارير والتحليلات' => '/control-center/reports',
  'مركز الموافقات' => '/control-center/approvals',
  'الإشعارات' => '/notifications',
  'مساعد CODEX' => '/ai-center/assistant',
  'تكاملات API' => '/ai-center/integrations',
  'مراقبة البنية التحتية' => '/control-center/infrastructure',
  'سجل المراجعة' => '/control-center/audit',
  'الملف الشخصي' => '/profile',
  'الإعدادات' => '/control-center/settings',
  'استيراد العملاء Excel' => '/control-center/settings/excel-training',
  'مركز السوشيال' => '/social',
  _ => '/__unknown__',
};

class _MoreGroup extends ConsumerWidget {
  const _MoreGroup({required this.title, required this.icon, required this.children, this.expanded = false});
  final String title;
  final IconData icon;
  final List<Widget> children;
  final bool expanded;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final policy = ref.watch(accessPolicyProvider).valueOrNull;
    final visibleChildren = children.where((child) {
      if (child is _MoreItem) {
        return policy?.allowsLocation(_menuRoute(child.title)) ?? false;
      }
      return true;
    }).toList();
    if (visibleChildren.isEmpty) return const SizedBox.shrink();
    return ExpansionTile(
      initiallyExpanded: expanded,
      leading: Icon(icon),
      title: Text(_localizedMenuText(title, Localizations.localeOf(context).languageCode), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
      children: visibleChildren,
    );
  }
}

class _MoreItem extends ConsumerWidget {
  const _MoreItem({required this.icon, required this.title, required this.selected, required this.onTap});
  final IconData icon;
  final String title;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final route = _menuRoute(title);
    final allowed = ref.watch(accessPolicyProvider).maybeWhen(
      data: (policy) => policy.allowsLocation(route),
      orElse: () => false,
    );
    if (!allowed) return const SizedBox.shrink();
    return ListTile(
    dense: true,
    selected: selected,
    leading: Icon(icon, size: 20),
    title: Text(_localizedMenuText(title, Localizations.localeOf(context).languageCode), style: const TextStyle(fontSize: 13)),
    trailing: const Icon(Icons.chevron_left),
    onTap: onTap,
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

class _CodexUiEffects {
  static bool soundEnabled = false;
  static void tap() {
    if (soundEnabled) SystemSound.play(SystemSoundType.click);
  }
}
