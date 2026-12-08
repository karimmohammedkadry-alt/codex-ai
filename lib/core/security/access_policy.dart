/// Client-side navigation hints only. Supabase RLS remains the source of truth.
enum CodexRole { owner, admin, member }

enum CodexPermission {
  viewHome, viewClients, viewAllClients, updateAssignedClients, manageClients,
  deleteClients, exportAllClients, importClients, assignClients, viewCrm,
  manageCrm, deleteCrmActivities, viewTasks, manageTasks, manageTeamTasks,
  viewProjects, manageProjects, viewTeam, manageUsers, viewReports,
  viewAllReports, viewSettings, manageSettings, viewNotifications, viewAuditLogs,
  announceTeam, viewChat, viewErp, manageTargets, viewSocial, manageSocial, viewFinance, manageFinance, viewSubscriptions, manageSubscriptions,
}

String permissionKey(CodexPermission permission) {
  switch (permission) {
    case CodexPermission.viewHome: return 'home.view';
    case CodexPermission.viewClients: return 'clients.view';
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
    case CodexPermission.viewFinance: return 'finance.view';
    case CodexPermission.manageFinance: return 'finance.manage';
    case CodexPermission.viewSubscriptions: return 'subscriptions.view';
    case CodexPermission.manageSubscriptions: return 'subscriptions.manage';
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
  AccessPolicy(this.role, {Map<CodexPermission, bool> overrides = const {}})
      : _overrides = Map.unmodifiable(overrides);
  final CodexRole role;
  final Map<CodexPermission, bool> _overrides;

  bool allows(CodexPermission permission) {
    if (role == CodexRole.owner) return true;
    final override = _overrides[permission];
    if (override != null) return override;
    switch (permission) {
      case CodexPermission.viewHome:
      case CodexPermission.viewClients:
      case CodexPermission.viewCrm:
      case CodexPermission.viewTasks:
      case CodexPermission.viewProjects:
      case CodexPermission.viewReports:
      case CodexPermission.viewSettings:
      case CodexPermission.viewNotifications:
      case CodexPermission.viewChat:
      case CodexPermission.viewSocial:
      case CodexPermission.viewErp:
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
      case CodexPermission.manageProjects:
      case CodexPermission.viewTeam:
      case CodexPermission.viewAllReports:
      case CodexPermission.announceTeam:
        return role == CodexRole.admin;
      case CodexPermission.viewFinance:
      case CodexPermission.manageFinance:
      case CodexPermission.viewSubscriptions:
      case CodexPermission.manageSubscriptions:
      case CodexPermission.deleteClients:
      case CodexPermission.manageUsers:
      case CodexPermission.manageSettings:
      case CodexPermission.viewAuditLogs:
        return false;
    }
  }

  bool allowsLocation(String location) {
    if (location == '/' || location == '/home') return allows(CodexPermission.viewHome);
    if (location == '/clients/new') return allows(CodexPermission.manageClients);
    if (location.startsWith('/clients')) return allows(CodexPermission.viewClients);
    if (location.startsWith('/crm')) return allows(CodexPermission.viewCrm);
    if (location.startsWith('/tasks')) return allows(CodexPermission.viewTasks);
    if (location.startsWith('/projects')) return allows(CodexPermission.viewProjects);
    if (location.startsWith('/team')) return allows(CodexPermission.viewTeam);
    if (location.startsWith('/users')) return allows(CodexPermission.manageUsers);
    if (location.startsWith('/reports')) return allows(CodexPermission.viewReports);
    if (location.startsWith('/audit')) return allows(CodexPermission.viewAuditLogs);
    if (location.startsWith('/notifications')) return allows(CodexPermission.viewNotifications);
    if (location.startsWith('/chat')) return allows(CodexPermission.viewChat);
    if (location.startsWith('/social')) return allows(CodexPermission.viewSocial);
    if (location.startsWith('/erp')) return allows(CodexPermission.viewErp);
    if (location.startsWith('/settings') || location.startsWith('/profile')) return allows(CodexPermission.viewSettings);
    return false;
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
