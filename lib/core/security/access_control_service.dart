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

    final userRow = await _client.from('app_users')
        .select('role,is_active,department')
        .eq('firebase_uid', user.id)
        .maybeSingle();
    if (userRow == null || userRow['is_active'] != true) {
      await _client.auth.signOut();
      return AccessPolicy(CodexRole.member);
    }

    final roleKey = userRow['role'] as String? ?? 'member';
    final role = switch (roleKey) {
      'owner' => CodexRole.owner,
      'admin' => CodexRole.admin,
      _ => CodexRole.member,
    };
    final department = userRow['department'] as String?;

    // These reads are independent once the user's role and department are known.
    // Run them together to avoid serial network round-trips during app startup.
    final baseResults = await Future.wait<dynamic>([
      _client.from('user_permission_overrides')
          .select('permission_key,is_allowed')
          .eq('firebase_uid', user.id),
      _client.from('role_permissions')
          .select('permission_key,is_allowed')
          .eq('role_key', roleKey),
      if (role == CodexRole.member && department != null && department.isNotEmpty)
        _client.from('department_permissions')
            .select('permission_key,is_allowed')
            .eq('department_key', department)
      else
        Future.value(const <dynamic>[]),
    ]);

    Map<CodexPermission, bool> parsePermissions(Iterable<dynamic> rows) {
      final parsed = <CodexPermission, bool>{};
      for (final item in rows) {
        final key = item['permission_key'] as String?;
        for (final permission in CodexPermission.values) {
          if (permissionKey(permission) == key) {
            parsed[permission] = item['is_allowed'] == true;
            break;
          }
        }
      }
      return parsed;
    }

    final overrides = parsePermissions(baseResults[0] as Iterable<dynamic>);
    final rolePermissions = parsePermissions(baseResults[1] as Iterable<dynamic>);
    // Department permissions intentionally override role defaults, matching
    // the previous evaluation order.
    rolePermissions.addAll(
      parsePermissions(baseResults[2] as Iterable<dynamic>),
    );

    // A template is a separate inherited layer. Its assignment and metadata
    // are optional during staged rollout, so missing migrations stay non-fatal.
    final templatePermissions = <CodexPermission, bool>{};
    try {
      final assignment = await _client
          .from('user_permission_template_assignments')
          .select('template_id')
          .eq('firebase_uid', user.id)
          .maybeSingle();
      final templateId = assignment?['template_id'] as String?;
      if (templateId != null) {
        final template = await _client
            .from('permission_templates')
            .select('department_key,is_active')
            .eq('id', templateId)
            .maybeSingle();
        final templateDepartment = template?['department_key'] as String?;
        final templateIsActive = template?['is_active'] == true;
        if (permissionTemplateApplies(
          isActive: templateIsActive,
          templateDepartment: templateDepartment,
          userDepartment: department,
        )) {
          final templateRows = await _client
              .from('permission_template_items')
              .select('permission_key,is_allowed')
              .eq('template_id', templateId);
          templatePermissions.addAll(parsePermissions(templateRows));
        }
      }
    } on PostgrestException catch (error) {
      // The development migration may not yet be installed on the connected DB.
      // Keep existing role/department/individual access working until rollout.
      if (error.code != '42P01' && error.code != 'PGRST205') rethrow;
    }

    return AccessPolicy(
      role,
      overrides: overrides,
      rolePermissions: rolePermissions,
      templatePermissions: templatePermissions,
      department: department,
    );
  }
}
