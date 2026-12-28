/// Client-side navigation hints only. Supabase RLS remains the source of truth.
enum CodexRole { owner, admin, member }

/// Mirrors the database rule for whether an assigned permission template
/// contributes to a user's effective permissions.
bool permissionTemplateApplies({
  required bool isActive,
  required String? templateDepartment,
  required String? userDepartment,
}) =>
    isActive &&
    (templateDepartment == null ||
        templateDepartment == userDepartment);

enum CodexPermission {
  viewHome, viewClients, viewAllClients, viewTargets, updateAssignedClients, manageClients,
  deleteClients, exportAllClients, importClients, assignClients, viewCrm,
  manageCrm, deleteCrmActivities, viewTasks, manageTasks, manageTeamTasks,
  viewProjects, manageProjects, viewTeam, manageUsers, viewReports,
  viewAllReports, viewSettings, manageSettings, viewNotifications, viewAuditLogs,
  announceTeam, viewChat, viewErp, manageTargets, viewSocial, manageSocial, createSocialContent, editSocialContent, scheduleSocialContent, publishSocialContent, deleteSocialContent, viewFinance, manageFinance, viewSubscriptions, manageSubscriptions,
  viewAttendance, viewAllAttendance, manageAttendance, reviewAttendance,
  viewContracts, manageContracts, viewKnowledge, manageKnowledge,
  viewAutomation, manageAutomation, viewAi, manageAi, viewIntegrations, manageIntegrations, testIntegrations,
  viewPhases, managePhases, viewQa, manageQa, viewBugs, createBugs, manageBugs, viewDeployments, manageDeployments, viewSales, createOwnSales, manageSales, viewInfrastructure, manageInfrastructure,
  generateWeeklyReports, viewOwnerWeeklyReports, viewTickets, viewAllTickets, createTickets, manageTickets, manageWhatsapp,
}

