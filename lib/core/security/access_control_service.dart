import 'package:supabase_flutter/supabase_flutter.dart';
import 'access_policy.dart';

/// Loads effective permissions from the database without reading the
/// Owner-only user_permission_overrides table from a non-Owner session.
/// PostgreSQL RLS remains authoritative; this policy only controls navigation.
class AccessControlService {
  AccessControlService(this._client);
  final SupabaseClient _client;

  Future<AccessPolicy> currentPolicy() async {
    final user = _client.auth.currentUser;
    if (user == null) return AccessPolicy(CodexRole.member);

    final row = await _client
        .from('app_users')
        .select('role,is_active,department')
        .eq('firebase_uid', user.id)
        .maybeSingle();

    if (row == null || row['is_active'] != true) {
      await _client.auth.signOut();
      return AccessPolicy(CodexRole.member);
    }

    final roleKey = row['role'] as String? ?? 'member';
    final role = switch (roleKey) {
      'owner' => CodexRole.owner,
      'admin' => CodexRole.admin,
      _ => CodexRole.member,
    };
    final department = row['department'] as String?;

    // Owner is an unconditional database role. Avoid unnecessary permission
    // table reads and prevent a secondary query from blocking Owner access.
    if (role == CodexRole.owner) {
      return AccessPolicy(role, department: department);
    }

    // The RPC resolves individual overrides, permission templates,
    // department defaults and role defaults under the caller's own identity.
    final raw = await _client.rpc('get_codex_effective_permissions');
    if (raw is! Map) {
      throw const FormatException('Invalid effective permissions response');
    }
    final effective = Map<String, dynamic>.from(raw);
    final permissions = <CodexPermission, bool>{};
    for (final permission in CodexPermission.values) {
      final value = effective[permissionKey(permission)];
      if (value is bool) permissions[permission] = value;
    }

    return AccessPolicy(
      role,
      rolePermissions: permissions,
      department: department,
    );
  }
}
