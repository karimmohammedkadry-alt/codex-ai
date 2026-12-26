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
  });

  final String uid;
  final String fullName;
  final String role;
  final bool isActive;
  final String? email;
  final String? username;
  final String? department;
  final String? jobTitle;

  factory ManagedUser.fromMap(Map<String, dynamic> map) => ManagedUser(
        uid: map['firebase_uid'] as String,
        fullName: map['full_name'] as String? ?? '—',
        role: map['role'] as String? ?? 'member',
        isActive: map['is_active'] as bool? ?? false,
        email: map['email'] as String?,
        username: map['username'] as String?,
        department: map['department'] as String?,
        jobTitle: map['job_title'] as String?,
      );
}

class UserManagementRepository {
  UserManagementRepository(this._client);
  final SupabaseClient _client;

  Future<List<ManagedUser>> listUsers() async {
    final rows = await _client
        .from('app_users')
        .select('firebase_uid,username,full_name,email,role,is_active,department,job_title')
        .order('full_name');
    return rows.map((row) => ManagedUser.fromMap(row)).toList();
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
}
