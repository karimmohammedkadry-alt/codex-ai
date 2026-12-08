import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/layout/responsive.dart';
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
    if (repository == null) throw StateError('إعدادات Supabase غير مكتملة.');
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
      setState(() => _error = 'تعذر تنفيذ العملية: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _createUser() async {
    final username = TextEditingController();
    final fullName = TextEditingController();
    final password = TextEditingController();
    final department = TextEditingController();
    final jobTitle = TextEditingController();
    String role = 'member';
    String jobTitlePreset = 'custom';
    final formKey = GlobalKey<FormState>();
    final confirmed = await showDialog<bool>(context: context, builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: const Text('إنشاء حساب موظف / مدير'),
        content: ConstrainedBox(constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width >= 600 ? 460 : MediaQuery.sizeOf(context).width * .82), child: SingleChildScrollView(child: Form(key: formKey, child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextFormField(controller: fullName, decoration: const InputDecoration(labelText: 'الاسم الكامل'), validator: (v) => v == null || v.trim().length < 2 ? 'اكتب الاسم الكامل' : null),
          TextFormField(controller: username, decoration: const InputDecoration(labelText: 'اسم المستخدم'), validator: (v) => v == null || !RegExp(r'^[a-zA-Z0-9._-]{3,40}$').hasMatch(v.trim()) ? '3 إلى 40 حرفًا إنجليزيًا أو رقمًا' : null),
          TextFormField(controller: password, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة المرور (10 أحرف على الأقل)'), validator: (v) => v == null || v.length < 10 ? 'استخدم 10 أحرف على الأقل' : null),
          TextFormField(controller: department, decoration: const InputDecoration(labelText: 'القسم (اختياري)')),
          DropdownButtonFormField<String>(
            value: jobTitlePreset,
            decoration: const InputDecoration(labelText: 'المسمى الوظيفي'),
            items: const [
              DropdownMenuItem(value: 'sales_manager', child: Text('مدير المبيعات والتسويق')),
              DropdownMenuItem(value: 'lead_research', child: Text('مسؤول البحث وتجهيز العملاء المحتملين')),
              DropdownMenuItem(value: 'sales_conversion', child: Text('مسؤول التواصل وتحويل العملاء إلى صفقات')),
              DropdownMenuItem(value: 'social_media', child: Text('مسؤول إدارة السوشيال ميديا والتسويق الرقمي')),
              DropdownMenuItem(value: 'custom', child: Text('مسمى وظيفي آخر')),
            ],
            onChanged: (value) => setDialogState(() {
              jobTitlePreset = value ?? 'custom';
              jobTitle.text = switch (jobTitlePreset) {
                'sales_manager' => 'مدير المبيعات والتسويق',
                'lead_research' => 'مسؤول البحث وتجهيز العملاء المحتملين',
                'sales_conversion' => 'مسؤول التواصل وتحويل العملاء إلى صفقات',
                'social_media' => 'مسؤول السوشيال ميديا والتسويق الرقمي',
                _ => '',
              };
            }),
          ),
          if (jobTitlePreset == 'custom')
            TextFormField(controller: jobTitle, decoration: const InputDecoration(labelText: 'اكتب المسمى الوظيفي')),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            value: role,
            decoration: const InputDecoration(labelText: 'صلاحية النظام'),
            items: const [
              DropdownMenuItem(value: 'admin', child: Text('مدير تشغيلي (Admin)')),
              DropdownMenuItem(value: 'member', child: Text('موظف (Member)')),
            ],
            onChanged: (v) => setDialogState(() => role = v ?? 'member'),
          ),
          const SizedBox(height: 6),
          const Text(
            'المسمى الوظيفي يحدد طبيعة العمل، أما صلاحية النظام فتحدد ما يستطيع الحساب الوصول إليه. يمكن للـ Owner ضبط صلاحيات كل موظف بشكل مستقل.',
            style: TextStyle(fontSize: 12),
          ),
          const SizedBox(height: 8), const Text('لا يمكن إنشاء حساب Owner من هذه الشاشة؛ حسابات المالكين تُجهّز بإجراء إداري موثوق.', style: TextStyle(fontSize: 12)),
        ])))),
        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(dialogContext, formKey.currentState?.validate() == true), child: const Text('إنشاء الحساب'))],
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
    final repository = ref.read(userManagementRepositoryProvider)!;
    try {
      final overrides = await repository.getOverrides(user.uid);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('صلاحيات ${user.fullName}'),
          content: SizedBox(
            width: MediaQuery.sizeOf(context).width >= 600 ? 520 : MediaQuery.sizeOf(context).width * .82,
            child: ListView(
              shrinkWrap: true,
              children: [
                const Text('تعديل الصلاحيات الإضافية فقط. اتركها على الافتراضي لإزالة التجاوز.'),
                const SizedBox(height: 8),
                for (final permission in CodexPermission.values)
                  _PermissionTile(
                    permission: permission,
                    current: overrides[permissionKey(permission)],
                    onChanged: permission == CodexPermission.manageUsers ? null : (value) {
                      Navigator.of(dialogContext).pop();
                      _run(() async {
                        if (value == null) {
                          await repository.clearOverride(user.uid, permissionKey(permission));
                        } else {
                          await repository.setOverride(user.uid, permissionKey(permission), value);
                        }
                      }).then((_) {
                        if (mounted) _managePermissions(user);
                      });
                    },
                  ),
              ],
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إغلاق'))],
        ),
      );
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر تحميل الصلاحيات: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final actorUid = ref.watch(supabaseClientProvider)?.auth.currentUser?.id ?? '';
    return Scaffold(
        appBar: AppBar(
          title: const Text('إدارة المستخدمين'),
          actions: [IconButton(onPressed: _busy ? null : _refresh, icon: const Icon(Icons.refresh), tooltip: 'تحديث'), IconButton(onPressed: _busy ? null : _createUser, icon: const Icon(Icons.person_add_alt_1), tooltip: 'إنشاء حساب')],
        ),
        body: FutureBuilder<List<ManagedUser>>(
          future: _users,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            if (snapshot.hasError) return _ErrorPanel(message: snapshot.error.toString(), onRetry: _refresh);
            final users = snapshot.data ?? const <ManagedUser>[];
            return RefreshIndicator(
              onRefresh: _refresh,
              child: ResponsiveContent(child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Card(child: Padding(padding: const EdgeInsets.all(16), child: Row(children: [const Icon(Icons.groups_outlined), const SizedBox(width: 12), Expanded(child: Text('إجمالي المستخدمين: ${users.length}', style: Theme.of(context).textTheme.titleMedium))]))),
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
                            subtitle: Text(['@${user.username ?? '—'}', if (user.department?.isNotEmpty == true) user.department!].join('\n')),
                            isThreeLine: true,
                          ),
                          Wrap(spacing: 8, runSpacing: 4, children: [
                            Chip(label: Text('صلاحية النظام: ${user.role == 'owner' ? 'Owner' : user.role == 'admin' ? 'Admin' : 'Member'}')),
                            if (user.jobTitle?.isNotEmpty == true) Chip(label: Text(user.jobTitle!)),
                          ]),
                          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                            DropdownButton<String>(
                              value: const ['owner', 'admin', 'member'].contains(user.role) ? user.role : 'member',
                              items: const [DropdownMenuItem(value: 'owner', enabled: false, child: Text('Owner')), DropdownMenuItem(value: 'admin', child: Text('Admin')), DropdownMenuItem(value: 'member', child: Text('Member'))],
                              onChanged: (_busy || !canChangeManagedUserRole(actorUid: actorUid, targetUid: user.uid, targetRole: user.role)) ? null : (role) { if (role != null && role != user.role) _confirm('تغيير الدور', 'تغيير دور ${user.fullName} إلى $role؟', () => _run(() => ref.read(userManagementRepositoryProvider)!.setRole(user.uid, role))); },
                            ),
                            FilterChip(label: Text(user.isActive ? 'نشط' : 'معطّل'), selected: user.isActive, onSelected: (_busy || !canDeactivateManagedUser(actorUid: actorUid, targetUid: user.uid, targetRole: user.role)) ? null : (active) => _confirm(active ? 'تفعيل الحساب' : 'تعطيل الحساب', 'هل تريد ${active ? 'تفعيل' : 'تعطيل'} حساب ${user.fullName}؟', () => _run(() => ref.read(userManagementRepositoryProvider)!.setActive(user.uid, active)))),
                            OutlinedButton.icon(onPressed: (_busy || user.role == 'owner') ? null : () => _managePermissions(user), icon: const Icon(Icons.tune), label: Text(user.role == 'owner' ? 'صلاحيات كاملة' : 'الصلاحيات')),
                          ]),
                        ]),
                      ),
                    ),
                ],
              )),
            );
          },
        ),
        );
  }

  Future<void> _confirm(String title, String message, Future<void> Function() action) async {
    final confirmed = await showDialog<bool>(context: context, builder: (context) => AlertDialog(title: Text(title), content: Text(message), actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('تأكيد'))]));
    if (confirmed == true) await action();
  }
}

