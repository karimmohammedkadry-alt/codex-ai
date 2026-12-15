import 'package:flutter/material.dart';
import '../../../core/widgets/codex_loading_skeleton.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import '../data/user_management_repository.dart';
import '../../../core/widgets/codex_page_header.dart';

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
    final formKey = GlobalKey<FormState>();
    final fullNameFocus = FocusNode();
    final usernameFocus = FocusNode();
    final passwordFocus = FocusNode();
    final departmentFocus = FocusNode();
    final jobTitleFocus = FocusNode();

    void advanceEmployeeForm(BuildContext dialogContext, int currentIndex) {
      // Enter always moves to the first required field that still needs attention.
      if (fullName.text.trim().length < 2) {
        fullNameFocus.requestFocus();
        return;
      }
      if (!RegExp(r'^[a-zA-Z0-9._-]{3,40}(context: context, builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: const Text('إنشاء حساب موظف / مدير'),
        content: SizedBox(width: 460, child: SingleChildScrollView(child: Form(key: formKey, child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextFormField(controller: fullName, focusNode: fullNameFocus, textInputAction: TextInputAction.next, onFieldSubmitted: (_) => advanceEmployeeForm(dialogContext, 0), decoration: const InputDecoration(labelText: 'الاسم الكامل'), validator: (v) => v == null || v.trim().length < 2 ? 'اكتب الاسم الكامل' : null),
          TextFormField(controller: username, focusNode: usernameFocus, textInputAction: TextInputAction.next, onFieldSubmitted: (_) => advanceEmployeeForm(dialogContext, 1), decoration: const InputDecoration(labelText: 'اسم المستخدم'), validator: (v) => v == null || !RegExp(r'^[a-zA-Z0-9._-]{3,40}
          TextFormField(controller: password, focusNode: passwordFocus, obscureText: true, textInputAction: TextInputAction.next, onFieldSubmitted: (_) => advanceEmployeeForm(dialogContext, 2), decoration: const InputDecoration(labelText: 'كلمة المرور (10 أحرف على الأقل)'), validator: (v) => v == null || v.length < 10 ? 'استخدم 10 أحرف على الأقل' : null),
          TextFormField(controller: department, focusNode: departmentFocus, textInputAction: TextInputAction.next, onFieldSubmitted: (_) => advanceEmployeeForm(dialogContext, 3), decoration: const InputDecoration(labelText: 'القسم (اختياري)')), 
          TextFormField(controller: jobTitle, focusNode: jobTitleFocus, textInputAction: TextInputAction.done, onFieldSubmitted: (_) => advanceEmployeeForm(dialogContext, 4), decoration: const InputDecoration(labelText: 'المسمى الوظيفي (اختياري)')), 
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(value: role, decoration: const InputDecoration(labelText: 'الدور'), items: const [DropdownMenuItem(value: 'admin', child: Text('مدير')), DropdownMenuItem(value: 'member', child: Text('موظف'))], onChanged: (v) => setDialogState(() => role = v ?? 'member')),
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
    fullNameFocus.dispose(); usernameFocus.dispose(); passwordFocus.dispose(); departmentFocus.dispose(); jobTitleFocus.dispose();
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
            width: 520,
            child: ListView(
              shrinkWrap: true,
              children: [
                const Text('تعديل الصلاحيات الإضافية فقط. اتركها على الافتراضي لإزالة التجاوز.'),
                const SizedBox(height: 8),
                for (final permission in CodexPermission.values)
                  _PermissionTile(
                    permission: permission,
                    current: overrides[permissionKey(permission)],
                    locked: permission == CodexPermission.manageUsers,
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
          actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إغلاق'))],
        ),
      );
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر تحميل الصلاحيات: $e');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('إدارة المستخدمين'),
          actions: [IconButton(onPressed: _busy ? null : _refresh, icon: const Icon(Icons.refresh), tooltip: 'تحديث'), IconButton(onPressed: _busy ? null : _createUser, icon: const Icon(Icons.person_add_alt_1), tooltip: 'إنشاء حساب')],
        ),
        body: FutureBuilder<List<ManagedUser>>(
          future: _users,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) return const CodexLoadingSkeleton();
            if (snapshot.hasError) return _ErrorPanel(message: snapshot.error.toString(), onRetry: _refresh);
            final users = snapshot.data ?? const <ManagedUser>[];
            var searchQuery = '';
            bool? activeFilter;
            return StatefulBuilder(builder: (context, setLocalState) {
              final normalized = searchQuery.trim().toLowerCase();
              final visibleUsers = users.where((user) {
                final matchesSearch = normalized.isEmpty ||
                    user.fullName.toLowerCase().contains(normalized) ||
                    (user.username?.toLowerCase().contains(normalized) ?? false) ||
                    (user.department?.toLowerCase().contains(normalized) ?? false) ||
                    (user.jobTitle?.toLowerCase().contains(normalized) ?? false) ||
                    user.role.toLowerCase().contains(normalized);
                return matchesSearch && (activeFilter == null || user.isActive == activeFilter);
              }).toList();
              return RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const CodexPageHeader(
                    icon: Icons.admin_panel_settings_outlined,
                    title: 'إدارة فريق CODEX',
                    subtitle: 'الحسابات والأدوار وصلاحيات الوصول في مكان واحد.',
                  ),
                  const SizedBox(height: 14),
                  Card(child: Padding(padding: const EdgeInsets.all(16), child: Row(children: [const Icon(Icons.groups_outlined), const SizedBox(width: 12), Expanded(child: Text('إجمالي المستخدمين: ${users.length}', style: Theme.of(context).textTheme.titleMedium))]))),
                  if (_error != null) ...[const SizedBox(height: 8), _ErrorPanel(message: _error!, onRetry: () => setState(() => _error = null))],
                  const SizedBox(height: 8),
                  TextField(
                    onChanged: (value) => setLocalState(() => searchQuery = value),
                    textDirection: TextDirection.rtl,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search_rounded),
                      hintText: 'ابحث بالاسم أو اسم المستخدم أو القسم...',
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, children: [
                    ChoiceChip(label: const Text('الكل'), selected: activeFilter == null, onSelected: (_) => setLocalState(() => activeFilter = null)),
                    ChoiceChip(label: const Text('نشط'), selected: activeFilter == true, onSelected: (_) => setLocalState(() => activeFilter = true)),
                    ChoiceChip(label: const Text('معطّل'), selected: activeFilter == false, onSelected: (_) => setLocalState(() => activeFilter = false)),
                  ]),
                  const SizedBox(height: 8),
                  if (visibleUsers.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: Text('لا يوجد مستخدمون يطابقون البحث أو التصفية.')),
                    ),
                  for (final user in visibleUsers)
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
                              items: const [DropdownMenuItem(value: 'owner', enabled: false, child: Text('Owner')), DropdownMenuItem(value: 'admin', child: Text('Admin')), DropdownMenuItem(value: 'member', child: Text('Member'))],
                              onChanged: (_busy || user.role == 'owner') ? null : (role) { if (role != null && role != user.role) _confirm('تغيير الدور', 'تغيير دور ${user.fullName} إلى $role؟', () => _run(() => ref.read(userManagementRepositoryProvider)!.setRole(user.uid, role))); },
                            ),
                            FilterChip(label: Text(user.isActive ? 'نشط' : 'معطّل'), selected: user.isActive, onSelected: _busy ? null : (active) => _confirm(active ? 'تفعيل الحساب' : 'تعطيل الحساب', 'هل تريد ${active ? 'تفعيل' : 'تعطيل'} حساب ${user.fullName}؟', () => _run(() => ref.read(userManagementRepositoryProvider)!.setActive(user.uid, active)))),
                            OutlinedButton.icon(onPressed: (_busy || user.role == 'owner') ? null : () => _managePermissions(user), icon: const Icon(Icons.tune), label: Text(user.role == 'owner' ? 'صلاحيات كاملة' : 'الصلاحيات')),
                          ]),
                        ]),
                      ),
                    ),
                ],
              ),
            );
            });
          },
        ),
      );

  Future<void> _confirm(String title, String message, Future<void> Function() action) async {
    final confirmed = await showDialog<bool>(context: context, builder: (context) => AlertDialog(title: Text(title), content: Text(message), actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('تأكيد'))]));
    if (confirmed == true) await action();
  }
}

