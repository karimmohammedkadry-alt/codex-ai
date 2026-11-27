import 'package:flutter_test/flutter_test.dart';
import 'package:codex_system/core/security/access_policy.dart';

void main() {
  group('Owner permission catalogue', () {
    test('every declared permission has a non-empty unique backend key', () {
      final keys = CodexPermission.values.map(permissionKey).toList();
      expect(keys, hasLength(CodexPermission.values.length));
      expect(keys.toSet(), hasLength(keys.length));
      expect(keys.every((key) => key.isNotEmpty && key.contains('.')), isTrue);
    });

    test('catalogue retains the key actions shown in the Owner editor', () {
      final keys = CodexPermission.values.map(permissionKey).toSet();
      expect(keys, containsAll([
        'clients.view',
        'clients.manage',
        'clients.delete',
        'crm.view',
        'crm.manage',
        'tasks.view',
        'tasks.manage',
        'projects.view',
        'users.manage',
        'reports.view',
        'settings.manage',
        'audit.view',
      ]));
    });

    test('Owner remains unrestricted even when a deny override is supplied', () {
      final policy = AccessPolicy(
        CodexRole.owner,
        overrides: {
          CodexPermission.manageUsers: false,
          CodexPermission.deleteClients: false,
        },
      );
      for (final permission in CodexPermission.values) {
        expect(policy.allows(permission), isTrue, reason: permissionKey(permission));
      }
    });
  });
}
