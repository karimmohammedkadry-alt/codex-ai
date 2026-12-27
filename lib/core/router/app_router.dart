import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../app/app_shell.dart';
import '../../features/auth/presentation/login_page.dart';
import '../../features/home/presentation/employee_workspace_page.dart';
import '../../features/clients/presentation/clients_page.dart';
import '../../features/clients/presentation/client_details_page.dart';
import '../../features/clients/presentation/client_form_page.dart';
import '../../features/clients/domain/client.dart';
import '../../features/tasks/presentation/tasks_page.dart';
import '../../features/calendar/presentation/calendar_page.dart';
import '../../features/notifications/presentation/notifications_page.dart';
import '../../features/reports/presentation/reports_page.dart';
import '../../features/settings/presentation/settings_page.dart';
import '../../features/settings/presentation/system_logs_page.dart';
import '../../features/settings/presentation/excel_import_training_page.dart';
import '../../features/profile/presentation/profile_page.dart';
import '../../features/crm/presentation/crm_page.dart';
import '../../features/users/presentation/users_page.dart';
import '../../features/chat/presentation/chat_page.dart';
import '../../features/erp/presentation/erp_page.dart';
import '../../features/social/presentation/social_hub_page.dart';
import '../../features/social/presentation/social_account_dashboard_page.dart';
import '../../features/attendance/presentation/attendance_page.dart';
import '../../features/attendance/presentation/attendance_shifts_page.dart';
import '../../features/contracts/presentation/client_contracts_page.dart';
import '../../features/projects/presentation/projects_page.dart';
import '../../features/projects/presentation/project_lifecycle_page.dart';
import '../../features/knowledge/presentation/knowledge_base_page.dart';
import '../../features/sales/presentation/sales_pipeline_page.dart';
import '../../features/targets/presentation/employee_targets_page.dart';
import '../../features/audit/presentation/audit_logs_page.dart';
import '../../features/automation/presentation/automation_page.dart';
import '../../features/approvals/presentation/approval_inbox_page.dart';
import '../../features/ai/presentation/ai_assistant_page.dart';
import '../../features/ai/presentation/ai_agents_page.dart';
import '../../features/integrations/presentation/integrations_page.dart';
import '../../features/infrastructure/presentation/infrastructure_page.dart';
import '../../features/invoices/presentation/client_invoices_page.dart';
import '../../features/hubs/presentation/hub_overview_page.dart';
import '../logging/app_logger.dart';
import '../providers/core_providers.dart';
import '../session/session_refresh_listenable.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  final client = ref.watch(supabaseClientProvider);
  final sessionRepository = client == null ? null : ref.watch(sessionRepositoryProvider);
  final accessControl = client == null ? null : ref.watch(accessControlServiceProvider);
  final refreshListenable = sessionRepository == null ? null : SessionRefreshListenable(sessionRepository.watchAuth());
  if (refreshListenable != null) ref.onDispose(refreshListenable.dispose);
  final router = GoRouter(
    initialLocation: '/', refreshListenable: refreshListenable,
    redirect: (context, state) async {
      final location = state.matchedLocation;
      final signedIn = sessionRepository?.currentUser != null;
      final goingToLogin = location == '/login';
      if (location == '/') return signedIn ? '/home' : '/login';
      if (sessionRepository == null) return goingToLogin ? null : '/login';
      if (!signedIn && !goingToLogin) return '/login';
      if (signedIn && goingToLogin) return '/home';
      if (signedIn && accessControl != null &&
          location != '/access-denied' && location != '/access-unavailable') {
        try {
          final policy = await accessControl.currentPolicy().timeout(const Duration(seconds: 8));
          if (!policy.allowsLocation(state.matchedLocation)) {
            return policy.firstAllowedLocation(excluding: state.matchedLocation) ??
                '/access-denied';
          }
        } catch (error, stackTrace) {
          AppLogger.error('Route access policy check failed', error, stackTrace);
          if (state.matchedLocation != '/access-denied' &&
              state.matchedLocation != '/access-unavailable') {
            return '/access-unavailable?returnTo=${Uri.encodeComponent(state.uri.toString())}';
          }
        }
      }
      return null;
    },
    routes: [
      GoRoute(path: '/login', name: 'login', builder: (context, state) => const LoginPage()),
      GoRoute(
        path: '/access-unavailable',
        name: 'access-unavailable',
        builder: (context, state) => _AccessUnavailablePage(
          returnTo: state.uri.queryParameters['returnTo'] ?? '/home',
        ),
      ),
      GoRoute(
        path: '/access-denied',
        name: 'access-denied',
        builder: (context, state) => Scaffold(
          appBar: AppBar(title: const Text('صلاحية الوصول')),
          body: const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'ليس لديك صلاحية لفتح هذه الصفحة. تواصل مع مسؤول النظام إذا كنت تحتاج إلى الوصول.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      ),
      ShellRoute(builder: (context, state, child) => AppShell(child: child), routes: [
        GoRoute(path: '/home', name: 'home', builder: (context, state) => const RoleBasedHomePage()),
        GoRoute(path: '/business-center', name: 'business-center', builder: (context, state) => const HubOverviewPage(hub: CodexHub.business), routes: [
          GoRoute(path: 'clients', builder: (context, state) => const ClientsPage(), routes: [
            GoRoute(path: 'new', builder: (context, state) => const ClientFormPage()),
            GoRoute(path: ':clientId/edit', builder: (context, state) { final extra = state.extra; return extra is Client ? ClientFormPage(client: extra) : ClientEditLoader(clientId: state.pathParameters['clientId']!); }),
            GoRoute(path: ':clientId', builder: (context, state) => ClientDetailsPage(clientId: state.pathParameters['clientId']!)),
          ]),
          GoRoute(path: 'crm', builder: (context, state) => const CrmPage()),
          GoRoute(path: 'sales', builder: (context, state) => const SalesPipelinePage()),
          GoRoute(path: 'contracts', builder: (context, state) => const ClientContractsPage()),
          GoRoute(path: 'invoices', redirect: (context, state) => '/finance-center/invoices'),
        ]),
        GoRoute(path: '/operations-center', name: 'operations-center', builder: (context, state) => const HubOverviewPage(hub: CodexHub.operations), routes: [
          GoRoute(path: 'projects', builder: (context, state) => const ProjectsPage(), routes: [GoRoute(path: ':projectId/lifecycle', builder: (context, state) => ProjectLifecyclePage(projectId: state.pathParameters['projectId']!))]),
          GoRoute(path: 'tasks', builder: (context, state) => TasksPage(initialTaskId: state.uri.queryParameters['taskId'])),
          GoRoute(path: 'calendar', builder: (context, state) => const CalendarPage()),
          GoRoute(path: 'knowledge', redirect: (context, state) => '/ai-center/knowledge'),
          GoRoute(path: 'automation', redirect: (context, state) => '/ai-center/automation'),
        ]),
        GoRoute(path: '/people-center', name: 'people-center', builder: (context, state) => const HubOverviewPage(hub: CodexHub.people), routes: [
          GoRoute(path: 'users', builder: (context, state) => const UsersPage()),
          GoRoute(path: 'chat', builder: (context, state) => const ChatPage()),
          GoRoute(path: 'attendance', builder: (context, state) => const AttendancePage(), routes: [GoRoute(path: 'shifts', builder: (context, state) => const AttendanceShiftsPage())]),
          GoRoute(path: 'targets', builder: (context, state) => const EmployeeTargetsPage()),
        ]),
        GoRoute(path: '/finance-center', name: 'finance-center', builder: (context, state) => const ErpPage(), routes: [
          GoRoute(path: 'invoices', builder: (context, state) => const ClientInvoicesPage()),
          GoRoute(path: 'reports', redirect: (context, state) => '/control-center/reports'),
        ]),
        GoRoute(path: '/ai-center', name: 'ai-center', builder: (context, state) => const HubOverviewPage(hub: CodexHub.ai), routes: [
          GoRoute(path: 'assistant', builder: (context, state) => const AiAssistantPage()),
          GoRoute(path: 'agents', builder: (context, state) => const AiAgentsPage()),
          GoRoute(path: 'automation', builder: (context, state) => const AutomationPage()),
          GoRoute(path: 'knowledge', builder: (context, state) => const KnowledgeBasePage()),
          GoRoute(path: 'integrations', builder: (context, state) => const IntegrationsPage()),
        ]),
        GoRoute(path: '/control-center', name: 'control-center', builder: (context, state) => const HubOverviewPage(hub: CodexHub.control), routes: [
          GoRoute(path: 'infrastructure', builder: (context, state) => const InfrastructurePage()),
          GoRoute(path: 'reports', builder: (context, state) => const ReportsPage()),
          GoRoute(path: 'approvals', builder: (context, state) => const ApprovalInboxPage()),
          GoRoute(path: 'audit', builder: (context, state) => const AuditLogsPage()),
          GoRoute(path: 'settings', builder: (context, state) => const SettingsPage(), routes: [
            GoRoute(path: 'system-logs', builder: (context, state) => const SystemLogsPage()),
            GoRoute(path: 'excel-training', builder: (context, state) => const ExcelImportTrainingPage()),
          ]),
        ]),
        GoRoute(path: '/clients', name: 'clients', redirect: (context, state) => '/business-center/clients'),
        GoRoute(path: '/clients/new', name: 'client-new', redirect: (context, state) => '/business-center/clients/new'),
        GoRoute(path: '/clients/:clientId/edit', name: 'client-edit', redirect: (context, state) => '/business-center/clients/${state.pathParameters['clientId']}/edit'),
        GoRoute(path: '/clients/:clientId', name: 'client-details', redirect: (context, state) => '/business-center/clients/${state.pathParameters['clientId']}'),
        GoRoute(path: '/crm', name: 'crm', redirect: (context, state) => '/business-center/crm'),
        GoRoute(path: '/tasks', name: 'tasks', redirect: (context, state) => Uri(path: '/operations-center/tasks', queryParameters: state.uri.queryParameters.isEmpty ? null : state.uri.queryParameters).toString()),
        GoRoute(path: '/calendar', name: 'calendar', redirect: (context, state) => '/operations-center/calendar'),
        GoRoute(path: '/chat', name: 'chat', redirect: (context, state) => '/people-center/chat'),
        GoRoute(path: '/social', name: 'social', builder: (context, state) => const SocialHubPage()),
        GoRoute(path: '/social/accounts/:accountId', name: 'social-account-dashboard', builder: (context, state) => SocialAccountDashboardPage(accountId: state.pathParameters['accountId']!)),
        GoRoute(path: '/attendance', name: 'attendance', redirect: (context, state) => '/people-center/attendance'),
        GoRoute(path: '/attendance/shifts', name: 'attendance-shifts', redirect: (context, state) => '/people-center/attendance/shifts'),
        GoRoute(path: '/contracts', name: 'contracts', redirect: (context, state) => '/business-center/contracts'),
        GoRoute(path: '/projects', name: 'projects', redirect: (context, state) => '/operations-center/projects'),
        GoRoute(path: '/knowledge', name: 'knowledge', redirect: (context, state) => '/ai-center/knowledge'),
        GoRoute(path: '/sales', name: 'sales', redirect: (context, state) => '/business-center/sales'),
        GoRoute(path: '/targets', name: 'targets', redirect: (context, state) => '/people-center/targets'),
        GoRoute(path: '/audit', name: 'audit', redirect: (context, state) => '/control-center/audit'),
        GoRoute(path: '/approvals', name: 'approvals', redirect: (context, state) => '/control-center/approvals'),
        GoRoute(path: '/automation', name: 'automation', redirect: (context, state) => '/ai-center/automation'),
        GoRoute(path: '/ai', name: 'ai', redirect: (context, state) => '/ai-center/assistant'),
        GoRoute(path: '/integrations', name: 'integrations', redirect: (context, state) => '/ai-center/integrations'),
        GoRoute(path: '/infrastructure', name: 'infrastructure', redirect: (context, state) => '/control-center/infrastructure'),
        GoRoute(path: '/invoices', name: 'invoices', redirect: (context, state) => '/finance-center/invoices'),
        GoRoute(path: '/projects/:projectId/lifecycle', name: 'project-lifecycle', redirect: (context, state) => '/operations-center/projects/${state.pathParameters['projectId']}/lifecycle'),
        GoRoute(path: '/erp', name: 'erp', redirect: (context, state) => '/finance-center'),
        GoRoute(path: '/notifications', name: 'notifications', builder: (context, state) => const NotificationsPage()),
        GoRoute(path: '/reports', name: 'reports', redirect: (context, state) => '/control-center/reports'),
        GoRoute(path: '/settings/excel-training', name: 'excel-import-training', redirect: (context, state) => '/control-center/settings/excel-training'),
        GoRoute(path: '/settings/system-logs', name: 'system-logs', redirect: (context, state) => '/control-center/settings/system-logs'),
        GoRoute(path: '/settings', name: 'settings', redirect: (context, state) => '/control-center/settings'),
        GoRoute(path: '/profile', name: 'profile', builder: (context, state) => const ProfilePage()),
        GoRoute(
          path: '/users',
          name: 'users',
          pageBuilder: (context, state) => CustomTransitionPage<void>(
            key: state.pageKey,
            child: const UsersPage(),
            transitionDuration: const Duration(milliseconds: 420),
            reverseTransitionDuration: const Duration(milliseconds: 300),
            transitionsBuilder: (context, animation, secondaryAnimation, child) {
              final motion = CurvedAnimation(
                parent: animation,
                curve: Curves.easeOutCubic,
                reverseCurve: Curves.easeInCubic,
              );
              return FadeTransition(
                opacity: motion,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, .035),
                    end: Offset.zero,
                  ).animate(motion),
                  child: ScaleTransition(
                    scale: Tween<double>(begin: .985, end: 1).animate(motion),
                    child: child,
                  ),
                ),
              );
            },
          ),
        ),
      ]),
      GoRoute(path: '/', builder: (context, state) => const LoginPage()),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

class _AccessUnavailablePage extends StatelessWidget {
  const _AccessUnavailablePage({required this.returnTo});

  final String returnTo;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('تعذر التحقق من الصلاحيات')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.cloud_off_outlined, size: 46),
                const SizedBox(height: 16),
                const Text(
                  'مش قادرين نتحقق من صلاحيات حسابك بسبب مشكلة اتصال مؤقتة. ده مش معناه إن وصولك مرفوض.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: () => context.go(returnTo),
                  icon: const Icon(Icons.refresh),
                  label: const Text('إعادة المحاولة'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