String permissionKey(CodexPermission permission) {
  switch (permission) {
    case CodexPermission.viewHome: return 'home.view';
    case CodexPermission.viewClients: return 'clients.view';
    case CodexPermission.viewTargets: return 'targets.view';
    case CodexPermission.viewAllClients: return 'clients.view_all';
    case CodexPermission.updateAssignedClients: return 'clients.update_assigned';
    case CodexPermission.manageClients: return 'clients.manage';
    case CodexPermission.deleteClients: return 'clients.delete';
    case CodexPermission.exportAllClients: return 'clients.export_all';
    case CodexPermission.importClients: return 'clients.import';
    case CodexPermission.assignClients: return 'clients.assign';
    case CodexPermission.viewCrm: return 'crm.view';
    case CodexPermission.manageCrm: return 'crm.manage';
    case CodexPermission.deleteCrmActivities: return 'crm.delete';
    case CodexPermission.viewTasks: return 'tasks.view';
    case CodexPermission.manageTasks: return 'tasks.manage';
    case CodexPermission.manageTeamTasks: return 'tasks.manage_team';
    case CodexPermission.viewProjects: return 'projects.view';
    case CodexPermission.manageProjects: return 'projects.manage';
    case CodexPermission.viewTeam: return 'team.view';
    case CodexPermission.manageUsers: return 'users.manage';
    case CodexPermission.viewReports: return 'reports.view';
    case CodexPermission.viewAllReports: return 'reports.view_all';
    case CodexPermission.viewSettings: return 'settings.view';
    case CodexPermission.manageSettings: return 'settings.manage';
    case CodexPermission.viewNotifications: return 'notifications.view';
    case CodexPermission.viewAuditLogs: return 'audit.view';
    case CodexPermission.announceTeam: return 'messages.team_announce';
    case CodexPermission.viewChat: return 'chat.view';
    case CodexPermission.viewErp: return 'erp.view';
    case CodexPermission.manageTargets: return 'targets.manage';
    case CodexPermission.viewSocial: return 'social.view';
    case CodexPermission.manageSocial: return 'social.manage';
    case CodexPermission.createSocialContent: return 'social.create';
    case CodexPermission.editSocialContent: return 'social.edit';
    case CodexPermission.scheduleSocialContent: return 'social.schedule';
    case CodexPermission.publishSocialContent: return 'social.publish';
    case CodexPermission.deleteSocialContent: return 'social.delete';
    case CodexPermission.viewFinance: return 'finance.view';
    case CodexPermission.manageFinance: return 'finance.manage';
    case CodexPermission.viewSubscriptions: return 'subscriptions.view';
    case CodexPermission.manageSubscriptions: return 'subscriptions.manage';
    case CodexPermission.viewAttendance: return 'attendance.view';
    case CodexPermission.viewAllAttendance: return 'attendance.view_all';
    case CodexPermission.manageAttendance: return 'attendance.manage';
    case CodexPermission.reviewAttendance: return 'attendance.review';
    case CodexPermission.viewContracts: return 'contracts.view';
    case CodexPermission.manageContracts: return 'contracts.manage';
    case CodexPermission.viewKnowledge: return 'knowledge.view';
    case CodexPermission.manageKnowledge: return 'knowledge.manage';
    case CodexPermission.viewAutomation: return 'automation.view';
    case CodexPermission.manageAutomation: return 'automation.manage';
    case CodexPermission.viewAi: return 'ai.view';
    case CodexPermission.manageAi: return 'ai.manage';
    case CodexPermission.viewIntegrations: return 'integrations.view';
    case CodexPermission.manageIntegrations: return 'integrations.manage';
    case CodexPermission.testIntegrations: return 'integrations.test';
    case CodexPermission.viewPhases: return 'phases.view';
    case CodexPermission.managePhases: return 'phases.manage';
    case CodexPermission.viewQa: return 'qa.view';
    case CodexPermission.manageQa: return 'qa.manage';
    case CodexPermission.viewBugs: return 'bugs.view';
    case CodexPermission.createBugs: return 'bugs.create';
    case CodexPermission.manageBugs: return 'bugs.manage';
    case CodexPermission.viewDeployments: return 'deployments.view';
    case CodexPermission.manageDeployments: return 'deployments.manage';
    case CodexPermission.viewSales: return 'sales.view';
    case CodexPermission.createOwnSales: return 'sales.create_own';
    case CodexPermission.manageSales: return 'sales.manage';
    case CodexPermission.viewInfrastructure: return 'infrastructure.view';
    case CodexPermission.manageInfrastructure: return 'infrastructure.manage';
    case CodexPermission.generateWeeklyReports: return 'reports.generate_weekly';
    case CodexPermission.viewOwnerWeeklyReports: return 'reports.owner_weekly';
    case CodexPermission.viewTickets: return 'tickets.view';
    case CodexPermission.viewAllTickets: return 'tickets.view_all';
    case CodexPermission.createTickets: return 'tickets.create';
    case CodexPermission.manageTickets: return 'tickets.manage';
    case CodexPermission.manageWhatsapp: return 'whatsapp.manage';
  }
}

CodexRole roleFromClaims(Map<String, dynamic> claims) {
  final claim = (claims['codex_role'] as String?)?.toLowerCase();
  final version = claims['codex_role_version'];
  if (version == 2 || version == '2') {
    switch (claim) {
      case 'owner': return CodexRole.owner;
      case 'admin': return CodexRole.admin;
      case 'member': return CodexRole.member;
      default: return CodexRole.member;
    }
  }
  switch (claim) {
    case 'admin': return CodexRole.owner;
    case 'manager': return CodexRole.admin;
    case 'employee': return CodexRole.member;
    default: return CodexRole.member;
  }
}

class AccessPolicy {
  AccessPolicy(
    this.role, {
    Map<CodexPermission, bool> overrides = const {},
    Map<CodexPermission, bool>? rolePermissions,
    Map<CodexPermission, bool> templatePermissions = const {},
    this.department,
  })  : _overrides = Map.unmodifiable(overrides),
        _rolePermissions = rolePermissions == null ? null : Map.unmodifiable(rolePermissions),
        _templatePermissions = Map.unmodifiable(templatePermissions);
  final CodexRole role;
  final String? department;
  final Map<CodexPermission, bool> _overrides;
  final Map<CodexPermission, bool>? _rolePermissions;
  final Map<CodexPermission, bool> _templatePermissions;