class _PermissionTile extends StatelessWidget {
  const _PermissionTile({required this.permission, required this.current, required this.onChanged, this.locked = false});
  final CodexPermission permission;
  final bool? current;
  final ValueChanged<bool?> onChanged;
  final bool locked;
  @override
  Widget build(BuildContext context) => ListTile(
        dense: true,
        title: Text(permissionKey(permission)),
        subtitle: Text(locked
            ? 'مخصصة للمالك فقط ولا يمكن تفويضها'
            : current == null ? 'افتراضي حسب الدور' : current! ? 'مسموح بتجاوز الدور' : 'ممنوع بتجاوز الدور'),
        trailing: locked
            ? const Icon(Icons.lock_outline)
            : DropdownButton<bool?>(value: current, items: const [DropdownMenuItem(value: null, child: Text('افتراضي')), DropdownMenuItem(value: true, child: Text('سماح')), DropdownMenuItem(value: false, child: Text('منع'))], onChanged: onChanged),
      );
}

class _ErrorPanel extends StatelessWidget {
  const _ErrorPanel({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.cloud_off_outlined, size: 40), const SizedBox(height: 12), Text(message, textAlign: TextAlign.center), const SizedBox(height: 12), OutlinedButton(onPressed: onRetry, child: const Text('إعادة المحاولة'))])));
}
).hasMatch(username.text.trim())) {
        usernameFocus.requestFocus();
        return;
      }
      if (password.text.length < 10) {
        passwordFocus.requestFocus();
        return;
      }
      final focusOrder = [
        fullNameFocus, usernameFocus, passwordFocus, departmentFocus, jobTitleFocus,
      ];
      if (currentIndex < focusOrder.length - 1) {
        focusOrder[currentIndex + 1].requestFocus();
      } else if (formKey.currentState?.validate() == true) {
        Navigator.of(dialogContext).pop(true);
      }
    }

    final confirmed = await showDialog<bool>(context: context, builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: const Text('إنشاء حساب موظف / مدير'),
        content: SizedBox(width: 460, child: SingleChildScrollView(child: Form(key: formKey, child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextFormField(controller: fullName, decoration: const InputDecoration(labelText: 'الاسم الكامل'), validator: (v) => v == null || v.trim().length < 2 ? 'اكتب الاسم الكامل' : null),
          TextFormField(controller: username, decoration: const InputDecoration(labelText: 'اسم المستخدم'), validator: (v) => v == null || !RegExp(r'^[a-zA-Z0-9._-]{3,40}$').hasMatch(v.trim()) ? '3 إلى 40 حرفًا إنجليزيًا أو رقمًا' : null),
          TextFormField(controller: password, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة المرور (10 أحرف على الأقل)'), validator: (v) => v == null || v.length < 10 ? 'استخدم 10 أحرف على الأقل' : null),
          TextFormField(controller: department, decoration: const InputDecoration(labelText: 'القسم (اختياري)')),
          TextFormField(controller: jobTitle, decoration: const InputDecoration(labelText: 'المسمى الوظيفي (اختياري)')),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(value: role, decoration: const InputDecoration(labelText: 'الدور'), items: const [DropdownMenuItem(value: 'admin', child: Text('مدير')), DropdownMenuItem(value: 'member', child: Text('موظف'))], onChanged: (v) => setDialogState(() => role = v ?? 'member')),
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
            width: 520,
            child: ListView(
              shrinkWrap: true,
              children: [
                const Text('تعديل الصلاحيات الإضافية فقط. اتركها على الافتراضي لإزالة التجاوز.'),
                const SizedBox(height: 8),
                for (final permission in CodexPermission.values)
                  _PermissionTile(
                    permission: permission,
                    current: overrides[permissionKey(permission)],
                    locked: permission == CodexPermission.manageUsers,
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
          actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إغلاق'))],
        ),
      );
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر تحميل الصلاحيات: $e');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('إدارة المستخدمين'),
          actions: [IconButton(onPressed: _busy ? null : _refresh, icon: const Icon(Icons.refresh), tooltip: 'تحديث'), IconButton(onPressed: _busy ? null : _createUser, icon: const Icon(Icons.person_add_alt_1), tooltip: 'إنشاء حساب')],
        ),
        body: FutureBuilder<List<ManagedUser>>(
          future: _users,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) return const CodexLoadingSkeleton();
            if (snapshot.hasError) return _ErrorPanel(message: snapshot.error.toString(), onRetry: _refresh);
            final users = snapshot.data ?? const <ManagedUser>[];
            var searchQuery = '';
            bool? activeFilter;
            return StatefulBuilder(builder: (context, setLocalState) {
              final normalized = searchQuery.trim().toLowerCase();
              final visibleUsers = users.where((user) {
                final matchesSearch = normalized.isEmpty ||
                    user.fullName.toLowerCase().contains(normalized) ||
                    (user.username?.toLowerCase().contains(normalized) ?? false) ||
                    (user.department?.toLowerCase().contains(normalized) ?? false) ||
                    (user.jobTitle?.toLowerCase().contains(normalized) ?? false) ||
                    user.role.toLowerCase().contains(normalized);
                return matchesSearch && (activeFilter == null || user.isActive == activeFilter);
              }).toList();
              return RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const CodexPageHeader(
                    icon: Icons.admin_panel_settings_outlined,
                    title: 'إدارة فريق CODEX',
                    subtitle: 'الحسابات والأدوار وصلاحيات الوصول في مكان واحد.',
                  ),
                  const SizedBox(height: 14),
                  Card(child: Padding(padding: const EdgeInsets.all(16), child: Row(children: [const Icon(Icons.groups_outlined), const SizedBox(width: 12), Expanded(child: Text('إجمالي المستخدمين: ${users.length}', style: Theme.of(context).textTheme.titleMedium))]))),
                  if (_error != null) ...[const SizedBox(height: 8), _ErrorPanel(message: _error!, onRetry: () => setState(() => _error = null))],
                  const SizedBox(height: 8),
                  TextField(
                    onChanged: (value) => setLocalState(() => searchQuery = value),
                    textDirection: TextDirection.rtl,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search_rounded),
                      hintText: 'ابحث بالاسم أو اسم المستخدم أو القسم...',
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, children: [
                    ChoiceChip(label: const Text('الكل'), selected: activeFilter == null, onSelected: (_) => setLocalState(() => activeFilter = null)),
                    ChoiceChip(label: const Text('نشط'), selected: activeFilter == true, onSelected: (_) => setLocalState(() => activeFilter = true)),
                    ChoiceChip(label: const Text('معطّل'), selected: activeFilter == false, onSelected: (_) => setLocalState(() => activeFilter = false)),
                  ]),
                  const SizedBox(height: 8),
                  if (visibleUsers.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: Text('لا يوجد مستخدمون يطابقون البحث أو التصفية.')),
                    ),
                  for (final user in visibleUsers)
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
                              items: const [DropdownMenuItem(value: 'owner', enabled: false, child: Text('Owner')), DropdownMenuItem(value: 'admin', child: Text('Admin')), DropdownMenuItem(value: 'member', child: Text('Member'))],
                              onChanged: (_busy || user.role == 'owner') ? null : (role) { if (role != null && role != user.role) _confirm('تغيير الدور', 'تغيير دور ${user.fullName} إلى $role؟', () => _run(() => ref.read(userManagementRepositoryProvider)!.setRole(user.uid, role))); },
                            ),
                            FilterChip(label: Text(user.isActive ? 'نشط' : 'معطّل'), selected: user.isActive, onSelected: _busy ? null : (active) => _confirm(active ? 'تفعيل الحساب' : 'تعطيل الحساب', 'هل تريد ${active ? 'تفعيل' : 'تعطيل'} حساب ${user.fullName}؟', () => _run(() => ref.read(userManagementRepositoryProvider)!.setActive(user.uid, active)))),
                            OutlinedButton.icon(onPressed: (_busy || user.role == 'owner') ? null : () => _managePermissions(user), icon: const Icon(Icons.tune), label: Text(user.role == 'owner' ? 'صلاحيات كاملة' : 'الصلاحيات')),
                          ]),
                        ]),
                      ),
                    ),
                ],
              ),
            );
            });
          },
        ),
      );

  Future<void> _confirm(String title, String message, Future<void> Function() action) async {
    final confirmed = await showDialog<bool>(context: context, builder: (context) => AlertDialog(title: Text(title), content: Text(message), actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('تأكيد'))]));
    if (confirmed == true) await action();
  }
}

