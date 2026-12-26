import 'package:flutter_test/flutter_test.dart';
import 'package:codex_system/core/security/access_policy.dart';

void main() {
  group('CODEX three-role authorization', () {
    test('permission templates must be active and match the employee department', () {
      expect(permissionTemplateApplies(
        isActive: true,
        templateDepartment: null,
        userDepartment: 'sales',
      ), isTrue);
      expect(permissionTemplateApplies(
        isActive: true,
        templateDepartment: 'sales',
        userDepartment: 'sales',
      ), isTrue);
      expect(permissionTemplateApplies(
        isActive: true,
        templateDepartment: 'sales',
        userDepartment: 'social',
      ), isFalse);
      expect(permissionTemplateApplies(
        isActive: true,
        templateDepartment: 'sales',
        userDepartment: null,
      ), isFalse);
      expect(permissionTemplateApplies(
        isActive: false,
        templateDepartment: null,
        userDepartment: 'sales',
      ), isFalse);
    });

    test('unknown or missing business role defaults to member', () {
      expect(roleFromClaims({}), CodexRole.member);
      expect(roleFromClaims({'codex_role': 'unrecognized'}), CodexRole.member);
      expect(roleFromClaims({'role': 'owner'}), CodexRole.member);
    });

    test('legacy manager/employee claims map safely during migration', () {
      expect(roleFromClaims({'codex_role': 'admin'}), CodexRole.owner);
      expect(roleFromClaims({'codex_role': 'manager'}), CodexRole.admin);
      expect(roleFromClaims({'codex_role': 'employee'}), CodexRole.member);
      expect(roleFromClaims({'codex_role': 'admin', 'codex_role_version': 2}), CodexRole.admin);
    });

    test('member gets operational baseline only', () {
      final policy = AccessPolicy(CodexRole.member);
      expect(policy.allows(CodexPermission.viewKnowledge), isTrue);
      expect(policy.allows(CodexPermission.manageKnowledge), isFalse);
      expect(policy.allows(CodexPermission.viewSales), isTrue);
      expect(policy.allows(CodexPermission.manageSales), isFalse);
      expect(policy.allows(CodexPermission.viewTasks), isTrue);
      expect(policy.allows(CodexPermission.manageTasks), isTrue);
      expect(policy.allows(CodexPermission.manageTeamTasks), isFalse);
      expect(policy.allows(CodexPermission.viewProjects), isTrue);
      expect(policy.allows(CodexPermission.manageProjects), isFalse);
      expect(policy.allows(CodexPermission.viewInfrastructure), isFalse);
      expect(policy.allowsLocation('/infrastructure'), isFalse);
      expect(policy.allowsLocation('/invoices'), isFalse);
      expect(policy.allowsLocation('/ai'), isFalse);
      expect(policy.allowsLocation('/integrations'), isFalse);
      expect(policy.allowsLocation('/clients/123'), isTrue);
      expect(policy.allowsLocation('/clients/123/edit'), isTrue,
          reason: 'Members may edit only assigned clients through the RLS-scoped update permission');
      final restrictedMember = AccessPolicy.fromClaims({
        'codex_role': 'member',
        'codex_role_version': 2,
        'codex_permission_overrides': {'clients.update_assigned': false},
      });
      expect(restrictedMember.allowsLocation('/clients/123/edit'), isFalse);
      expect(policy.allowsLocation('/settings/excel-training'), isFalse);
      for (final route in ['/home', '/clients', '/crm', '/tasks', '/notifications', '/settings', '/reports', '/projects', '/attendance', '/knowledge', '/targets']) {
        expect(policy.allowsLocation(route), isTrue, reason: 'Member should access $route');
      }
      for (final route in ['/clients/new', '/team', '/users', '/audit', '/contracts', '/automation', '/ai', '/integrations', '/unknown']) {
        expect(policy.allowsLocation(route), isFalse, reason: 'Member must not access $route');
      }
    });

    test('admin manages operational team but not users or system settings', () {
      final policy = AccessPolicy(CodexRole.admin);
      expect(policy.allows(CodexPermission.manageClients), isTrue);
      expect(policy.allowsLocation('/clients/123/edit'), isTrue);
      expect(policy.allows(CodexPermission.importClients), isTrue);
      expect(policy.allowsLocation('/settings/excel-training'), isTrue);
      expect(policy.allows(CodexPermission.viewPhases), isTrue);
      expect(policy.allows(CodexPermission.viewQa), isTrue);
      expect(policy.allows(CodexPermission.createBugs), isTrue);
      expect(policy.allows(CodexPermission.manageBugs), isTrue);
      expect(policy.allows(CodexPermission.manageDeployments), isTrue);
      expect(policy.allows(CodexPermission.assignClients), isTrue);
      expect(policy.allows(CodexPermission.manageProjects), isTrue);
      expect(policy.allows(CodexPermission.managePhases), isTrue);
      expect(policy.allows(CodexPermission.manageQa), isTrue);
      expect(policy.allows(CodexPermission.manageBugs), isTrue);
      expect(policy.allows(CodexPermission.manageDeployments), isTrue);
      expect(policy.allows(CodexPermission.deleteCrmActivities), isTrue);
      expect(policy.allows(CodexPermission.viewAllClients), isTrue);
      expect(policy.allows(CodexPermission.manageUsers), isFalse);
      expect(policy.allows(CodexPermission.manageSettings), isFalse);
      expect(policy.allows(CodexPermission.manageAttendance), isTrue);
      expect(policy.allows(CodexPermission.viewContracts), isTrue);
      expect(policy.allows(CodexPermission.manageContracts), isTrue);
      expect(policy.allowsLocation('/contracts'), isTrue);
      expect(policy.allows(CodexPermission.managePhases), isTrue);
      expect(policy.allows(CodexPermission.manageQa), isTrue);
      expect(policy.allows(CodexPermission.manageBugs), isTrue);
      expect(policy.allows(CodexPermission.manageDeployments), isTrue);
      expect(policy.allows(CodexPermission.manageKnowledge), isTrue);
      expect(policy.allows(CodexPermission.manageSales), isTrue);
      expect(policy.allowsLocation('/infrastructure'), isTrue);
      expect(policy.allowsLocation('/targets'), isTrue);
      expect(policy.allowsLocation('/invoices'), isFalse);
      expect(policy.allowsLocation('/automation'), isTrue);
      expect(policy.allows(CodexPermission.viewInfrastructure), isTrue);
      expect(policy.allows(CodexPermission.manageInfrastructure), isFalse);
      expect(policy.allows(CodexPermission.viewIntegrations), isFalse);
      expect(policy.allows(CodexPermission.viewAi), isFalse);
      expect(policy.allowsLocation('/knowledge'), isTrue);
      expect(policy.allowsLocation('/sales'), isTrue);
      expect(policy.allows(CodexPermission.manageSales), isTrue);
      expect(policy.allows(CodexPermission.manageAutomation), isFalse);
      expect(policy.allows(CodexPermission.manageAi), isFalse);
      expect(policy.allows(CodexPermission.manageIntegrations), isFalse);
      expect(policy.allows(CodexPermission.viewKnowledge), isTrue);
      expect(policy.allows(CodexPermission.manageKnowledge), isTrue);
    });

    test('knowledge managers can open the module because Production RLS grants them reads', () {
      final managerOnly = AccessPolicy(CodexRole.member, rolePermissions: {
        CodexPermission.manageKnowledge: true,
      });

      expect(managerOnly.allows(CodexPermission.viewKnowledge), isFalse);
      expect(managerOnly.allows(CodexPermission.manageKnowledge), isTrue);
      expect(managerOnly.allowsLocation('/knowledge'), isTrue);
    });

    test('finance and subscription routes respect explicit read grants', () {
      final financeManagerOnly = AccessPolicy(CodexRole.member, rolePermissions: {
        CodexPermission.viewHome: true,
        CodexPermission.viewErp: false,
        CodexPermission.viewFinance: false,
        CodexPermission.manageFinance: true,
      });
      expect(financeManagerOnly.allowsLocation('/erp'), isFalse);
      expect(financeManagerOnly.allowsLocation('/invoices'), isFalse,
          reason: 'Invoice reads and invoice creation both require the explicit finance.view grant');

      final financeReader = AccessPolicy(CodexRole.member, rolePermissions: {
        CodexPermission.viewFinance: true,
        CodexPermission.manageFinance: false,
      });
      expect(financeReader.allowsLocation('/erp'), isTrue);
      expect(financeReader.allowsLocation('/invoices'), isTrue);

      final subscriptionsManagerOnly = AccessPolicy(CodexRole.member, rolePermissions: {
        CodexPermission.viewSubscriptions: false,
        CodexPermission.manageSubscriptions: true,
      });
      expect(subscriptionsManagerOnly.allowsLocation('/erp'), isTrue,
          reason: 'The database explicitly grants subscription managers scoped read access');
    });

    test('social content permissions are independent capabilities', () {
      expect(permissionKey(CodexPermission.createSocialContent), 'social.create');
      expect(permissionKey(CodexPermission.editSocialContent), 'social.edit');
      expect(permissionKey(CodexPermission.scheduleSocialContent), 'social.schedule');
      expect(permissionKey(CodexPermission.publishSocialContent), 'social.publish');
      expect(permissionKey(CodexPermission.deleteSocialContent), 'social.delete');

      final member = AccessPolicy(CodexRole.member);
      expect(member.allows(CodexPermission.createSocialContent), isFalse);
      expect(member.allows(CodexPermission.editSocialContent), isFalse);
      expect(member.allows(CodexPermission.scheduleSocialContent), isFalse);
      expect(member.allows(CodexPermission.publishSocialContent), isFalse);
      expect(member.allows(CodexPermission.deleteSocialContent), isFalse);

      final delegated = AccessPolicy(
        CodexRole.member,
        overrides: {
          CodexPermission.createSocialContent: true,
          CodexPermission.scheduleSocialContent: true,
        },
      );
      expect(delegated.allows(CodexPermission.createSocialContent), isTrue);
      expect(delegated.allows(CodexPermission.scheduleSocialContent), isTrue);
      expect(delegated.allows(CodexPermission.publishSocialContent), isFalse);

      final admin = AccessPolicy(CodexRole.admin);
      expect(admin.allows(CodexPermission.createSocialContent), isTrue);
      expect(admin.allows(CodexPermission.editSocialContent), isTrue);
      expect(admin.allows(CodexPermission.scheduleSocialContent), isTrue);
      expect(admin.allows(CodexPermission.publishSocialContent), isTrue);
      expect(admin.allows(CodexPermission.deleteSocialContent), isTrue);
    });

    test('database role defaults are authoritative and missing rows fail closed', () {
      final policy = AccessPolicy(CodexRole.member, rolePermissions: {
        CodexPermission.viewReports: true,
        CodexPermission.viewTickets: true,
        CodexPermission.createTickets: true,
        CodexPermission.manageTargets: false,
        CodexPermission.viewTargets: true,
        CodexPermission.manageTickets: false,
      });
      expect(policy.allows(CodexPermission.viewReports), isTrue);
      expect(policy.allows(CodexPermission.viewTickets), isTrue);
      expect(policy.allows(CodexPermission.createTickets), isTrue);
      expect(policy.allows(CodexPermission.manageTargets), isFalse);
      expect(policy.allows(CodexPermission.viewTargets), isTrue);
      expect(permissionKey(CodexPermission.viewTargets), 'targets.view');
      expect(policy.allowsLocation('/targets'), isTrue);
      expect(policy.allows(CodexPermission.manageTickets), isFalse);
      expect(policy.allows(CodexPermission.viewSocial), isFalse,
          reason: 'A missing database role permission must not fall back to a broader client default');
      final overridden = AccessPolicy(CodexRole.member,
        rolePermissions: {
          CodexPermission.manageClients: false,
          CodexPermission.viewReports: true,
          CodexPermission.manageCrm: true,
        },
        overrides: {
          CodexPermission.manageClients: true,
          CodexPermission.viewReports: false,
          CodexPermission.manageCrm: false,
        });
      expect(overridden.allows(CodexPermission.manageClients), isTrue);
      expect(overridden.allows(CodexPermission.viewReports), isFalse);
      expect(overridden.allows(CodexPermission.manageCrm), isFalse);
      expect(AccessPolicy(CodexRole.member, rolePermissions: {
        CodexPermission.viewTargets: false,
      }).allowsLocation('/targets'), isFalse);
      expect(permissionKey(CodexPermission.generateWeeklyReports), 'reports.generate_weekly');
      expect(permissionKey(CodexPermission.viewOwnerWeeklyReports), 'reports.owner_weekly');
      expect(permissionKey(CodexPermission.manageWhatsapp), 'whatsapp.manage');
    });

    test('department grants are inherited while individual overrides take precedence', () {
      // AccessControlService merges department grants into this effective map
      // after loading role defaults. Per-user overrides must still win over it.
      final policy = AccessPolicy(
        CodexRole.member,
        rolePermissions: {
          CodexPermission.viewSocial: true, // inherited from the media department
          CodexPermission.manageSocial: true,
          CodexPermission.viewClients: false,
        },
        overrides: {
          CodexPermission.viewSocial: false,
          CodexPermission.manageSocial: false,
          CodexPermission.viewClients: true,
        },
      );
      expect(policy.allows(CodexPermission.viewSocial), isFalse);
      expect(policy.allows(CodexPermission.manageSocial), isFalse);
      expect(policy.allows(CodexPermission.viewClients), isTrue);
      expect(policy.allows(CodexPermission.viewFinance), isFalse,
          reason: 'Permissions absent from the merged role/department map fail closed');
    });

    test('permission template layer sits between department grants and individual overrides', () {
      final policy = AccessPolicy(
        CodexRole.member,
        rolePermissions: {
          CodexPermission.viewSocial: false,
          CodexPermission.manageSocial: false,
          CodexPermission.viewClients: false,
        },
        templatePermissions: {
          CodexPermission.viewSocial: true,
          CodexPermission.manageSocial: true,
          CodexPermission.viewClients: true,
        },
        overrides: {
          CodexPermission.viewSocial: false,
        },
      );
      expect(policy.allows(CodexPermission.viewSocial), isFalse,
          reason: 'An individual deny must beat a template grant');
      expect(policy.allows(CodexPermission.manageSocial), isTrue,
          reason: 'A template grant must beat the inherited department/role result');
      expect(policy.allows(CodexPermission.viewClients), isTrue,
          reason: 'A template may grant a permission absent from the baseline');
    });

    test('permission templates cannot delegate user administration', () {
      final policy = AccessPolicy(
        CodexRole.member,
        templatePermissions: {CodexPermission.manageUsers: true},
      );
      expect(policy.allows(CodexPermission.manageUsers), isFalse);
      expect(policy.allowsLocation('/users'), isFalse);
    });

    test('user administration cannot be delegated through permission overrides', () {
      for (final role in ['admin', 'member']) {
        final policy = AccessPolicy.fromClaims({
          'codex_role': role,
          'codex_role_version': 2,
          'codex_permission_overrides': {'users.manage': true},
        });
        expect(policy.allows(CodexPermission.manageUsers), isFalse);
        expect(policy.allowsLocation('/users'), isFalse);
      }
    });

    test('owner has every declared permission', () {
      final policy = AccessPolicy(CodexRole.owner);
      for (final permission in CodexPermission.values) {
        expect(policy.allows(permission), isTrue);
      }
    });

    test('trusted per-user overrides can grant and revoke baseline permissions', () {
      final policy = AccessPolicy.fromClaims({
        'codex_role': 'member',
        'codex_role_version': 2,
        'codex_permission_overrides': {
          'clients.manage': true,
          'reports.view': false,
        },
      });
      expect(policy.allows(CodexPermission.manageClients), isTrue);
      expect(policy.allowsLocation('/clients/123/edit'), isTrue);
      expect(policy.allows(CodexPermission.viewReports), isFalse);
    });

    test('owner cannot be restricted by per-user overrides', () {
      final policy = AccessPolicy.fromClaims({
        'codex_role': 'owner',
        'codex_role_version': 2,
        'codex_permission_overrides': {'users.manage': false},
      });
      expect(policy.allows(CodexPermission.manageUsers), isTrue);
    });

    test('team-view scope is not treated as a standalone route', () {
      final teamScopeOnly = AccessPolicy(CodexRole.member, rolePermissions: {
        CodexPermission.viewTeam: true,
      });

      expect(teamScopeOnly.allows(CodexPermission.viewTeam), isTrue);
      expect(teamScopeOnly.allowsLocation('/team'), isFalse);
      expect(teamScopeOnly.firstAllowedLocation(), '/profile');
    });

    test('restricted users receive a reachable fallback instead of a home redirect loop', () {
      final clientsOnly = AccessPolicy(CodexRole.member, rolePermissions: {
        CodexPermission.viewHome: false,
        CodexPermission.viewClients: true,
      });
      expect(clientsOnly.allowsLocation('/home'), isFalse);
      expect(clientsOnly.firstAllowedLocation(), '/clients');
      expect(clientsOnly.firstAllowedLocation(excluding: '/clients'), '/profile');

      final reportsOnly = AccessPolicy(CodexRole.member, rolePermissions: {
        CodexPermission.viewHome: false,
        CodexPermission.viewReports: true,
      });
      expect(reportsOnly.firstAllowedLocation(), '/reports');

      final noAccess = AccessPolicy(CodexRole.member, rolePermissions: {});
      expect(noAccess.firstAllowedLocation(), '/profile',
          reason: 'A signed-in user must retain access to their own profile even without module grants');
    });

    test('signed-in members can open their own profile without settings access', () {
      final member = AccessPolicy(CodexRole.member, rolePermissions: {
        CodexPermission.viewSettings: false,
      });
      expect(member.allowsLocation('/profile'), isTrue);
      expect(member.allowsLocation('/settings'), isFalse);
      expect(member.firstAllowedLocation(), '/profile');
    });

    test('attendance reviewers can open the attendance workspace', () {
      final reviewerOnly = AccessPolicy(CodexRole.member, rolePermissions: {
        CodexPermission.viewAttendance: false,
        CodexPermission.viewAllAttendance: false,
        CodexPermission.manageAttendance: false,
        CodexPermission.reviewAttendance: true,
      });
      expect(reviewerOnly.allows(CodexPermission.reviewAttendance), isTrue);
      expect(reviewerOnly.allowsLocation('/attendance'), isTrue);
    });

    test('task managers can open the task workspace without broad view permission', () {
      final managerOnly = AccessPolicy(CodexRole.member, rolePermissions: {
        CodexPermission.viewTasks: false,
        CodexPermission.manageTasks: true,
        CodexPermission.manageTeamTasks: false,
      });
      expect(managerOnly.allows(CodexPermission.viewTasks), isFalse);
      expect(managerOnly.allows(CodexPermission.manageTasks), isTrue);
      expect(managerOnly.allowsLocation('/tasks'), isTrue,
          reason: 'The database grants task managers scoped reads of tasks they manage');
    });

    test('unknown future routes are denied by default', () {
      expect(AccessPolicy(CodexRole.owner).allowsLocation('/future-module'), isFalse);
      expect(AccessPolicy(CodexRole.owner).allowsLocation('/tickets'), isFalse);
      expect(AccessPolicy(CodexRole.admin).allowsLocation('/tickets'), isFalse);
      expect(AccessPolicy(CodexRole.member).allowsLocation('/tickets'), isFalse);
    });
  });
}
