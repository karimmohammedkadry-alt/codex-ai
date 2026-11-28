/// Client-side navigation hints only. Supabase RLS remains the source of truth.
enum CodexRole { owner, admin, member }

enum CodexPermission {
  viewHome,
  viewClients,
  viewAllClients,
  updateAssignedClients,
  manageClients,
  deleteClients,
  exportAllClients,
  importClients,
  assignClients,
  viewCrm,
  manageCrm,
  deleteCrmActivities,
  viewTasks,
  manageTasks,
  manageTeamTasks,
  viewProjects,
  manageProjects,
  viewTeam,
  manageUsers,
  viewReports,
  viewAllReports,
  viewSettings,
  manageSettings,
  viewNotifications,
  viewAuditLogs,
  announceTeam,
  viewAssignedFinance,
  createFinanceTransaction,
  updateAssignedFinance,
  archiveAssignedFinance,
  manageFinanceAccounts,
  manageFinanceCategories,
  createFinanceInvoices,
  updateAssignedFinanceInvoices,
  assignFinanceInvoices,
  issueFinanceInvoices,
  cancelFinanceInvoices,
  recordFinancePayments,
  viewAssignedFinanceReports,
  exportAssignedFinance,
  viewHrEmployees,
  manageHrEmployees,
  manageHrAssignments,
  viewHrSchedules,
  manageHrSchedules,
  viewHrAttendance,
  recordOwnHrAttendance,
  requestAttendanceCorrection,
  reviewAttendanceCorrections,
  viewHrLeave,
  requestHrLeave,
  manageHrLeaveTypes,
  reviewHrLeaveRequests,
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
    case CodexPermission.viewAssignedFinance: return 'finance.view_assigned';
    case CodexPermission.createFinanceTransaction: return 'finance.transaction.create';
    case CodexPermission.updateAssignedFinance: return 'finance.transaction.update_assigned';
    case CodexPermission.archiveAssignedFinance: return 'finance.transaction.archive_assigned';
    case CodexPermission.manageFinanceAccounts: return 'finance.accounts.manage';
    case CodexPermission.manageFinanceCategories: return 'finance.categories.manage';
    case CodexPermission.createFinanceInvoices: return 'finance.invoices.create';
    case CodexPermission.updateAssignedFinanceInvoices: return 'finance.invoices.update_assigned';
    case CodexPermission.assignFinanceInvoices: return 'finance.invoices.assign';
    case CodexPermission.issueFinanceInvoices: return 'finance.invoices.issue';
    case CodexPermission.cancelFinanceInvoices: return 'finance.invoices.cancel';
    case CodexPermission.recordFinancePayments: return 'finance.payments.record';
    case CodexPermission.viewAssignedFinanceReports: return 'finance.reports.view_assigned';
    case CodexPermission.exportAssignedFinance: return 'finance.export_assigned';
    case CodexPermission.viewHrEmployees: return 'hr.employees.view';
    case CodexPermission.manageHrEmployees: return 'hr.employees.manage';
    case CodexPermission.manageHrAssignments: return 'hr.assignments.manage';
    case CodexPermission.viewHrSchedules: return 'hr.schedules.view';
    case CodexPermission.manageHrSchedules: return 'hr.schedules.manage';
    case CodexPermission.viewHrAttendance: return 'hr.attendance.view';
    case CodexPermission.recordOwnHrAttendance: return 'hr.attendance.self_record';
    case CodexPermission.requestAttendanceCorrection: return 'hr.attendance.correction_request';
    case CodexPermission.reviewAttendanceCorrections: return 'hr.attendance.correction_review';
    case CodexPermission.viewHrLeave: return 'hr.leave.view';
    case CodexPermission.requestHrLeave: return 'hr.leave.request';
    case CodexPermission.manageHrLeaveTypes: return 'hr.leave.types.manage';
    case CodexPermission.reviewHrLeaveRequests: return 'hr.leave.review';
  }
}

CodexRole roleFromClaims(Map<String, dynamic> claims) {
  // Legacy manager/employee claims are accepted only during staged migration.
  // JWT `role` is reserved for Supabase/Postgres and is never trusted here.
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
  // Before role schema v2, `admin` meant full system owner and `manager`
  // meant the operational administrator. Keep this bridge until claims are refreshed.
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
    if (permission == CodexPermission.assignFinanceInvoices ||
        permission == CodexPermission.issueFinanceInvoices ||
        permission == CodexPermission.cancelFinanceInvoices) return false;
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
      case CodexPermission.viewHrSchedules:
      case CodexPermission.viewHrAttendance:
      case CodexPermission.viewHrLeave:
        return true;
      case CodexPermission.recordOwnHrAttendance:
      case CodexPermission.requestAttendanceCorrection:
      case CodexPermission.requestHrLeave:
        return role == CodexRole.member;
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
      case CodexPermission.manageProjects:
      case CodexPermission.viewTeam:
      case CodexPermission.viewAllReports:
      case CodexPermission.announceTeam:
      case CodexPermission.viewAssignedFinance:
      case CodexPermission.createFinanceTransaction:
      case CodexPermission.updateAssignedFinance:
      case CodexPermission.createFinanceInvoices:
      case CodexPermission.updateAssignedFinanceInvoices:
      case CodexPermission.recordFinancePayments:
      case CodexPermission.viewAssignedFinanceReports:
      case CodexPermission.viewHrEmployees:
      case CodexPermission.reviewAttendanceCorrections:
        return role == CodexRole.admin;
      case CodexPermission.deleteClients:
      case CodexPermission.manageUsers:
      case CodexPermission.manageSettings:
      case CodexPermission.viewAuditLogs:
      case CodexPermission.archiveAssignedFinance:
      case CodexPermission.manageFinanceAccounts:
      case CodexPermission.manageFinanceCategories:
      case CodexPermission.assignFinanceInvoices:
      case CodexPermission.issueFinanceInvoices:
      case CodexPermission.cancelFinanceInvoices:
      case CodexPermission.exportAssignedFinance:
      case CodexPermission.manageHrEmployees:
      case CodexPermission.manageHrAssignments:
      case CodexPermission.manageHrSchedules:
      case CodexPermission.manageHrLeaveTypes:
      case CodexPermission.reviewHrLeaveRequests:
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
    if (location.startsWith('/finance')) return allows(CodexPermission.viewAssignedFinance);
    if (location.startsWith('/team')) return allows(CodexPermission.viewTeam);
    if (location.startsWith('/users')) return allows(CodexPermission.manageUsers);
    if (location.startsWith('/reports')) return allows(CodexPermission.viewReports);
    if (location.startsWith('/audit')) return allows(CodexPermission.viewAuditLogs);
    if (location.startsWith('/notifications')) return allows(CodexPermission.viewNotifications);
    if (location.startsWith('/hr') || location.startsWith('/people')) {
      return allows(CodexPermission.viewHrAttendance) ||
          allows(CodexPermission.viewHrLeave) ||
          allows(CodexPermission.viewHrSchedules) ||
          allows(CodexPermission.viewHrEmployees);
    }
    if (location.startsWith('/settings') || location.startsWith('/profile')) return allows(CodexPermission.viewSettings);
    return false;
  }

  /// Parses trusted application role data. Database RLS remains authoritative.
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