class _PermissionTile extends StatelessWidget {
  const _PermissionTile({required this.permission, required this.current, required this.onChanged, this.locked = false});
  final CodexPermission permission;
  final bool? current;
  final ValueChanged<bool?> onChanged;
  final bool locked;
  @override
  Widget build(BuildContext context) => ListTile(
        dense: true,
        title: Text(permissionKey(permission)),
        subtitle: Text(locked
            ? 'مخصصة للمالك فقط ولا يمكن تفويضها'
            : current == null ? 'افتراضي حسب الدور' : current! ? 'مسموح بتجاوز الدور' : 'ممنوع بتجاوز الدور'),
        trailing: locked
            ? const Icon(Icons.lock_outline)
            : DropdownButton<bool?>(value: current, items: const [DropdownMenuItem(value: null, child: Text('افتراضي')), DropdownMenuItem(value: true, child: Text('سماح')), DropdownMenuItem(value: false, child: Text('منع'))], onChanged: onChanged),
      );
}

class _ErrorPanel extends StatelessWidget {
  const _ErrorPanel({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.cloud_off_outlined, size: 40), const SizedBox(height: 12), Text(message, textAlign: TextAlign.center), const SizedBox(height: 12), OutlinedButton(onPressed: onRetry, child: const Text('إعادة المحاولة'))])));
}
).hasMatch(v.trim()) ? '3 إلى 40 حرفًا إنجليزيًا أو رقمًا' : null),
          TextFormField(controller: password, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة المرور (10 أحرف على الأقل)'), validator: (v) => v == null || v.length < 10 ? 'استخدم 10 أحرف على الأقل' : null),
          TextFormField(controller: department, decoration: const InputDecoration(labelText: 'القسم (اختياري)')),
          TextFormField(controller: jobTitle, decoration: const InputDecoration(labelText: 'المسمى الوظيفي (اختياري)')),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(value: role, decoration: const InputDecoration(labelText: 'الدور'), items: const [DropdownMenuItem(value: 'admin', child: Text('مدير')), DropdownMenuItem(value: 'member', child: Text('موظف'))], onChanged: (v) => setDialogState(() => role = v ?? 'member')),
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
            width: 520,
            child: ListView(
              shrinkWrap: true,
              children: [
                const Text('تعديل الصلاحيات الإضافية فقط. اتركها على الافتراضي لإزالة التجاوز.'),
                const SizedBox(height: 8),
                for (final permission in CodexPermission.values)
                  _PermissionTile(
                    permission: permission,
                    current: overrides[permissionKey(permission)],
                    locked: permission == CodexPermission.manageUsers,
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
          actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إغلاق'))],
        ),
      );
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر تحميل الصلاحيات: $e');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('إدارة المستخدمين'),
          actions: [IconButton(onPressed: _busy ? null : _refresh, icon: const Icon(Icons.refresh), tooltip: 'تحديث'), IconButton(onPressed: _busy ? null : _createUser, icon: const Icon(Icons.person_add_alt_1), tooltip: 'إنشاء حساب')],
        ),
        body: FutureBuilder<List<ManagedUser>>(
          future: _users,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) return const CodexLoadingSkeleton();
            if (snapshot.hasError) return _ErrorPanel(message: snapshot.error.toString(), onRetry: _refresh);
            final users = snapshot.data ?? const <ManagedUser>[];
            var searchQuery = '';
            bool? activeFilter;
            return StatefulBuilder(builder: (context, setLocalState) {
              final normalized = searchQuery.trim().toLowerCase();
              final visibleUsers = users.where((user) {
                final matchesSearch = normalized.isEmpty ||
                    user.fullName.toLowerCase().contains(normalized) ||
                    (user.username?.toLowerCase().contains(normalized) ?? false) ||
                    (user.department?.toLowerCase().contains(normalized) ?? false) ||
                    (user.jobTitle?.toLowerCase().contains(normalized) ?? false) ||
                    user.role.toLowerCase().contains(normalized);
                return matchesSearch && (activeFilter == null || user.isActive == activeFilter);
              }).toList();
              return RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const CodexPageHeader(
                    icon: Icons.admin_panel_settings_outlined,
                    title: 'إدارة فريق CODEX',
                    subtitle: 'الحسابات والأدوار وصلاحيات الوصول في مكان واحد.',
                  ),
                  const SizedBox(height: 14),
                  Card(child: Padding(padding: const EdgeInsets.all(16), child: Row(children: [const Icon(Icons.groups_outlined), const SizedBox(width: 12), Expanded(child: Text('إجمالي المستخدمين: ${users.length}', style: Theme.of(context).textTheme.titleMedium))]))),
                  if (_error != null) ...[const SizedBox(height: 8), _ErrorPanel(message: _error!, onRetry: () => setState(() => _error = null))],
                  const SizedBox(height: 8),
                  TextField(
                    onChanged: (value) => setLocalState(() => searchQuery = value),
                    textDirection: TextDirection.rtl,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search_rounded),
                      hintText: 'ابحث بالاسم أو اسم المستخدم أو القسم...',
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, children: [
                    ChoiceChip(label: const Text('الكل'), selected: activeFilter == null, onSelected: (_) => setLocalState(() => activeFilter = null)),
                    ChoiceChip(label: const Text('نشط'), selected: activeFilter == true, onSelected: (_) => setLocalState(() => activeFilter = true)),
                    ChoiceChip(label: const Text('معطّل'), selected: activeFilter == false, onSelected: (_) => setLocalState(() => activeFilter = false)),
                  ]),
                  const SizedBox(height: 8),
                  if (visibleUsers.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: Text('لا يوجد مستخدمون يطابقون البحث أو التصفية.')),
                    ),
                  for (final user in visibleUsers)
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
                              items: const [DropdownMenuItem(value: 'owner', enabled: false, child: Text('Owner')), DropdownMenuItem(value: 'admin', child: Text('Admin')), DropdownMenuItem(value: 'member', child: Text('Member'))],
                              onChanged: (_busy || user.role == 'owner') ? null : (role) { if (role != null && role != user.role) _confirm('تغيير الدور', 'تغيير دور ${user.fullName} إلى $role؟', () => _run(() => ref.read(userManagementRepositoryProvider)!.setRole(user.uid, role))); },
                            ),
                            FilterChip(label: Text(user.isActive ? 'نشط' : 'معطّل'), selected: user.isActive, onSelected: _busy ? null : (active) => _confirm(active ? 'تفعيل الحساب' : 'تعطيل الحساب', 'هل تريد ${active ? 'تفعيل' : 'تعطيل'} حساب ${user.fullName}؟', () => _run(() => ref.read(userManagementRepositoryProvider)!.setActive(user.uid, active)))),
                            OutlinedButton.icon(onPressed: (_busy || user.role == 'owner') ? null : () => _managePermissions(user), icon: const Icon(Icons.tune), label: Text(user.role == 'owner' ? 'صلاحيات كاملة' : 'الصلاحيات')),
                          ]),
                        ]),
                      ),
                    ),
                ],
              ),
            );
            });
          },
        ),
      );

  Future<void> _confirm(String title, String message, Future<void> Function() action) async {
    final confirmed = await showDialog<bool>(context: context, builder: (context) => AlertDialog(title: Text(title), content: Text(message), actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('تأكيد'))]));
    if (confirmed == true) await action();
  }
}

