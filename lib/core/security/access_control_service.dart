import 'package:supabase_flutter/supabase_flutter.dart';
import 'access_policy.dart';

/// Loads the persisted company role and permission overrides from Supabase.
/// PostgreSQL RLS remains authoritative; this policy only controls navigation.
class AccessControlService {
  AccessControlService(this._client);
  final SupabaseClient _client;

  Future<AccessPolicy> currentPolicy() async {
    final user = _client.auth.currentUser;
    if (user == null) return AccessPolicy(CodexRole.member);
    final row = await _client.from('app_users').select('role,is_active')
        .eq('firebase_uid', user.id).maybeSingle();
    if (row == null || row['is_active'] != true) {
      await _client.auth.signOut();
      return AccessPolicy(CodexRole.member);
    }
    final rawOverrides = await _client.from('user_permission_overrides')
        .select('permission_key,is_allowed').eq('firebase_uid', user.id);
    final overrides = <CodexPermission, bool>{};
    for (final row in rawOverrides) {
      final key = row['permission_key'] as String?;
      for (final permission in CodexPermission.values) {
        if (permissionKey(permission) == key) {
          overrides[permission] = row['is_allowed'] == true;
          break;
        }
      }
    }
    final role = switch (row['role']) {
      'owner' => CodexRole.owner,
      'admin' => CodexRole.admin,
      _ => CodexRole.member,
    };
    return AccessPolicy(role, overrides: overrides);
  }
}
