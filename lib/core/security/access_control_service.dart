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
    final row = await _client.from('app_users').select('role,is_active,department')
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
    final roleKey = row['role'] as String? ?? 'member';
    final role = switch (roleKey) {
      'owner' => CodexRole.owner,
      'admin' => CodexRole.admin,
      _ => CodexRole.member,
    };
    final rawRolePermissions = await _client.from('role_permissions')
        .select('permission_key,is_allowed').eq('role_key', roleKey);
    final rolePermissions = <CodexPermission, bool>{};
    for (final row in rawRolePermissions) {
      final key = row['permission_key'] as String?;
      for (final permission in CodexPermission.values) {
        if (permissionKey(permission) == key) {
          rolePermissions[permission] = row['is_allowed'] == true;
          break;
        }
      }
    }
    final department = row['department'] as String?;
    if (role == CodexRole.member && department != null && department.isNotEmpty) {
      final rows = await _client.from('department_permissions')
          .select('permission_key,is_allowed').eq('department_key', department);
      for (final item in rows) {
        final key = item['permission_key'] as String?;
        for (final permission in CodexPermission.values) {
          if (permissionKey(permission) == key) {
            rolePermissions[permission] = item['is_allowed'] == true;
            break;
          }
        }
      }
    }
    // A template is a separate inherited layer. It must not overwrite
    // individual overrides, which AccessPolicy evaluates at higher priority.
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
          for (final item in templateRows) {
            final key = item['permission_key'] as String?;
            for (final permission in CodexPermission.values) {
              if (permissionKey(permission) == key) {
                templatePermissions[permission] = item['is_allowed'] == true;
                break;
              }
            }
          }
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
