import 'package:supabase_flutter/supabase_flutter.dart';

class ManagedUser {
  const ManagedUser({
    required this.uid,
    required this.fullName,
    required this.role,
    required this.isActive,
    this.email,
    this.username,
    this.department,
    this.jobTitle,
    this.assignedTemplateId,
    this.assignedTemplateName,
    this.assignedTemplateDepartment,
    this.assignedTemplateActive,
  });

  final String uid;
  final String fullName;
  final String role;
  final bool isActive;
  final String? email;
  final String? username;
  final String? department;
  final String? jobTitle;
  final String? assignedTemplateId;
  final String? assignedTemplateName;
  final String? assignedTemplateDepartment;
  final bool? assignedTemplateActive;

  factory ManagedUser.fromMap(Map<String, dynamic> map) => ManagedUser(
        uid: map['firebase_uid'] as String,
        fullName: map['full_name'] as String? ?? '—',
        role: map['role'] as String? ?? 'member',
        isActive: map['is_active'] as bool? ?? false,
        email: map['email'] as String?,
        username: map['username'] as String?,
        department: map['department'] as String?,
        jobTitle: map['job_title'] as String?,
        assignedTemplateId: map['assigned_template_id'] as String?,
        assignedTemplateName: map['assigned_template_name'] as String?,
        assignedTemplateDepartment: map['assigned_template_department'] as String?,
        assignedTemplateActive: map['assigned_template_active'] as bool?,
      );

  ManagedUser withTemplate(Map<String, dynamic>? template) => ManagedUser(
        uid: uid,
        fullName: fullName,
        role: role,
        isActive: isActive,
        email: email,
        username: username,
        department: department,
        jobTitle: jobTitle,
        assignedTemplateId: template?['id'] as String?,
        assignedTemplateName: template?['name'] as String?,
        assignedTemplateDepartment: template?['department_key'] as String?,
        assignedTemplateActive: template?['is_active'] as bool?,
      );
}

class PermissionTemplate {
  const PermissionTemplate({
    required this.id,
    required this.name,
    required this.permissions,
    this.description,
    this.departmentKey,
    this.isActive = true,
  });

  final String id;
  final String name;
  final String? description;
  final String? departmentKey;
  final bool isActive;
  final Map<String, bool> permissions;

  factory PermissionTemplate.fromMap(Map<String, dynamic> map) {
    final rawItems = map['permission_template_items'] as List? ?? const [];
    return PermissionTemplate(
      id: map['id'] as String,
      name: map['name'] as String,
      description: map['description'] as String?,
      departmentKey: map['department_key'] as String?,
      isActive: map['is_active'] as bool? ?? false,
      permissions: {
        for (final item in rawItems)
          (item as Map<String, dynamic>)['permission_key'] as String:
              item['is_allowed'] as bool? ?? false,
      },
    );
  }
}

class UserManagementRepository {
  UserManagementRepository(this._client);
  final SupabaseClient _client;

  Future<List<ManagedUser>> listUsers() async {
    const pageSize = 500;
    final users = <ManagedUser>[];
    var offset = 0;
    while (true) {
      final rows = await _client
          .from('app_users')
          .select('firebase_uid,username,full_name,email,role,is_active,department,job_title,deleted_at')
          .isFilter('deleted_at', null)
          .order('full_name')
          .order('firebase_uid')
          .range(offset, offset + pageSize - 1);
      users.addAll(rows.map((row) => ManagedUser.fromMap(row)));
      if (rows.length < pageSize) break;
      offset += rows.length;
    }
    if (users.isEmpty) return users;

    try {
      const batchSize = 200;
      final assignments = <Map<String, dynamic>>[];
      final userIds = users.map((user) => user.uid).toList();
      for (var offset = 0; offset < userIds.length; offset += batchSize) {
        final batch = userIds.skip(offset).take(batchSize).toList();
        final rows = await _client
            .from('user_permission_template_assignments')
            .select('firebase_uid,template_id')
            .inFilter('firebase_uid', batch);
        assignments.addAll(rows.map((row) => Map<String, dynamic>.from(row)));
      }
      if (assignments.isEmpty) return users;

      final templateIds = assignments
          .map((row) => row['template_id'] as String)
          .toSet()
          .toList();
      final templates = <Map<String, dynamic>>[];
      for (var offset = 0; offset < templateIds.length; offset += batchSize) {
        final batch = templateIds.skip(offset).take(batchSize).toList();
        final rows = await _client
            .from('permission_templates')
            .select('id,name,department_key,is_active')
            .inFilter('id', batch);
        templates.addAll(rows.map((row) => Map<String, dynamic>.from(row)));
      }
      final byId = {
        for (final template in templates) template['id'] as String: template,
      };
      final byUser = {
        for (final assignment in assignments)
          assignment['firebase_uid'] as String:
              byId[assignment['template_id'] as String],
      };
      return users.map((user) => user.withTemplate(byUser[user.uid])).toList();
    } catch (_) {
      // Keep the employee directory available if template metadata is not readable.
      return users;
    }
  }

