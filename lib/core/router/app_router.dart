import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../app/app_shell.dart';
import '../../features/auth/presentation/login_page.dart';
import '../../features/home/presentation/home_page.dart';
import '../../features/clients/presentation/clients_page.dart';
import '../../features/clients/presentation/client_details_page.dart';
import '../../features/clients/presentation/client_form_page.dart';
import '../../features/clients/domain/client.dart';
import '../../features/tasks/presentation/tasks_page.dart';
import '../../features/notifications/presentation/notifications_page.dart';
import '../../features/reports/presentation/reports_page.dart';
import '../../features/settings/presentation/settings_page.dart';
import '../../features/profile/presentation/profile_page.dart';
import '../../features/crm/presentation/crm_page.dart';
import '../../features/crm/presentation/crm_pipeline_page.dart';
import '../../features/crm/presentation/crm_activity_form_page.dart';
import '../../features/tasks/presentation/task_form_page.dart';
import '../../features/projects/presentation/projects_unavailable_page.dart';
import '../../features/users/presentation/users_page.dart';
import '../../features/workspaces/presentation/module_workspace_page.dart';
import '../providers/core_providers.dart';
import '../security/access_policy.dart';
import '../session/session_refresh_listenable.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  final client = ref.watch(supabaseClientProvider);
  final sessionRepository = client == null ? null : ref.watch(sessionRepositoryProvider);
  final accessControl = client == null ? null : ref.watch(accessControlServiceProvider);
  final refreshListenable = sessionRepository == null ? null : SessionRefreshListenable(sessionRepository.watchAuth());
  if (refreshListenable != null) ref.onDispose(refreshListenable.dispose);
  final router = GoRouter(
    initialLocation: '/login', refreshListenable: refreshListenable,
    redirect: (context, state) async {
      if (sessionRepository == null) return state.matchedLocation == '/login' ? null : '/login';
      final signedIn = sessionRepository.currentUser != null;
      final goingToLogin = state.matchedLocation == '/login';
      if (!signedIn && !goingToLogin) return '/login';
      if (signedIn && goingToLogin) return '/home';
      if (state.matchedLocation == '/') return signedIn ? '/home' : '/login';
      if (signedIn && accessControl != null) {
        try {
          final policy = await accessControl.currentPolicy();
          if (state.matchedLocation == '/crm/new' && !policy.allows(CodexPermission.manageCrm)) return '/home';
          if (state.matchedLocation == '/tasks/new' && !policy.allows(CodexPermission.manageTasks)) return '/home';
          if (!policy.allowsLocation(state.matchedLocation)) return '/home';
        }
        catch (_) { if (state.matchedLocation != '/home') return '/home'; }
      }
      return null;
    },
    routes: [
      GoRoute(path: '/login', name: 'login', builder: (context, state) => const LoginPage()),
      ShellRoute(builder: (context, state, child) => AppShell(child: child), routes: [
        GoRoute(path: '/home', name: 'home', builder: (context, state) => const HomePage()),
        GoRoute(path: '/clients', name: 'clients', builder: (context, state) => const ClientsPage()),
        GoRoute(path: '/clients/new', name: 'client-new', builder: (context, state) => const ClientFormPage()),
        GoRoute(path: '/clients/:clientId/edit', name: 'client-edit', builder: (context, state) => ClientFormPage(client: state.extra is Client ? state.extra as Client : null, isEditRoute: true)),
        GoRoute(path: '/clients/:clientId', name: 'client-details', builder: (context, state) => ClientDetailsPage(clientId: state.pathParameters['clientId']!)),
        GoRoute(path: '/crm', name: 'crm', builder: (context, state) => const CrmPage()),
        GoRoute(path: '/crm/pipeline', name: 'crm-pipeline', builder: (context, state) => const CrmPipelinePage()),
        GoRoute(path: '/crm/new', name: 'crm-new', builder: (context, state) => const CrmActivityFormPage()),
        GoRoute(path: '/tasks', name: 'tasks', builder: (context, state) => const TasksPage()),
        GoRoute(path: '/tasks/new', name: 'task-new', builder: (context, state) => const TaskFormPage()),
        GoRoute(path: '/projects', name: 'projects', builder: (context, state) => const ProjectsUnavailablePage()),
        GoRoute(path: '/finance', name: 'finance', builder: (context, state) => const ModuleWorkspacePage(title: 'المالية', subtitle: 'إدارة الإيرادات والمصروفات والفواتير والتدفقات النقدية.', icon: Icons.account_balance_wallet_outlined, capabilities: ['لوحة المؤشرات المالية', 'الإيرادات والمصروفات', 'الفواتير والتحصيل', 'الميزانيات ومراكز التكلفة', 'التقارير المالية والتصدير'], backendNote: 'لا توجد حاليًا جداول مالية مخصصة مؤكدة في قاعدة البيانات؛ الواجهة تعرض نطاق الوحدة فقط ولا تنفذ عمليات مالية.')),
        GoRoute(path: '/hr', name: 'hr', builder: (context, state) => const ModuleWorkspacePage(title: 'الموارد البشرية', subtitle: 'إدارة الموظفين والحضور والإجازات والورديات والرواتب.', icon: Icons.badge_outlined, capabilities: ['ملفات الموظفين', 'الحضور والانصراف', 'الورديات وساعات العمل', 'طلبات الإجازات', 'الرواتب والاستحقاقات', 'سجل التعديلات والموافقات'], backendNote: 'لا توجد جداول HR متخصصة للحضور والإجازات والورديات والرواتب مؤكدة حاليًا؛ لا يتم عرض بيانات موظفين افتراضية.')),
        GoRoute(path: '/chat', name: 'chat', builder: (context, state) => const ModuleWorkspacePage(title: 'التواصل الداخلي', subtitle: 'محادثات الفريق والقنوات ومشاركة الملفات.', icon: Icons.forum_outlined, capabilities: ['المحادثات الفردية', 'مجموعات الأقسام', 'مشاركة الملفات', 'الردود والإشارات', 'حالة القراءة والاتصال', 'البحث في المحادثات'], backendNote: 'جدول الرسائل موجود في قاعدة البيانات، لكن واجهة المحادثات الفعلية واشتراك Realtime وإدارة الملفات لم تُنفذ أو تُختبر بعد.')),
        GoRoute(path: '/ai', name: 'ai', builder: (context, state) => const ModuleWorkspacePage(title: 'مساعد CODEX الذكي', subtitle: 'مساعد وتحليلات وأتمتة إجراءات العمل مع مراجعة بشرية.', icon: Icons.auto_awesome_outlined, capabilities: ['مساعد داخل النظام', 'تلخيص التقارير', 'تحليل مؤشرات الأداء', 'اقتراح مهام ومتابعات', 'منشئ مسارات الأتمتة', 'الموافقات وسجل التنفيذ'], backendNote: 'لا يوجد تكامل AI أو محرك أتمتة موثق ومختبر حاليًا؛ لن يتم توليد نتائج أو تنفيذ إجراءات تلقائيًا.')),
        GoRoute(path: '/notifications', name: 'notifications', builder: (context, state) => const NotificationsPage()),
        GoRoute(path: '/reports', name: 'reports', builder: (context, state) => const ReportsPage()),
        GoRoute(path: '/settings', name: 'settings', builder: (context, state) => const SettingsPage()),
        GoRoute(path: '/profile', name: 'profile', builder: (context, state) => const ProfilePage()),
        GoRoute(path: '/users', name: 'users', builder: (context, state) => const UsersPage()),
      ]),
      GoRoute(path: '/', redirect: (context, state) => '/login'),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
