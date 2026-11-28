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
      for (final route in ['/clients/new', '/team', '/users', '/audit', '/unknown']) {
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
      expect(policy.allows(CodexPermission.manageUsers), isFalse);
      expect(policy.allows(CodexPermission.manageSettings), isFalse);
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


    test('HR role defaults respect Owner, assigned Admin, and Member responsibilities', () {
      final owner = AccessPolicy(CodexRole.owner);
      final admin = AccessPolicy(CodexRole.admin);
      final member = AccessPolicy(CodexRole.member);

      expect(owner.allows(CodexPermission.manageHrEmployees), isTrue);
      expect(owner.allows(CodexPermission.manageHrAssignments), isTrue);
      expect(owner.allows(CodexPermission.reviewHrLeaveRequests), isTrue);

      expect(admin.allows(CodexPermission.viewHrEmployees), isTrue);
      expect(admin.allows(CodexPermission.reviewAttendanceCorrections), isTrue);
      expect(admin.allows(CodexPermission.manageHrAssignments), isFalse);
      expect(admin.allows(CodexPermission.reviewHrLeaveRequests), isFalse);
      expect(admin.allows(CodexPermission.recordOwnHrAttendance), isFalse);
      expect(admin.allows(CodexPermission.requestAttendanceCorrection), isFalse);
      expect(admin.allows(CodexPermission.requestHrLeave), isFalse);

      expect(member.allows(CodexPermission.viewHrAttendance), isTrue);
      expect(member.allows(CodexPermission.recordOwnHrAttendance), isTrue);
      expect(member.allows(CodexPermission.requestAttendanceCorrection), isTrue);
      expect(member.allows(CodexPermission.requestHrLeave), isTrue);
      expect(member.allows(CodexPermission.viewHrEmployees), isFalse);
      expect(member.allows(CodexPermission.manageHrSchedules), isFalse);
      expect(member.allowsLocation('/people'), isTrue);
    });

    test('HR permission overrides can restrict actions but do not define row scope', () {
      final policy = AccessPolicy.fromClaims({
        'codex_role': 'admin',
        'codex_role_version': 2,
        'codex_permission_overrides': {
          'hr.attendance.view': false,
          'hr.attendance.correction_review': true,
          'hr.employees.view': false,
        },
      });
      expect(policy.allows(CodexPermission.viewHrAttendance), isFalse);
      expect(policy.allows(CodexPermission.reviewAttendanceCorrections), isTrue);
      expect(policy.allows(CodexPermission.viewHrEmployees), isFalse);
      expect(policy.allowsLocation('/people'), isTrue);
    });

    test('unknown future routes are denied by default', () {
      expect(AccessPolicy(CodexRole.owner).allowsLocation('/future-module'), isFalse);
    });
  });
}
