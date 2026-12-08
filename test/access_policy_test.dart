import 'package:flutter_test/flutter_test.dart';
import 'package:codex_system/core/security/access_policy.dart';

void main() {
  group('CODEX three-role authorization', () {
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
      for (final route in ['/home', '/clients', '/crm', '/tasks', '/notifications', '/settings', '/reports', '/projects']) {
        expect(policy.allowsLocation(route), isTrue, reason: 'Member should access $route');
      }
      for (final route in ['/clients/new', '/team', '/hr', '/chat', '/finance', '/ai', '/users', '/audit', '/unknown']) {
        expect(policy.allowsLocation(route), isFalse, reason: 'Member must not access $route');
      }
    });

    test('admin manages operational team but not users or system settings', () {
      final policy = AccessPolicy(CodexRole.admin);
      expect(policy.allows(CodexPermission.manageClients), isTrue);
      expect(policy.allows(CodexPermission.assignClients), isTrue);
      expect(policy.allows(CodexPermission.manageProjects), isTrue);
      expect(policy.allows(CodexPermission.deleteCrmActivities), isTrue);
      expect(policy.allows(CodexPermission.viewAllClients), isTrue);
      for (final route in ['/hr', '/chat', '/finance', '/ai']) {
        expect(policy.allowsLocation(route), isTrue, reason: 'Admin should access $route');
      }
      expect(policy.allows(CodexPermission.manageUsers), isFalse);
      expect(policy.allows(CodexPermission.manageSettings), isFalse);
    });

    test('user management remains Owner-only even if an override attempts to grant it', () {
      final admin = AccessPolicy(CodexRole.admin, overrides: {
        CodexPermission.manageUsers: true,
      });
      expect(admin.allows(CodexPermission.manageUsers), isFalse);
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


    test('user management UI protects owner and current account', () {
      expect(canChangeManagedUserRole(
        actorUid: 'owner-1', targetUid: 'member-1', targetRole: 'member',
      ), isTrue);
      expect(canChangeManagedUserRole(
        actorUid: 'owner-1', targetUid: 'owner-2', targetRole: 'owner',
      ), isFalse);
      expect(canChangeManagedUserRole(
        actorUid: 'owner-1', targetUid: 'owner-1', targetRole: 'owner',
      ), isFalse);
      expect(canDeactivateManagedUser(
        actorUid: 'owner-1', targetUid: 'member-1', targetRole: 'member',
      ), isTrue);
      expect(canDeactivateManagedUser(
        actorUid: 'owner-1', targetUid: 'owner-2', targetRole: 'owner',
      ), isFalse);
      expect(canDeactivateManagedUser(
        actorUid: 'owner-1', targetUid: 'owner-1', targetRole: 'owner',
      ), isFalse);
      expect(canDeactivateManagedUser(
        actorUid: '', targetUid: 'member-1', targetRole: 'member',
      ), isFalse);
    });

    test('unknown future routes are denied by default', () {
      expect(AccessPolicy(CodexRole.owner).allowsLocation('/future-module'), isFalse);
    });

    test('task and CRM create permissions respect individual overrides', () {
      final member = AccessPolicy(CodexRole.member);
      expect(member.allows(CodexPermission.manageTasks), isTrue);
      expect(member.allows(CodexPermission.manageCrm), isTrue);
      expect(member.allows(CodexPermission.manageTeamTasks), isFalse);

      final restricted = AccessPolicy(CodexRole.member, overrides: {
        CodexPermission.manageTasks: false,
        CodexPermission.manageCrm: false,
      });
      expect(restricted.allows(CodexPermission.manageTasks), isFalse);
      expect(restricted.allows(CodexPermission.manageCrm), isFalse);
    });

    test('team-task permission can be explicitly granted to a member', () {
      final policy = AccessPolicy(CodexRole.member, overrides: {
        CodexPermission.manageTeamTasks: true,
      });
      expect(policy.allows(CodexPermission.manageTeamTasks), isTrue);
    });
  });
}
