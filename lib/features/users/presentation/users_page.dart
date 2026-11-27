import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import '../data/user_management_repository.dart';

final userManagementRepositoryProvider = Provider<UserManagementRepository?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client == null ? null : UserManagementRepository(client);
});

class UsersPage extends ConsumerStatefulWidget {
  const UsersPage({super.key});
  @override
  ConsumerState<UsersPage> createState() => _UsersPageState();
}

class _UsersPageState extends ConsumerState<UsersPage> {
  late Future<List<ManagedUser>> _users;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _users = _load();
  }

  Future<List<ManagedUser>> _load() async {
    final repository = ref.read(userManagementRepositoryProvider);
    if (repository == null) throw StateError('Supabase configuration is incomplete.');
    return repository.listUsers();
  }

  Future<void> _refresh() async {
    setState(() { _error = null; _users = _load(); });
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() { _busy = true; _error = null; });
    try {
      await action();
      await _refresh();
    } catch (e) {
      final isArabic = Localizations.localeOf(context).languageCode == 'ar';
      setState(() => _error = isArabic ? 'تعذر تنفيذ العملية: $e' : 'Could not complete the operation: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _createUser() async {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final username = TextEditingController();
    final fullName = TextEditingController();
    final password = TextEditingController();
    final department = TextEditingController();
    final jobTitle = TextEditingController();
    String role = 'member';
    final formKey = GlobalKey<FormState>();
    final confirmed = await showDialog<bool>(context: context, builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: Text(isArabic ? 'إنشاء حساب موظف / مدير' : 'Create employee / admin account'),
        content: SizedBox(width: 460, child: SingleChildScrollView(child: Form(key: formKey, child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextFormField(controller: fullName, decoration: InputDecoration(labelText: isArabic ? 'الاسم الكامل' : 'Full name'), validator: (v) => v == null || v.trim().length < 2 ? (isArabic ? 'اكتب الاسم الكامل' : 'Enter the full name') : null),
          TextFormField(controller: username, decoration: InputDecoration(labelText: isArabic ? 'اسم المستخدم' : 'Username'), validator: (v) => v == null || !RegExp(r'^[a-zA-Z0-9._-]{3,40}$').hasMatch(v.trim()) ? (isArabic ? '3 إلى 40 حرفًا إنجليزيًا أو رقمًا' : 'Use 3–40 English letters, numbers, dots, underscores, or hyphens') : null),
          TextFormField(controller: password, obscureText: true, decoration: InputDecoration(labelText: isArabic ? 'كلمة المرور (10 أحرف على الأقل)' : 'Password (at least 10 characters)'), validator: (v) => v == null || v.length < 10 ? (isArabic ? 'استخدم 10 أحرف على الأقل' : 'Use at least 10 characters') : null),
          TextFormField(controller: department, decoration: InputDecoration(labelText: isArabic ? 'القسم (اختياري)' : 'Department (optional)')),
          TextFormField(controller: jobTitle, decoration: InputDecoration(labelText: isArabic ? 'المسمى الوظيفي (اختياري)' : 'Job title (optional)')),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(value: role, decoration: InputDecoration(labelText: isArabic ? 'الدور' : 'Role'), items: [DropdownMenuItem(value: 'admin', child: Text(isArabic ? 'مدير' : 'Admin')), DropdownMenuItem(value: 'member', child: Text(isArabic ? 'موظف' : 'Member'))], onChanged: (v) => setDialogState(() => role = v ?? 'member')),
          const SizedBox(height: 8), Text(isArabic ? 'لا يمكن إنشاء حساب Owner من هذه الشاشة؛ حسابات المالكين تُجهّز بإجراء إداري موثوق.' : 'Owner accounts cannot be created here; they must be provisioned through a trusted administrative process.', style: const TextStyle(fontSize: 12)),
        ])))),
        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(isArabic ? 'إلغاء' : 'Cancel')), FilledButton(onPressed: () => Navigator.pop(dialogContext, formKey.currentState?.validate() == true), child: Text(isArabic ? 'إنشاء الحساب' : 'Create account'))],
      ),
    ));
    if (confirmed == true && mounted) {
      await _run(() => ref.read(userManagementRepositoryProvider)!.createUser(
        username: username.text, fullName: fullName.text, password: password.text,
        role: role, department: department.text, jobTitle: jobTitle.text,
      ));
    }
    username.dispose(); fullName.dispose(); password.dispose(); department.dispose(); jobTitle.dispose();
  }

  Future<void> _managePermissions(ManagedUser user) async {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final repository = ref.read(userManagementRepositoryProvider)!;
    try {
      final overrides = await repository.getOverrides(user.uid);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(isArabic ? 'صلاحيات ${user.fullName}' : 'Permissions for ${user.fullName}'),
          content: SizedBox(
            width: 520,
            child: ListView(
              shrinkWrap: true,
              children: [
                Text(isArabic ? 'تعديل الصلاحيات الإضافية فقط. اتركها على الافتراضي لإزالة التجاوز.' : 'Edit only the additional user overrides. Choose Default to remove an override.'),
                const SizedBox(height: 8),
                for (final permission in CodexPermission.values)
                  _PermissionTile(
                    permission: permission,
                    isArabic: isArabic,
                    current: overrides[permissionKey(permission)],
                    onChanged: (value) async {
                      Navigator.of(dialogContext).pop();
                      await _run(() async {
                        if (value == null) {
                          await repository.clearOverride(user.uid, permissionKey(permission));
                        } else {
                          await repository.setOverride(user.uid, permissionKey(permission), value);
                        }
                      });
                      if (mounted) await _managePermissions(user);
                    },
                  ),
              ],
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(isArabic ? 'إغلاق' : 'Close'))],
        ),
      );
    } catch (e) {
      if (mounted) setState(() => _error = isArabic ? 'تعذر تحميل الصلاحيات: $e' : 'Could not load permissions: $e');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Text(Localizations.localeOf(context).languageCode == 'ar' ? 'إدارة المستخدمين' : 'User management'),
          actions: [IconButton(onPressed: _busy ? null : _refresh, icon: const Icon(Icons.refresh), tooltip: Localizations.localeOf(context).languageCode == 'ar' ? 'تحديث' : 'Refresh'), IconButton(onPressed: _busy ? null : _createUser, icon: const Icon(Icons.person_add_alt_1), tooltip: Localizations.localeOf(context).languageCode == 'ar' ? 'إنشاء حساب' : 'Create account')],
        ),
        body: FutureBuilder<List<ManagedUser>>(
          future: _users,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            if (snapshot.hasError) return _ErrorPanel(message: snapshot.error.toString(), onRetry: _refresh);
            final users = snapshot.data ?? const <ManagedUser>[];
            return RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Card(child: Padding(padding: const EdgeInsets.all(16), child: Row(children: [const Icon(Icons.groups_outlined), const SizedBox(width: 12), Expanded(child: Text(Localizations.localeOf(context).languageCode == 'ar' ? 'إجمالي المستخدمين: ${users.length}' : 'Total users: ${users.length}', style: Theme.of(context).textTheme.titleMedium))]))),
                  if (_error != null) ...[const SizedBox(height: 8), _ErrorPanel(message: _error!, onRetry: () => setState(() => _error = null))],
                  const SizedBox(height: 8),
                  for (final user in users)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: CircleAvatar(child: Text(user.fullName.isEmpty ? '?' : user.fullName.substring(0, 1))),
                            title: Text(user.fullName),
                            subtitle: Text(['@${user.username ?? '—'}', if (user.department?.isNotEmpty == true) user.department!, if (user.jobTitle?.isNotEmpty == true) user.jobTitle!].join('\n')),
                            isThreeLine: true,
                          ),
                          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                            DropdownButton<String>(
                              value: const ['owner', 'admin', 'member'].contains(user.role) ? user.role : 'member',
                              items: [DropdownMenuItem(value: 'owner', enabled: false, child: Text('Owner')), DropdownMenuItem(value: 'admin', child: Text(Localizations.localeOf(context).languageCode == 'ar' ? 'مدير' : 'Admin')), DropdownMenuItem(value: 'member', child: Text(Localizations.localeOf(context).languageCode == 'ar' ? 'موظف' : 'Member'))],
                              onChanged: (_busy || user.role == 'owner') ? null : (role) { if (role != null && role != user.role) _confirm(Localizations.localeOf(context).languageCode == 'ar' ? 'تغيير الدور' : 'Change role', Localizations.localeOf(context).languageCode == 'ar' ? 'تغيير دور ${user.fullName} إلى $role؟' : 'Change ${user.fullName}’s role to $role?', () => _run(() => ref.read(userManagementRepositoryProvider)!.setRole(user.uid, role))); },
                            ),
                            FilterChip(label: Text(user.isActive ? (Localizations.localeOf(context).languageCode == 'ar' ? 'نشط' : 'Active') : (Localizations.localeOf(context).languageCode == 'ar' ? 'معطّل' : 'Disabled')), selected: user.isActive, onSelected: _busy ? null : (active) => _confirm(active ? (Localizations.localeOf(context).languageCode == 'ar' ? 'تفعيل الحساب' : 'Enable account') : (Localizations.localeOf(context).languageCode == 'ar' ? 'تعطيل الحساب' : 'Disable account'), Localizations.localeOf(context).languageCode == 'ar' ? 'هل تريد ${active ? 'تفعيل' : 'تعطيل'} حساب ${user.fullName}؟' : 'Do you want to ${active ? 'enable' : 'disable'} ${user.fullName}’s account?', () => _run(() => ref.read(userManagementRepositoryProvider)!.setActive(user.uid, active)))),
                            OutlinedButton.icon(onPressed: (_busy || user.role == 'owner') ? null : () => _managePermissions(user), icon: const Icon(Icons.tune), label: Text(user.role == 'owner' ? (Localizations.localeOf(context).languageCode == 'ar' ? 'صلاحيات كاملة' : 'Full permissions') : (Localizations.localeOf(context).languageCode == 'ar' ? 'الصلاحيات' : 'Permissions'))),
                          ]),
                        ]),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      );

  Future<void> _confirm(String title, String message, Future<void> Function() action) async {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final confirmed = await showDialog<bool>(context: context, builder: (context) => AlertDialog(title: Text(title), content: Text(message), actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: Text(isArabic ? 'إلغاء' : 'Cancel')), FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(isArabic ? 'تأكيد' : 'Confirm'))]));
    if (confirmed == true) await action();
  }
}