class _PermissionTile extends StatelessWidget {
  const _PermissionTile({required this.permission, required this.current, required this.onChanged, this.locked = false});
  final CodexPermission permission;
  final bool? current;
  final ValueChanged<bool?> onChanged;
  final bool locked;
  @override
  Widget build(BuildContext context) => ListTile(
        dense: true,
        title: Text(permissionKey(permission)),
        subtitle: Text(locked
            ? 'مخصصة للمالك فقط ولا يمكن تفويضها'
            : current == null ? 'افتراضي حسب الدور' : current! ? 'مسموح بتجاوز الدور' : 'ممنوع بتجاوز الدور'),
        trailing: locked
            ? const Icon(Icons.lock_outline)
            : DropdownButton<bool?>(value: current, items: const [DropdownMenuItem(value: null, child: Text('افتراضي')), DropdownMenuItem(value: true, child: Text('سماح')), DropdownMenuItem(value: false, child: Text('منع'))], onChanged: onChanged),
      );
}

class _ErrorPanel extends StatelessWidget {
  const _ErrorPanel({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.cloud_off_outlined, size: 40), const SizedBox(height: 12), Text(message, textAlign: TextAlign.center), const SizedBox(height: 12), OutlinedButton(onPressed: onRetry, child: const Text('إعادة المحاولة'))])));
}
).hasMatch(username.text.trim())) {
        usernameFocus.requestFocus();
        return;
      }
      if (password.text.length < 10) {
        passwordFocus.requestFocus();
        return;
      }
      final focusOrder = [
        fullNameFocus, usernameFocus, passwordFocus, departmentFocus, jobTitleFocus,
      ];
      if (currentIndex < focusOrder.length - 1) {
        focusOrder[currentIndex + 1].requestFocus();
      } else if (formKey.currentState?.validate() == true) {
        Navigator.of(dialogContext).pop(true);
      }
    }

    final confirmed = await showDialog<bool>(context: context, builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: const Text('إنشاء حساب موظف / مدير'),
        content: SizedBox(width: 460, child: SingleChildScrollView(child: Form(key: formKey, child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextFormField(controller: fullName, decoration: const InputDecoration(labelText: 'الاسم الكامل'), validator: (v) => v == null || v.trim().length < 2 ? 'اكتب الاسم الكامل' : null),
          TextFormField(controller: username, decoration: const InputDecoration(labelText: 'اسم المستخدم'), validator: (v) => v == null || !RegExp(r'^[a-zA-Z0-9._-]{3,40}$').hasMatch(v.trim()) ? '3 إلى 40 حرفًا إنجليزيًا أو رقمًا' : null),
          TextFormField(controller: password, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة المرور (10 أحرف على الأقل)'), validator: (v) => v == null || v.length < 10 ? 'استخدم 10 أحرف على الأقل' : null),
          TextFormField(controller: department, decoration: const InputDecoration(labelText: 'القسم (اختياري)')),
          TextFormField(controller: jobTitle, decoration: const InputDecoration(labelText: 'المسمى الوظيفي (اختياري)')),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(value: role, decoration: const InputDecoration(labelText: 'الدور'), items: const [DropdownMenuItem(value: 'admin', child: Text('مدير')), DropdownMenuItem(value: 'member', child: Text('موظف'))], onChanged: (v) => setDialogState(() => role = v ?? 'member')),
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
            width: 520,
            child: ListView(
              shrinkWrap: true,
              children: [
                const Text('تعديل الصلاحيات الإضافية فقط. اتركها على الافتراضي لإزالة التجاوز.'),
                const SizedBox(height: 8),
                for (final permission in CodexPermission.values)
                  _PermissionTile(
                    permission: permission,
                    current: overrides[permissionKey(permission)],
                    locked: permission == CodexPermission.manageUsers,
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
          actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إغلاق'))],
        ),
      );
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر تحميل الصلاحيات: $e');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('إدارة المستخدمين'),
          actions: [IconButton(onPressed: _busy ? null : _refresh, icon: const Icon(Icons.refresh), tooltip: 'تحديث'), IconButton(onPressed: _busy ? null : _createUser, icon: const Icon(Icons.person_add_alt_1), tooltip: 'إنشاء حساب')],
        ),
        body: FutureBuilder<List<ManagedUser>>(
          future: _users,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) return const CodexLoadingSkeleton();
            if (snapshot.hasError) return _ErrorPanel(message: snapshot.error.toString(), onRetry: _refresh);
            final users = snapshot.data ?? const <ManagedUser>[];
            var searchQuery = '';
            bool? activeFilter;
            return StatefulBuilder(builder: (context, setLocalState) {
              final normalized = searchQuery.trim().toLowerCase();
              final visibleUsers = users.where((user) {
                final matchesSearch = normalized.isEmpty ||
                    user.fullName.toLowerCase().contains(normalized) ||
                    (user.username?.toLowerCase().contains(normalized) ?? false) ||
                    (user.department?.toLowerCase().contains(normalized) ?? false) ||
                    (user.jobTitle?.toLowerCase().contains(normalized) ?? false) ||
                    user.role.toLowerCase().contains(normalized);
                return matchesSearch && (activeFilter == null || user.isActive == activeFilter);
              }).toList();
              return RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const CodexPageHeader(
                    icon: Icons.admin_panel_settings_outlined,
                    title: 'إدارة فريق CODEX',
                    subtitle: 'الحسابات والأدوار وصلاحيات الوصول في مكان واحد.',
                  ),
                  const SizedBox(height: 14),
                  Card(child: Padding(padding: const EdgeInsets.all(16), child: Row(children: [const Icon(Icons.groups_outlined), const SizedBox(width: 12), Expanded(child: Text('إجمالي المستخدمين: ${users.length}', style: Theme.of(context).textTheme.titleMedium))]))),
                  if (_error != null) ...[const SizedBox(height: 8), _ErrorPanel(message: _error!, onRetry: () => setState(() => _error = null))],
                  const SizedBox(height: 8),
                  TextField(
                    onChanged: (value) => setLocalState(() => searchQuery = value),
                    textDirection: TextDirection.rtl,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search_rounded),
                      hintText: 'ابحث بالاسم أو اسم المستخدم أو القسم...',
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, children: [
                    ChoiceChip(label: const Text('الكل'), selected: activeFilter == null, onSelected: (_) => setLocalState(() => activeFilter = null)),
                    ChoiceChip(label: const Text('نشط'), selected: activeFilter == true, onSelected: (_) => setLocalState(() => activeFilter = true)),
                    ChoiceChip(label: const Text('معطّل'), selected: activeFilter == false, onSelected: (_) => setLocalState(() => activeFilter = false)),
                  ]),
                  const SizedBox(height: 8),
                  if (visibleUsers.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: Text('لا يوجد مستخدمون يطابقون البحث أو التصفية.')),
                    ),
                  for (final user in visibleUsers)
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
                              items: const [DropdownMenuItem(value: 'owner', enabled: false, child: Text('Owner')), DropdownMenuItem(value: 'admin', child: Text('Admin')), DropdownMenuItem(value: 'member', child: Text('Member'))],
                              onChanged: (_busy || user.role == 'owner') ? null : (role) { if (role != null && role != user.role) _confirm('تغيير الدور', 'تغيير دور ${user.fullName} إلى $role؟', () => _run(() => ref.read(userManagementRepositoryProvider)!.setRole(user.uid, role))); },
                            ),
                            FilterChip(label: Text(user.isActive ? 'نشط' : 'معطّل'), selected: user.isActive, onSelected: _busy ? null : (active) => _confirm(active ? 'تفعيل الحساب' : 'تعطيل الحساب', 'هل تريد ${active ? 'تفعيل' : 'تعطيل'} حساب ${user.fullName}؟', () => _run(() => ref.read(userManagementRepositoryProvider)!.setActive(user.uid, active)))),
                            OutlinedButton.icon(onPressed: (_busy || user.role == 'owner') ? null : () => _managePermissions(user), icon: const Icon(Icons.tune), label: Text(user.role == 'owner' ? 'صلاحيات كاملة' : 'الصلاحيات')),
                          ]),
                        ]),
                      ),
                    ),
                ],
              ),
            );
            });
          },
        ),
      );

  Future<void> _confirm(String title, String message, Future<void> Function() action) async {
    final confirmed = await showDialog<bool>(context: context, builder: (context) => AlertDialog(title: Text(title), content: Text(message), actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('تأكيد'))]));
    if (confirmed == true) await action();
  }
}