  bool allows(CodexPermission permission) {
    // User administration is an Owner-only capability in the database as well.
    // Never let a stale or manually injected override expose its navigation.
    if (permission == CodexPermission.manageUsers) {
      return role == CodexRole.owner;
    }
    if (role == CodexRole.owner) return true;
    final override = _overrides[permission];
    if (override != null) return override;
    final templatePermission = _templatePermissions[permission];
    if (templatePermission != null) return templatePermission;
    final rolePermissions = _rolePermissions;
    if (rolePermissions != null) return rolePermissions[permission] ?? false;
    if (permission == CodexPermission.createOwnSales) return department == 'sales';
    switch (permission) {
      case CodexPermission.createOwnSales:
        return role == CodexRole.admin || department == 'sales';
      case CodexPermission.viewHome:
      case CodexPermission.viewClients:
      case CodexPermission.viewTargets:
      case CodexPermission.viewCrm:
      case CodexPermission.viewTasks:
      case CodexPermission.viewProjects:
      case CodexPermission.viewReports:
      case CodexPermission.viewSettings:
      case CodexPermission.viewNotifications:
      case CodexPermission.viewChat:
      case CodexPermission.viewSocial:
      case CodexPermission.viewErp:
      case CodexPermission.viewAttendance:
      case CodexPermission.viewKnowledge:
      case CodexPermission.viewPhases:
      case CodexPermission.viewQa:
      case CodexPermission.viewBugs:
      case CodexPermission.createBugs:
      case CodexPermission.viewDeployments:
      case CodexPermission.viewSales:
      case CodexPermission.viewTickets:
      case CodexPermission.createTickets:
        return true;
      case CodexPermission.updateAssignedClients:
      case CodexPermission.manageCrm:
      case CodexPermission.manageTasks:
        return true;
      case CodexPermission.viewAllClients:
      case CodexPermission.manageClients:
      case CodexPermission.importClients:
      case CodexPermission.assignClients:
      case CodexPermission.exportAllClients:
      case CodexPermission.deleteCrmActivities:
      case CodexPermission.manageTeamTasks:
      case CodexPermission.manageTargets:
      case CodexPermission.manageSocial:
      case CodexPermission.createSocialContent:
      case CodexPermission.editSocialContent:
      case CodexPermission.scheduleSocialContent:
      case CodexPermission.publishSocialContent:
      case CodexPermission.deleteSocialContent:
      case CodexPermission.manageProjects:
      case CodexPermission.viewTeam:
      case CodexPermission.viewAllReports:
      case CodexPermission.announceTeam:
      case CodexPermission.viewAllAttendance:
      case CodexPermission.manageAttendance:
      case CodexPermission.reviewAttendance:
      case CodexPermission.viewContracts:
      case CodexPermission.manageContracts:
      case CodexPermission.manageKnowledge:
      case CodexPermission.viewAutomation:
      case CodexPermission.managePhases:
      case CodexPermission.manageQa:
      case CodexPermission.manageBugs:
      case CodexPermission.manageDeployments:
      case CodexPermission.manageSales:
      case CodexPermission.viewInfrastructure:
      case CodexPermission.viewAllTickets:
      case CodexPermission.manageTickets:
      case CodexPermission.manageWhatsapp:
        return role == CodexRole.admin;
      case CodexPermission.viewFinance:
      case CodexPermission.manageFinance:
      case CodexPermission.viewSubscriptions:
      case CodexPermission.manageSubscriptions:
      case CodexPermission.deleteClients:
      case CodexPermission.manageUsers:
      case CodexPermission.manageSettings:
      case CodexPermission.viewAuditLogs:
      case CodexPermission.manageAutomation:
      case CodexPermission.viewAi:
      case CodexPermission.manageAi:
      case CodexPermission.viewIntegrations:
      case CodexPermission.manageIntegrations:
      case CodexPermission.testIntegrations:
      case CodexPermission.manageInfrastructure:
      case CodexPermission.generateWeeklyReports:
      case CodexPermission.viewOwnerWeeklyReports:
        return false;
    }
  }