class _PermissionTile extends StatelessWidget {
  const _PermissionTile({required this.permission, required this.isArabic, required this.current, required this.onChanged});
  final CodexPermission permission;
  final bool isArabic;
  final bool? current;
  final ValueChanged<bool?> onChanged;
  @override
  Widget build(BuildContext context) => ListTile(
        dense: true,
        title: Text(permissionKey(permission)),
        subtitle: Text(current == null ? (isArabic ? 'افتراضي حسب الدور' : 'Role default') : current! ? (isArabic ? 'مسموح بتجاوز الدور' : 'Allowed by override') : (isArabic ? 'ممنوع بتجاوز الدور' : 'Denied by override')),
        trailing: DropdownButton<bool?>(value: current, items: [DropdownMenuItem(value: null, child: Text(isArabic ? 'افتراضي' : 'Default')), DropdownMenuItem(value: true, child: Text(isArabic ? 'سماح' : 'Allow')), DropdownMenuItem(value: false, child: Text(isArabic ? 'منع' : 'Deny'))], onChanged: onChanged),
      );
}

class _ErrorPanel extends StatelessWidget {
  const _ErrorPanel({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.cloud_off_outlined, size: 40), const SizedBox(height: 12), Text(message, textAlign: TextAlign.center), const SizedBox(height: 12), OutlinedButton(onPressed: onRetry, child: Text(Localizations.localeOf(context).languageCode == 'ar' ? 'إعادة المحاولة' : 'Retry'))])));
}