class _PermissionTile extends StatelessWidget {
  const _PermissionTile({required this.permission, required this.current, required this.onChanged, this.locked = false});
  final CodexPermission permission;
  final bool? current;
  final ValueChanged<bool?> onChanged;
  final bool locked;
  @override
  Widget build(BuildContext context) => ListTile(
        dense: true,
        title: Text(permissionKey(permission)),
        subtitle: Text(locked
            ? 'مخصصة للمالك فقط ولا يمكن تفويضها'
            : current == null ? 'افتراضي حسب الدور' : current! ? 'مسموح بتجاوز الدور' : 'ممنوع بتجاوز الدور'),
        trailing: locked
            ? const Icon(Icons.lock_outline)
            : DropdownButton<bool?>(value: current, items: const [DropdownMenuItem(value: null, child: Text('افتراضي')), DropdownMenuItem(value: true, child: Text('سماح')), DropdownMenuItem(value: false, child: Text('منع'))], onChanged: onChanged),
      );
}

class _ErrorPanel extends StatelessWidget {
  const _ErrorPanel({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.cloud_off_outlined, size: 40), const SizedBox(height: 12), Text(message, textAlign: TextAlign.center), const SizedBox(height: 12), OutlinedButton(onPressed: onRetry, child: const Text('إعادة المحاولة'))])));
}