  bool allowsLocation(String location) {
    if (location == '/' || location == '/home') return allows(CodexPermission.viewHome);
    if (location == '/business-center/clients/new') return allows(CodexPermission.manageClients);
    final isNestedClientEdit = location.startsWith('/business-center/clients/') &&
        location.endsWith('/edit') && location.split('/').length == 5;
    if (isNestedClientEdit) return allows(CodexPermission.manageClients) || allows(CodexPermission.updateAssignedClients);
    if (location.startsWith('/business-center/clients')) return allows(CodexPermission.viewClients) || allows(CodexPermission.manageClients);
    if (location.startsWith('/business-center/crm')) return allows(CodexPermission.viewCrm) || allows(CodexPermission.manageCrm);
    if (location.startsWith('/business-center/sales')) return allows(CodexPermission.viewSales) || allows(CodexPermission.manageSales) || allows(CodexPermission.createOwnSales);
    if (location.startsWith('/business-center/contracts')) return allows(CodexPermission.viewContracts) || allows(CodexPermission.manageContracts);
    if (location.startsWith('/business-center/support')) return allows(CodexPermission.viewTickets) || allows(CodexPermission.viewAllTickets) || allows(CodexPermission.createTickets) || allows(CodexPermission.manageTickets);
    if (location.startsWith('/business-center/invoices')) return allows(CodexPermission.viewFinance);
    if (location.startsWith('/operations-center/projects')) return allows(CodexPermission.viewProjects) || allows(CodexPermission.manageProjects);
    if (location.startsWith('/operations-center/tasks')) return allows(CodexPermission.viewTasks) || allows(CodexPermission.manageTasks);
    if (location.startsWith('/operations-center/calendar')) return allows(CodexPermission.viewTasks) || allows(CodexPermission.viewProjects) || allows(CodexPermission.viewSocial);
    if (location.startsWith('/operations-center/knowledge')) return allows(CodexPermission.viewKnowledge) || allows(CodexPermission.manageKnowledge);
    if (location.startsWith('/operations-center/automation')) return allows(CodexPermission.viewAutomation);
    if (location.startsWith('/people-center/users')) return allows(CodexPermission.manageUsers);
    if (location.startsWith('/people-center/chat')) return allows(CodexPermission.viewChat);
    if (location.startsWith('/people-center/attendance')) return allows(CodexPermission.viewAttendance) || allows(CodexPermission.viewAllAttendance) || allows(CodexPermission.manageAttendance) || allows(CodexPermission.reviewAttendance);
    if (location.startsWith('/people-center/targets')) return allows(CodexPermission.viewTargets);
    if (location.startsWith('/finance-center/invoices')) return allows(CodexPermission.viewFinance);
    if (location.startsWith('/finance-center/reports')) return allows(CodexPermission.viewReports);
    if (location.startsWith('/ai-center/assistant')) return allows(CodexPermission.viewAi);
    if (location.startsWith('/ai-center/agents')) return allows(CodexPermission.viewAi) || allows(CodexPermission.manageAi);
    if (location.startsWith('/ai-center/automation')) return allows(CodexPermission.viewAutomation) || allows(CodexPermission.manageAutomation);
    if (location.startsWith('/ai-center/knowledge')) return allows(CodexPermission.viewKnowledge) || allows(CodexPermission.manageKnowledge);
    if (location.startsWith('/ai-center/integrations')) return allows(CodexPermission.viewIntegrations) || allows(CodexPermission.manageIntegrations);
    if (location.startsWith('/control-center/infrastructure')) return allows(CodexPermission.viewInfrastructure);
    if (location.startsWith('/control-center/reports')) return allows(CodexPermission.viewReports);
    if (location.startsWith('/control-center/approvals')) return allows(CodexPermission.reviewAttendance) || allows(CodexPermission.manageAttendance) || allows(CodexPermission.manageTargets) || (allows(CodexPermission.manageFinance) && allows(CodexPermission.viewFinance)) || allows(CodexPermission.manageAi) || allows(CodexPermission.manageKnowledge);
    if (location.startsWith('/control-center/audit')) return allows(CodexPermission.viewAuditLogs);
    if (location.startsWith('/control-center/settings/system-logs')) return role == CodexRole.owner;
    if (location.startsWith('/control-center/settings/excel-training')) return allows(CodexPermission.manageSettings) || allows(CodexPermission.importClients);
    if (location.startsWith('/control-center/settings')) {
      return allows(CodexPermission.viewSettings) || allows(CodexPermission.manageSettings);
    }
    if (location == '/business-center') {
      return allows(CodexPermission.viewClients) || allows(CodexPermission.manageClients) ||
          allows(CodexPermission.viewCrm) || allows(CodexPermission.manageCrm) || allows(CodexPermission.viewSales) || allows(CodexPermission.manageSales) || allows(CodexPermission.createOwnSales) ||
          allows(CodexPermission.viewContracts) || allows(CodexPermission.manageContracts);
    }
    if (location == '/operations-center') {
      return allows(CodexPermission.viewProjects) || allows(CodexPermission.manageProjects) ||
          allows(CodexPermission.viewTasks) || allows(CodexPermission.manageTasks) ||
          allows(CodexPermission.viewSocial);
    }
    if (location == '/people-center') {
      return allows(CodexPermission.manageUsers) ||
          allows(CodexPermission.viewChat) || allows(CodexPermission.viewAttendance) ||
          allows(CodexPermission.viewAllAttendance) || allows(CodexPermission.manageAttendance) ||
          allows(CodexPermission.reviewAttendance) || allows(CodexPermission.viewTargets);
    }
    if (location == '/finance-center') {
      // ErpPage only renders finance/subscription modules; viewErp alone would
      // admit a user to an empty center with no accessible child module.
      return allows(CodexPermission.viewFinance) ||
          allows(CodexPermission.viewSubscriptions) ||
          allows(CodexPermission.manageSubscriptions);
    }
    if (location == '/ai-center') {
      return allows(CodexPermission.viewAi) || allows(CodexPermission.manageAi) || allows(CodexPermission.viewAutomation) ||
          allows(CodexPermission.manageAutomation) || allows(CodexPermission.viewKnowledge) ||
          allows(CodexPermission.manageKnowledge) || allows(CodexPermission.viewIntegrations) || allows(CodexPermission.manageIntegrations);
    }
    if (location == '/control-center') {
      return allows(CodexPermission.viewInfrastructure) || allows(CodexPermission.viewReports) ||
          allows(CodexPermission.viewAuditLogs) || allows(CodexPermission.viewSettings) ||
          allows(CodexPermission.manageSettings) ||
          allows(CodexPermission.manageAttendance) || allows(CodexPermission.reviewAttendance) ||
          allows(CodexPermission.manageTargets) ||
          (allows(CodexPermission.manageFinance) && allows(CodexPermission.viewFinance)) ||
          allows(CodexPermission.manageAi) || allows(CodexPermission.manageKnowledge);
    }
    final isClientEdit = location.startsWith('/clients/') &&
        location.endsWith('/edit') &&
        location.split('/').length == 4;
    if (location == '/clients/new') {
      return allows(CodexPermission.manageClients);
    }
    if (isClientEdit) {
      return allows(CodexPermission.manageClients) ||
          allows(CodexPermission.updateAssignedClients);
    }
    if (location.startsWith('/clients')) return allows(CodexPermission.viewClients) || allows(CodexPermission.manageClients);
    if (location.startsWith('/crm')) return allows(CodexPermission.viewCrm) || allows(CodexPermission.manageCrm);
    if (location.startsWith('/calendar')) return allows(CodexPermission.viewTasks) || allows(CodexPermission.viewProjects) || allows(CodexPermission.viewSocial);
    if (location.startsWith('/tasks')) return allows(CodexPermission.viewTasks) || allows(CodexPermission.manageTasks);
    if (location.startsWith('/projects')) return allows(CodexPermission.viewProjects) || allows(CodexPermission.manageProjects);
    if (location.startsWith('/users')) return allows(CodexPermission.manageUsers);
    if (location.startsWith('/reports')) return allows(CodexPermission.viewReports);
    if (location.startsWith('/targets')) return allows(CodexPermission.viewTargets);
    if (location.startsWith('/audit')) return allows(CodexPermission.viewAuditLogs);
    if (location.startsWith('/notifications')) return allows(CodexPermission.viewNotifications);
    if (location.startsWith('/chat')) return allows(CodexPermission.viewChat);
    if (location.startsWith('/social')) return allows(CodexPermission.viewSocial);
    if (location.startsWith('/erp')) {
      // /erp is a legacy alias for /finance-center, so use the same
      // permissions as the destination rather than the retired erp.view key.
      return allows(CodexPermission.viewFinance) ||
          allows(CodexPermission.viewSubscriptions) ||
          allows(CodexPermission.manageSubscriptions);
    }
    if (location.startsWith('/invoices')) return allows(CodexPermission.viewFinance);
    if (location.startsWith('/settings/system-logs')) return role == CodexRole.owner;
    if (location.startsWith('/settings/excel-training')) return allows(CodexPermission.manageSettings) || allows(CodexPermission.importClients);
    // A signed-in user can always open their own profile; this does not grant
    // access to shared settings or other users' account records.
    if (location == '/profile' || location.startsWith('/profile/')) return true;
    if (location.startsWith('/settings')) return allows(CodexPermission.viewSettings);
    if (location.startsWith('/attendance')) {
      return allows(CodexPermission.viewAttendance) ||
          allows(CodexPermission.viewAllAttendance) ||
          allows(CodexPermission.manageAttendance) ||
          allows(CodexPermission.reviewAttendance);
    }
    if (location.startsWith('/contracts')) return allows(CodexPermission.viewContracts) || allows(CodexPermission.manageContracts);
    if (location.startsWith('/knowledge')) {
      return allows(CodexPermission.viewKnowledge) ||
          allows(CodexPermission.manageKnowledge);
    }
    if (location.startsWith('/approvals')) {
      return allows(CodexPermission.reviewAttendance) ||
          allows(CodexPermission.manageAttendance) ||
          allows(CodexPermission.manageTargets) ||
          (allows(CodexPermission.manageFinance) && allows(CodexPermission.viewFinance)) ||
          allows(CodexPermission.manageAi) ||
          allows(CodexPermission.manageKnowledge);
    }
    if (location.startsWith('/automation')) return allows(CodexPermission.viewAutomation);
    if (location.startsWith('/ai')) return allows(CodexPermission.viewAi);
    if (location.startsWith('/integrations')) return allows(CodexPermission.viewIntegrations);
    if (location.startsWith('/sales')) return allows(CodexPermission.viewSales) || allows(CodexPermission.manageSales) || allows(CodexPermission.createOwnSales);
    if (location.startsWith('/infrastructure')) return allows(CodexPermission.viewInfrastructure);
    return false;
  }

  /// Returns the first module the signed-in user can actually open.
  /// This keeps users with a restricted home permission from being stranded
  /// on an inaccessible route after login or a deep link.
  String? firstAllowedLocation({String? excluding}) {
    const candidates = <String>[
      '/home', '/business-center', '/operations-center', '/people-center', '/finance-center', '/ai-center', '/control-center',
      '/social', '/notifications', '/profile',
    ];
    for (final candidate in candidates) {
      if (candidate != excluding && allowsLocation(candidate)) return candidate;
    }
    return null;
  }

  factory AccessPolicy.fromClaims(Map<String, dynamic> claims) {
    final role = roleFromClaims(claims);
    final raw = claims['codex_permission_overrides'];
    final overrides = <CodexPermission, bool>{};
    if (raw is Map) {
      for (final permission in CodexPermission.values) {
        final value = raw[permissionKey(permission)];
        if (value is bool) overrides[permission] = value;
      }
    }
    return AccessPolicy(role, overrides: overrides);
  }
}