class _PermissionTile extends StatelessWidget {
  const _PermissionTile({required this.permission, required this.current, required this.onChanged});
  final CodexPermission permission;
  final bool? current;
  final ValueChanged<bool?> onChanged;
  @override
  Widget build(BuildContext context) => ListTile(
        dense: true,
        title: Text(permissionKey(permission)),
        subtitle: Text(permission == CodexPermission.manageUsers ? 'صلاحية محمية — للمالك فقط ولا يمكن تفويضها' : current == null ? 'افتراضي حسب الدور' : current! ? 'مسموح بتجاوز الدور' : 'ممنوع بتجاوز الدور'),
        trailing: DropdownButton<bool?>(value: current, items: const [DropdownMenuItem(value: null, child: Text('افتراضي')), DropdownMenuItem(value: true, child: Text('سماح')), DropdownMenuItem(value: false, child: Text('منع'))], onChanged: permission == CodexPermission.manageUsers ? null : onChanged),
      );
}

class _ErrorPanel extends StatelessWidget {
  const _ErrorPanel({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.cloud_off_outlined, size: 40), const SizedBox(height: 12), Text(message, textAlign: TextAlign.center), const SizedBox(height: 12), OutlinedButton(onPressed: onRetry, child: const Text('إعادة المحاولة'))])));
}