  Future<Map<String, bool>> getOverrides(String uid) async {
    final rows = await _client
        .from('user_permission_overrides')
        .select('permission_key,is_allowed')
        .eq('firebase_uid', uid);
    return {for (final row in rows) row['permission_key'] as String: row['is_allowed'] as bool};
  }

  Future<void> createUser({required String username, required String fullName, required String password, required String role, String? department, String? jobTitle}) async {
    await _client.functions.invoke('codex-create-user', body: {
      'username': username.trim().toLowerCase(), 'full_name': fullName.trim(),
      'password': password, 'role': role,
      if (department?.trim().isNotEmpty == true) 'department': department!.trim(),
      if (jobTitle?.trim().isNotEmpty == true) 'job_title': jobTitle!.trim(),
    });
  }

  Future<void> deleteUser(String uid) async {
    await _client.rpc('delete_codex_user', params: {'p_target_uid': uid});
  }

  Future<void> setRole(String uid, String role) async {
    await _client.rpc('set_codex_user_role', params: {'p_target_uid': uid, 'p_role_key': role});
  }

  Future<void> setActive(String uid, bool active) async {
    await _client.rpc('set_codex_user_active', params: {'p_target_uid': uid, 'p_is_active': active});
  }

  Future<void> setDepartment(String uid, String department) async {
    if (!const ['sales', 'marketing', 'social'].contains(department)) {
      throw ArgumentError.value(department, 'department', 'Unknown CODEX department');
    }
    await _client.rpc('set_codex_user_department', params: {'p_target_uid': uid, 'p_department': department});
  }

  Future<void> setOverride(String uid, String key, bool allowed) async {
    await _client.rpc('set_codex_user_permission', params: {'p_target_uid': uid, 'p_permission_key': key, 'p_is_allowed': allowed});
  }

  Future<void> clearOverride(String uid, String key) async {
    await _client.rpc('clear_codex_user_permission', params: {'p_target_uid': uid, 'p_permission_key': key});
  }

  Future<List<PermissionTemplate>> listPermissionTemplates({bool includeArchived = false}) async {
    final templates = <PermissionTemplate>[];
    const pageSize = 200;
    var offset = 0;
    while (true) {
      var query = _client.from('permission_templates').select(
        'id,name,description,department_key,is_active,permission_template_items(permission_key,is_allowed)',
      );
      if (!includeArchived) query = query.eq('is_active', true);
      final rows = await query
          .order('name')
          .order('id')
          .range(offset, offset + pageSize - 1);
      templates.addAll(rows.map((row) => PermissionTemplate.fromMap(row)));
      if (rows.length < pageSize) break;
      offset += rows.length;
    }
    return templates;
  }

  Future<String> createPermissionTemplate({
    required String name,
    String? description,
    String? departmentKey,
    required Map<String, bool> permissions,
  }) async {
    final result = await _client.rpc('create_codex_permission_template', params: {
      'p_name': name.trim(),
      'p_description': description?.trim(),
      'p_department_key': departmentKey,
      'p_permissions': permissions,
    });
    return result as String;
  }

  Future<void> updatePermissionTemplate({
    required String id,
    required String name,
    String? description,
    String? departmentKey,
    required Map<String, bool> permissions,
  }) async {
    await _client.rpc('update_codex_permission_template', params: {
      'p_template_id': id,
      'p_name': name.trim(),
      'p_description': description?.trim(),
      'p_department_key': departmentKey,
      'p_permissions': permissions,
    });
  }

  Future<void> archivePermissionTemplate(String id) async {
    await _client.rpc('archive_codex_permission_template', params: {'p_template_id': id});
  }

  Future<void> applyPermissionTemplate(String uid, String templateId) async {
    await _client.rpc('apply_codex_permission_template', params: {
      'p_target_uid': uid,
      'p_template_id': templateId,
    });
  }

  Future<void> clearPermissionTemplate(String uid) async {
    await _client.rpc('clear_codex_permission_template', params: {'p_target_uid': uid});
  }
}
