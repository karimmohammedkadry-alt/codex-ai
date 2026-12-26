import '../../../core/localization/codex_localization.dart';
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/widgets/codex_loading_skeleton.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import '../../../core/security/password_security_service.dart';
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
  List<ManagedUser>? _cachedUsers;
  String? _error;
  bool _busy = false;
  String _searchQuery = '';
  bool? _activeFilter;
  String _roleFilter = 'all';
  String _departmentFilter = 'all';

  @override
  void initState() {
    super.initState();
    _users = _load();
  }

  Future<bool> _canManageUsers() async {
    final policy = await ref.read(accessPolicyProvider.future);
    return policy?.allows(CodexPermission.manageUsers) == true;
  }

  Future<List<ManagedUser>> _load() async {
    if (!await _canManageUsers()) {
      throw StateError('إدارة المستخدمين متاحة لمالك النظام فقط.');
    }
    final repository = ref.read(userManagementRepositoryProvider);
    if (repository == null) throw StateError('تعذر تحميل بيانات الموظفين. حاول مرة أخرى.');
    final users = await repository.listUsers();
    _cachedUsers = users;
    return users;
  }

  Future<void> _refresh() async {
    final next = _load();
    setState(() {
      _error = null;
      _users = next;
    });
    try {
      await next;
    } catch (error) {
      if (mounted) {
        setState(() => _error = 'تعذر تحديث قائمة المستخدمين. القائمة السابقة ما زالت ظاهرة.');
      }
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() { _busy = true; _error = null; });
    try {
      await action();
      await _refresh();
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر تنفيذ العملية. تحقق من البيانات والصلاحيات ثم حاول مرة أخرى.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _createUser() async {
    if (!await _canManageUsers()) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'إدارة المستخدمين متاحة لمالك النظام فقط.'))));
      return;
    }
    final username = TextEditingController();
    final fullName = TextEditingController();
    final password = TextEditingController();
    String department = 'sales';
    final jobTitle = TextEditingController();
    String role = 'member';
    final formKey = GlobalKey<FormState>();
    final fullNameFocus = FocusNode();
    final usernameFocus = FocusNode();
    final passwordFocus = FocusNode();
    final jobTitleFocus = FocusNode();

    void advanceEmployeeForm(BuildContext dialogContext, int currentIndex) {
      // Enter always moves to the first required field that still needs attention.
      if (fullName.text.trim().length < 2) {
        fullNameFocus.requestFocus();
        return;
      }
      if (!RegExp(r'^[a-zA-Z0-9._-]{3,40}$').hasMatch(username.text.trim())) {
        usernameFocus.requestFocus();
        return;
      }
      if (!PasswordSecurityService.meetsMinimumStrength(password.text)) {
        passwordFocus.requestFocus();
        return;
      }
      final focusOrder = [
        fullNameFocus, usernameFocus, passwordFocus, jobTitleFocus,
      ];
      if (currentIndex < focusOrder.length - 1) {
        focusOrder[currentIndex + 1].requestFocus();
      } else if (formKey.currentState?.validate() == true) {
        Navigator.of(dialogContext).pop(true);
      }
    }

    bool passwordVisible = false;
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => Dialog(
          insetPadding: EdgeInsets.symmetric(
            horizontal: MediaQuery.sizeOf(context).width < 600 ? 12 : 24,
            vertical: 16,
          ),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 540,
              maxHeight: MediaQuery.sizeOf(context).height * .88,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                      colors: [Color(0xFF2563EB), Color(0xFF173B86), Color(0xFF080A0F)],
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(.14),
                          borderRadius: BorderRadius.circular(15),
                          border: Border.all(color: Colors.white.withOpacity(.18)),
                        ),
                        child: const Icon(Icons.person_add_alt_1_rounded, color: Colors.white, size: 23),
                      ),
                      const SizedBox(width: 13),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(codexText(context, 'إضافة عضو جديد'), style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900)),
                            SizedBox(height: 4),
                            Text(codexText(context, 'إنشاء حساب وتحديد دوره داخل CODEX'), style: TextStyle(color: Color(0xFFDCE8FF), fontSize: 11)),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(dialogContext, false),
                        icon: const Icon(Icons.close_rounded, color: Colors.white),
                        tooltip: codexText(context, 'إغلاق'),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
                    child: Form(
                      key: formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _FormGroupLabel(title: codexText(context, 'بيانات الحساب'), subtitle: codexText(context, 'البيانات الأساسية لتسجيل الدخول والتعريف بالعضو.')),
                          const SizedBox(height: 11),
                          TextFormField(
                            controller: fullName,
                            focusNode: fullNameFocus,
                            textInputAction: TextInputAction.next,
                            onFieldSubmitted: (_) => advanceEmployeeForm(dialogContext, 0),
                            decoration: InputDecoration(labelText: codexText(context, 'الاسم الكامل'), prefixIcon: Icon(Icons.badge_outlined)),
                            validator: (v) => v == null || v.trim().length < 2 ? 'اكتب الاسم الكامل' : null,
                          ),
                          const SizedBox(height: 10),
                          TextFormField(
                            controller: username,
                            focusNode: usernameFocus,
                            textInputAction: TextInputAction.next,
                            onFieldSubmitted: (_) => advanceEmployeeForm(dialogContext, 1),
                            decoration: InputDecoration(labelText: codexText(context, 'اسم المستخدم'), prefixIcon: Icon(Icons.alternate_email_rounded)),
                            validator: (v) => v == null || !RegExp(r'^[a-zA-Z0-9._-]{3,40}$').hasMatch(v.trim()) ? '3 إلى 40 حرفًا إنجليزيًا أو رقمًا' : null,
                          ),
                          const SizedBox(height: 10),
                          TextFormField(
                            controller: password,
                            focusNode: passwordFocus,
                            obscureText: !passwordVisible,
                            textInputAction: TextInputAction.next,
                            onFieldSubmitted: (_) => advanceEmployeeForm(dialogContext, 2),
                            decoration: InputDecoration(
                              labelText: codexText(context, 'كلمة المرور (4 أحرف على الأقل)'),
                              prefixIcon: const Icon(Icons.lock_outline_rounded),
                              suffixIcon: IconButton(
                                onPressed: () => setDialogState(() => passwordVisible = !passwordVisible),
                                icon: Icon(passwordVisible ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                                tooltip: passwordVisible ? codexText(context, 'إخفاء كلمة المرور') : codexText(context, 'إظهار كلمة المرور'),
                              ),
                            ),
                            validator: (v) => v == null || !PasswordSecurityService.meetsMinimumStrength(v) ? 'استخدم 4 أحرف على الأقل' : null,
                          ),
                          const SizedBox(height: 20),
                          _FormGroupLabel(title: codexText(context, 'الدور والتخصص'), subtitle: codexText(context, 'الدور يحدد مستوى الوصول، والقسم يحدد طبيعة العمل.')),
                          const SizedBox(height: 11),
                          DropdownButtonFormField<String>(
                            value: role,
                            decoration: InputDecoration(labelText: codexText(context, 'الدور داخل النظام'), prefixIcon: Icon(Icons.admin_panel_settings_outlined)),
                            items: [
                              DropdownMenuItem(value: 'owner', enabled: false, child: Text(codexText(context, 'Owner — المالك (إجراء خاص)'))),
                              DropdownMenuItem(value: 'admin', child: Text(codexText(context, 'Admin — مدير'))),
                              DropdownMenuItem(value: 'member', child: Text(codexText(context, 'Employee — موظف'))),
                            ],
                            onChanged: (v) => setDialogState(() => role = v ?? 'member'),
                          ),
                          const SizedBox(height: 10),
                          DropdownButtonFormField<String>(
                            value: department,
                            decoration: InputDecoration(labelText: codexText(context, 'القسم الوظيفي'), prefixIcon: Icon(Icons.apartment_rounded)),
                            items: [
                              DropdownMenuItem(value: 'sales', child: Text(codexText(context, 'Sales — المبيعات'))),
                              DropdownMenuItem(value: 'marketing', child: Text(codexText(context, 'Marketing — التسويق'))),
                              DropdownMenuItem(value: 'social', child: Text(codexText(context, 'Media — الميديا'))),
                            ],
                            onChanged: role == 'admin' ? null : (value) => setDialogState(() => department = value ?? 'sales'),
                          ),
                          const SizedBox(height: 10),
                          TextFormField(
                            controller: jobTitle,
                            focusNode: jobTitleFocus,
                            textInputAction: TextInputAction.done,
                            onFieldSubmitted: (_) => advanceEmployeeForm(dialogContext, 3),
                            decoration: InputDecoration(labelText: codexText(context, 'المسمى الوظيفي (اختياري)'), prefixIcon: Icon(Icons.work_outline_rounded)),
                          ),
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFF2563EB).withOpacity(.065),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: const Color(0xFF2563EB).withOpacity(.13)),
                            ),
                            child: const Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(Icons.info_outline_rounded, color: Color(0xFF2563EB), size: 18),
                                SizedBox(width: 9),
                                Expanded(
                                  child: Text(
                                    'يمكن إنشاء Admin أو Employee. إنشاء Owner محجوز لإجراء إداري آمن منفصل. يمكن تخصيص صلاحيات الحساب بعد إنشائه.',
                                    style: TextStyle(fontSize: 11, height: 1.55),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(dialogContext, false),
                          child: Text(codexText(context, 'إلغاء')),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: FilledButton.icon(
                          onPressed: () => Navigator.pop(dialogContext, formKey.currentState?.validate() == true),
                          icon: const Icon(Icons.check_rounded, size: 18),
                          label: Text(codexText(context, 'إنشاء الحساب')),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (confirmed == true && mounted) {
      await _run(() => ref.read(userManagementRepositoryProvider)!.createUser(
        username: username.text, fullName: fullName.text, password: password.text,
        role: role, department: role == 'member' ? department : null, jobTitle: jobTitle.text,
      ));
    }
    fullNameFocus.dispose(); usernameFocus.dispose(); passwordFocus.dispose(); jobTitleFocus.dispose();
    username.dispose(); fullName.dispose(); password.dispose(); jobTitle.dispose();
  }

  String _departmentLabel(String? value) => switch (value) {
    'sales' => 'Sales',
    'marketing' => 'Marketing',
    'social' => 'Media — الميديا',
    'management' => 'Management',
    _ => value?.isNotEmpty == true ? value! : 'غير محدد',
  };

  Future<void> _managePermissions(ManagedUser user) async {
    if (!await _canManageUsers()) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'لا تملك صلاحية إدارة صلاحيات المستخدمين.'))));
      return;
    }
    final repository = ref.read(userManagementRepositoryProvider)!;
    try {
      final overrides = await repository.getOverrides(user.uid);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: const Color(0xFF2563EB).withOpacity(.10),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.shield_outlined, color: Color(0xFF2563EB)),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text('${codexText(context, 'صلاحيات')} ${user.fullName}', maxLines: 1, overflow: TextOverflow.ellipsis)),
          ],
        ),
          content: SizedBox(
            width: MediaQuery.sizeOf(context).width < 580 ? MediaQuery.sizeOf(context).width * .82 : 520,
            height: MediaQuery.sizeOf(context).height * .62,
            child: ListView(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2563EB).withOpacity(.065),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: const Text(
                    'خصص الوصول لهذا المستخدم. اختيار «افتراضي» يعيد تطبيق الصلاحيات الموروثة من الدور والقسم، بينما السماح أو المنع ينشئ تجاوزًا فرديًا.',
                    style: TextStyle(fontSize: 11, height: 1.55),
                  ),
                ),
                const SizedBox(height: 10),
                for (final permission in CodexPermission.values)
                  if (!permissionKey(permission).startsWith('tickets.'))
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
          actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(codexText(context, 'إغلاق')))],
        ),
      );
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر تحميل الصلاحيات. حاول تحديث الصفحة.');
    }
  }

  Future<void> _managePermissionTemplates({ManagedUser? target}) async {
    if (!await _canManageUsers()) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'لا تملك صلاحية إدارة قوالب الصلاحيات.'))));
      return;
    }
    final repository = ref.read(userManagementRepositoryProvider);
    if (repository == null) return;

    Future<void> editTemplate(PermissionTemplate? existing, StateSetter refresh) async {
      final name = TextEditingController(text: existing?.name ?? '');
      final description = TextEditingController(text: existing?.description ?? '');
      final permissions = <String, bool>{...?existing?.permissions};
      String department = existing?.departmentKey ?? 'all';
      final formKey = GlobalKey<FormState>();
      final saved = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (editorContext) => StatefulBuilder(
          builder: (context, setEditor) => AlertDialog(
            title: Text(existing == null ? codexText(context, 'قالب صلاحيات جديد') : codexText(context, 'تعديل القالب')),
            content: SizedBox(
              width: MediaQuery.sizeOf(context).width < 600 ? MediaQuery.sizeOf(context).width * .82 : 540,
              height: MediaQuery.sizeOf(context).height * .68,
              child: Form(
                key: formKey,
                child: Column(
                  children: [
                    TextFormField(
                      controller: name,
                      maxLength: 80,
                      decoration: InputDecoration(labelText: codexText(context, 'اسم القالب')),
                      validator: (value) => value == null || value.trim().length < 2
                          ? 'الاسم مطلوب (حرفان على الأقل)'
                          : null,
                    ),
                    TextFormField(
                      controller: description,
                      maxLines: 2,
                      decoration: InputDecoration(labelText: codexText(context, 'الوصف')),
                    ),
                    DropdownButtonFormField<String>(
                      value: department,
                      decoration: InputDecoration(labelText: codexText(context, 'نطاق القالب')),
                      items: [
                        DropdownMenuItem(value: 'all', child: Text(codexText(context, 'عام — كل الأقسام'))),
                        DropdownMenuItem(value: 'sales', child: Text('Sales')),
                        DropdownMenuItem(value: 'marketing', child: Text('Marketing')),
                        DropdownMenuItem(value: 'social', child: Text('Media')),
                      ],
                      onChanged: (value) => setEditor(() => department = value ?? 'all'),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(codexText(context, 'لكل صلاحية: موروثة / سماح / منع'),
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                    ),
                    Expanded(
                      child: ListView(
                        children: [
                          for (final permission in CodexPermission.values)
                            if (permission != CodexPermission.manageUsers &&
                                !permissionKey(permission).startsWith('tickets.'))
                              CheckboxListTile(
                                dense: true,
                                tristate: true,
                                value: permissions[permissionKey(permission)],
                                title: Text(_permissionLabel(permission),
                                    style: const TextStyle(fontSize: 11)),
                                subtitle: Text(
                                  permissions.containsKey(permissionKey(permission))
                                      ? (permissions[permissionKey(permission)]! ? 'سماح صريح' : 'منع صريح')
                                      : 'موروثة',
                                  style: const TextStyle(fontSize: 9),
                                ),
                                onChanged: (value) => setEditor(() {
                                  final key = permissionKey(permission);
                                  if (value == null) {
                                    permissions.remove(key);
                                  } else {
                                    permissions[key] = value;
                                  }
                                }),
                              ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(editorContext), child: Text(codexText(context, 'إلغاء'))),
              FilledButton(
                onPressed: () {
                  if (formKey.currentState?.validate() != true) return;
                  Navigator.pop(editorContext, {
                    'name': name.text.trim(),
                    'description': description.text.trim(),
                    'department': department == 'all' ? null : department,
                    'permissions': Map<String, bool>.from(permissions),
                  });
                },
                child: Text(codexText(context, 'حفظ')),
              ),
            ],
          ),
        ),
      );
      name.dispose();
      description.dispose();
      if (saved == null) return;
      await _run(() async {
        if (existing == null) {
          await repository.createPermissionTemplate(
            name: saved['name'] as String,
            description: saved['description'] as String,
            departmentKey: saved['department'] as String?,
            permissions: saved['permissions'] as Map<String, bool>,
          );
        } else {
          await repository.updatePermissionTemplate(
            id: existing.id,
            name: saved['name'] as String,
            description: saved['description'] as String,
            departmentKey: saved['department'] as String?,
            permissions: saved['permissions'] as Map<String, bool>,
          );
        }
      });
      refresh(() {});
    }

    try {
      var templates = await repository.listPermissionTemplates(includeArchived: true);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, refresh) => AlertDialog(
            title: Row(
              children: [
                const Icon(Icons.admin_panel_settings_outlined, color: Color(0xFF2563EB)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(target == null
                      ? 'قوالب الصلاحيات'
                      : 'تطبيق قالب على ' + target.fullName),
                ),
              ],
            ),
            content: SizedBox(
              width: MediaQuery.sizeOf(context).width < 620 ? MediaQuery.sizeOf(context).width * .82 : 560,
              height: MediaQuery.sizeOf(context).height * .62,
              child: Column(
                children: [
                  if (target != null)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF2563EB).withOpacity(.07),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        'الدور: ' + target.role + ' · القسم: ' + (target.department ?? 'عام') +
                        '\nتطبيق القالب لا يمسح الاستثناءات الفردية.',
                        style: const TextStyle(fontSize: 11, height: 1.5),
                      ),
                    ),
                  Expanded(
                    child: templates.isEmpty
                        ? Center(child: Text(codexText(context, 'لا توجد قوالب محفوظة.')))
                        : ListView.separated(
                            itemCount: templates.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 7),
                            itemBuilder: (context, index) {
                              final item = templates[index];
                              final matches = item.departmentKey == null ||
                                  item.departmentKey == target?.department;
                              return Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(13),
                                  border: Border.all(color: Theme.of(context).dividerColor),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(child: Text(item.name,
                                            style: const TextStyle(fontWeight: FontWeight.w800))),
                                        if (!item.isActive)
                                          Padding(
                                            padding: EdgeInsetsDirectional.only(end: 7),
                                            child: Chip(
                                              label: Text(codexText(context, 'مؤرشف'), style: TextStyle(fontSize: 9)),
                                              visualDensity: VisualDensity.compact,
                                              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                            ),
                                          ),
                                        Text(item.permissions.length.toString() + ' ${codexText(context, 'صلاحية')}',
                                            style: Theme.of(context).textTheme.bodySmall),
                                      ],
                                    ),
                                    Text('${codexText(context, 'النطاق')}: ' + (item.departmentKey == null ? codexText(context, 'عام') : codexText(context, item.departmentKey!)),
                                        style: Theme.of(context).textTheme.bodySmall),
                                    if (item.description?.isNotEmpty == true)
                                      Text(item.description!,
                                          style: Theme.of(context).textTheme.bodySmall),
                                    Wrap(
                                      alignment: WrapAlignment.end,
                                      children: [
                                        if (target != null && item.isActive && matches)
                                          TextButton(
                                            onPressed: () async {
                                              Navigator.pop(dialogContext);
                                              await _run(() => repository.applyPermissionTemplate(target.uid, item.id));
                                            },
                                            child: Text(codexText(context, 'تطبيق على المستخدم')),
                                          ),
                                        if (item.isActive)
                                          IconButton(
                                            tooltip: codexText(context, 'تعديل'),
                                            onPressed: () async {
                                              await editTemplate(item, refresh);
                                              templates = await repository.listPermissionTemplates(includeArchived: true);
                                              refresh(() {});
                                            },
                                            icon: const Icon(Icons.edit_outlined, size: 18),
                                          ),
                                        if (item.isActive)
                                          IconButton(
                                            tooltip: codexText(context, 'أرشفة'),
                                            onPressed: () async {
                                              final confirmed = await showDialog<bool>(
                                                context: context,
                                                builder: (confirmContext) => AlertDialog(
                                                  title: Text(codexText(context, 'أرشفة القالب')),
                                                  content: Text('${codexText(context, 'إيقاف القالب')}: ' + item.name + '?'),
                                                  actions: [
                                                    TextButton(onPressed: () => Navigator.pop(confirmContext, false), child: Text(codexText(context, 'إلغاء'))),
                                                    FilledButton(onPressed: () => Navigator.pop(confirmContext, true), child: Text(codexText(context, 'أرشفة'))),
                                                  ],
                                                ),
                                              );
                                              if (confirmed == true) {
                                                await _run(() => repository.archivePermissionTemplate(item.id));
                                                templates = await repository.listPermissionTemplates(includeArchived: true);
                                                refresh(() {});
                                              }
                                            },
                                            icon: const Icon(Icons.archive_outlined, size: 18),
                                          ),
                                      ],
                                    ),
                                    if (target != null && item.isActive && !matches)
                                      Text(codexText(context, 'القالب مخصص لقسم مختلف.'),
                                          textAlign: TextAlign.end,
                                          style: TextStyle(fontSize: 10, color: Colors.orange)),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(codexText(context, 'إغلاق'))),
              if (target != null)
                TextButton(
                  onPressed: () async {
                    Navigator.pop(dialogContext);
                    await _run(() => repository.clearPermissionTemplate(target.uid));
                  },
                  child: Text(codexText(context, 'إزالة القالب'))),
              FilledButton.icon(
                onPressed: () async {
                  await editTemplate(null, refresh);
                  templates = await repository.listPermissionTemplates(includeArchived: true);
                  refresh(() {});
                },
                icon: const Icon(Icons.add_rounded),
                label: Text(codexText(context, 'قالب جديد')),
              ),
            ],
          ),
        ),
      );
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر تحميل قوالب الصلاحيات. تحقق من الاتصال والصلاحيات.');
    }
  }

  void _uiFeedback() {
    HapticFeedback.selectionClick();
    unawaited(SystemSound.play(SystemSoundType.click));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(codexText(context, 'إدارة المستخدمين')),
      actions: [
        IconButton(
          onPressed: _busy ? null : () { _uiFeedback(); _refresh(); },
          icon: const Icon(Icons.refresh_rounded),
          tooltip: codexText(context, 'تحديث'),
        ),
        IconButton(
          onPressed: _busy ? null : () { _uiFeedback(); _managePermissionTemplates(); },
          icon: const Icon(Icons.admin_panel_settings_outlined),
          tooltip: codexText(context, 'قوالب الصلاحيات'),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.only(end: 10),
          child: FilledButton.icon(
            onPressed: _busy ? null : () { _uiFeedback(); _createUser(); },
            icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
            label: Text(codexText(context, 'إضافة مستخدم')),
          ),
        ),
      ],
    ),
    body: FutureBuilder<List<ManagedUser>>(
      future: _users,
      builder: (context, snapshot) {
        // Keep the previous directory visible while a mutation refreshes it.
        if (!snapshot.hasData &&
            _cachedUsers == null &&
            snapshot.connectionState != ConnectionState.done) {
          return const CodexLoadingSkeleton();
        }
        if (!snapshot.hasData && _cachedUsers == null && snapshot.hasError) {
          return _ErrorPanel(
            message: 'تعذر تحميل بيانات الموظفين. حاول مرة أخرى.',
            onRetry: _refresh,
          );
        }
        final users = snapshot.data ?? _cachedUsers ?? const <ManagedUser>[];
        return StatefulBuilder(
          builder: (context, setLocalState) {
            final normalized = _searchQuery.trim().toLowerCase();
            final visibleUsers = users.where((user) {
              final matchesSearch = normalized.isEmpty ||
                  user.fullName.toLowerCase().contains(normalized) ||
                  (user.username?.toLowerCase().contains(normalized) ?? false) ||
                  (user.email?.toLowerCase().contains(normalized) ?? false) ||
                  (user.department?.toLowerCase().contains(normalized) ?? false) ||
                  (user.jobTitle?.toLowerCase().contains(normalized) ?? false) ||
                  user.role.toLowerCase().contains(normalized);
              final matchesRole = _roleFilter == 'all' || user.role == _roleFilter;
              final matchesDepartment = _departmentFilter == 'all' ||
                  user.department == _departmentFilter;
              return matchesSearch &&
                  matchesRole &&
                  matchesDepartment &&
                  (_activeFilter == null || user.isActive == _activeFilter);
            }).toList();

            final activeCount = users.where((u) => u.isActive).length;
            final inactiveCount = users.length - activeCount;
            final ownerCount = users.where((u) => u.role == 'owner').length;
            final adminCount = users.where((u) => u.role == 'admin').length;
            final employeeCount = users.where((u) => u.role == 'member').length;

            return Stack(
              children: [
                RefreshIndicator(
                  onRefresh: _refresh,
                  child: LayoutBuilder(
                    builder: (context, _) => ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 36),
                      children: [
                        const _TeamManagementHero(),
                        const SizedBox(height: 16),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final columns = constraints.maxWidth >= 980
                                ? 5
                                : constraints.maxWidth >= 600 ? 3 : 2;
                            final gap = 9.0;
                            final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
                            return Wrap(
                              spacing: gap,
                              runSpacing: gap,
                              children: [
                                SizedBox(width: width, child: _TeamMetric(
                                  label: 'إجمالي الفريق',
                                  value: users.length,
                                  icon: Icons.groups_2_rounded,
                                  accent: const Color(0xFF2563EB),
                                )),
                                SizedBox(width: width, child: _TeamMetric(
                                  label: 'حسابات نشطة',
                                  value: activeCount,
                                  icon: Icons.verified_user_rounded,
                                  accent: const Color(0xFF15966A),
                                )),
                                SizedBox(width: width, child: _TeamMetric(
                                  label: 'حسابات موقوفة',
                                  value: inactiveCount,
                                  icon: Icons.person_off_rounded,
                                  accent: const Color(0xFFD97706),
                                )),
                                SizedBox(width: width, child: _TeamMetric(
                                  label: 'مديرون',
                                  value: adminCount + ownerCount,
                                  icon: Icons.admin_panel_settings_rounded,
                                  accent: const Color(0xFF7656D6),
                                )),
                                SizedBox(width: width, child: _TeamMetric(
                                  label: 'موظفون',
                                  value: employeeCount,
                                  icon: Icons.badge_rounded,
                                  accent: const Color(0xFF0891B2),
                                )),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 20),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'دليل أعضاء الفريق',
                                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            AnimatedSwitcher(
                              duration: const Duration(milliseconds: 260),
                              transitionBuilder: (child, animation) => FadeTransition(
                                opacity: animation,
                                child: ScaleTransition(scale: animation, child: child),
                              ),
                              child: Text(
                                '${visibleUsers.length} نتيجة',
                                key: ValueKey(visibleUsers.length),
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: const Color(0xFF2563EB),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.surface,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: Theme.of(context).dividerColor.withOpacity(.8)),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF10264A).withOpacity(.035),
                                blurRadius: 22,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          child: Column(
                            children: [
                              TextField(
                                onChanged: (value) => setLocalState(() => _searchQuery = value),
                                decoration: InputDecoration(
                                  hintText: codexText(context, 'ابحث بالاسم أو البريد أو اسم المستخدم أو الوظيفة...'),
                                  prefixIcon: const Icon(Icons.search_rounded),
                                  suffixIcon: _searchQuery.isEmpty ? null : IconButton(
                                    onPressed: () {
                                      _uiFeedback();
                                      setLocalState(() => _searchQuery = '');
                                    },
                                    icon: const Icon(Icons.close_rounded),
                                    tooltip: codexText(context, 'مسح البحث'),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: [
                                    _TeamFilterChip(
                                      label: 'كل الحسابات',
                                      selected: _activeFilter == null,
                                      onTap: () { _uiFeedback(); setLocalState(() => _activeFilter = null); },
                                    ),
                                    _TeamFilterChip(
                                      label: 'نشط',
                                      selected: _activeFilter == true,
                                      color: const Color(0xFF15966A),
                                      onTap: () { _uiFeedback(); setLocalState(() => _activeFilter = true); },
                                    ),
                                    _TeamFilterChip(
                                      label: 'موقوف',
                                      selected: _activeFilter == false,
                                      color: const Color(0xFFD97706),
                                      onTap: () { _uiFeedback(); setLocalState(() => _activeFilter = false); },
                                    ),
                                    const SizedBox(width: 8),
                                    Container(width: 1, height: 28, color: Theme.of(context).dividerColor),
                                    const SizedBox(width: 8),
                                    _TeamFilterChip(
                                      label: 'كل الأدوار',
                                      selected: _roleFilter == 'all',
                                      onTap: () { _uiFeedback(); setLocalState(() => _roleFilter = 'all'); },
                                    ),
                                    _TeamFilterChip(
                                      label: 'Owner',
                                      selected: _roleFilter == 'owner',
                                      onTap: () { _uiFeedback(); setLocalState(() => _roleFilter = 'owner'); },
                                    ),
                                    _TeamFilterChip(
                                      label: 'Admin',
                                      selected: _roleFilter == 'admin',
                                      onTap: () { _uiFeedback(); setLocalState(() => _roleFilter = 'admin'); },
                                    ),
                                    _TeamFilterChip(
                                      label: 'Employee',
                                      selected: _roleFilter == 'member',
                                      onTap: () { _uiFeedback(); setLocalState(() => _roleFilter = 'member'); },
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Icon(Icons.apartment_rounded, size: 17, color: Theme.of(context).colorScheme.onSurfaceVariant),
                                  const SizedBox(width: 7),
                                  Text('${codexText(context, 'القسم')}: ', style: Theme.of(context).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w800)),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: DropdownButtonHideUnderline(
                                      child: DropdownButton<String>(
                                        isExpanded: true,
                                        value: _departmentFilter,
                                        items: [
                                          DropdownMenuItem(value: 'all', child: Text(codexText(context, 'كل الأقسام'))),
                                          DropdownMenuItem(value: 'sales', child: Text(codexText(context, 'Sales — المبيعات'))),
                                          DropdownMenuItem(value: 'marketing', child: Text(codexText(context, 'Marketing — التسويق'))),
                                          DropdownMenuItem(value: 'social', child: Text(codexText(context, 'Media — الميديا'))),
                                          DropdownMenuItem(value: 'management', child: Text(codexText(context, 'Management — الإدارة'))),
                                        ],
                                        onChanged: (value) {
                                          if (value == null) return;
                                          _uiFeedback();
                                          setLocalState(() => _departmentFilter = value);
                                        },
                                      ),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () {
                                      _uiFeedback();
                                      setLocalState(() {
                                        _searchQuery = '';
                                        _activeFilter = null;
                                        _roleFilter = 'all';
                                        _departmentFilter = 'all';
                                      });
                                    },
                                    child: Text(codexText(context, 'إعادة ضبط')),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        if (visibleUsers.isEmpty)
                          const _TeamEmptyState()
                        else
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final columns = constraints.maxWidth >= 1120
                                  ? 3
                                  : constraints.maxWidth >= 720 ? 2 : 1;
                              final gap = 12.0;
                              final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
                              return Wrap(
                                spacing: gap,
                                runSpacing: gap,
                                children: [
                                  for (var i = 0; i < visibleUsers.length; i++)
                                    SizedBox(
                                      width: width,
                                      child: _ManagedUserCard(
                                        user: visibleUsers[i],
                                        index: i,
                                        departmentLabel: _departmentLabel(visibleUsers[i].department),
                                        busy: _busy,
                                        onDepartmentChanged: (value) {
                                          if (value == null || value == visibleUsers[i].department) return;
                                          _uiFeedback();
                                          _confirm(
                                            'تغيير القسم',
                                            'تغيير قسم ${visibleUsers[i].fullName} إلى ${_departmentLabel(value)}؟',
                                            () => _run(() => ref.read(userManagementRepositoryProvider)!.setDepartment(visibleUsers[i].uid, value)),
                                          );
                                        },
                                        onRoleChanged: (role) {
                                          if (role == null || role == visibleUsers[i].role || visibleUsers[i].role == 'owner') return;
                                          _uiFeedback();
                                          _confirm(
                                            'تغيير الدور',
                                            'تغيير دور ${visibleUsers[i].fullName} إلى $role؟',
                                            () => _run(() => ref.read(userManagementRepositoryProvider)!.setRole(visibleUsers[i].uid, role)),
                                          );
                                        },
                                        onActiveChanged: (active) {
                                          _uiFeedback();
                                          _confirm(
                                            active ? 'تفعيل الحساب' : 'تعطيل الحساب',
                                            'هل تريد ${active ? 'تفعيل' : 'تعطيل'} حساب ${visibleUsers[i].fullName}؟',
                                            () => _run(() => ref.read(userManagementRepositoryProvider)!.setActive(visibleUsers[i].uid, active)),
                                          );
                                        },
                                        onDelete: () {
                                          _uiFeedback();
                                          _confirm(
                                            'حذف الحساب',
                                            'سيتم إخفاء حساب ${visibleUsers[i].fullName} وإيقافه وإلغاء جلساته. سجلاته المرتبطة بالمهام والعملاء والفواتير ستظل محفوظة.',
                                            () => _run(() => ref.read(userManagementRepositoryProvider)!.deleteUser(visibleUsers[i].uid)),
                                          );
                                        },
                                        onPermissions: () {
                                          _uiFeedback();
                                          _managePermissions(visibleUsers[i]);
                                        },
                                        onTemplates: () {
                                          _uiFeedback();
                                          _managePermissionTemplates(target: visibleUsers[i]);
                                        },
                                      ),
                                    ),
                                ],
                              );
                            },
                          ),
                        if (_error != null) ...[
                          const SizedBox(height: 12),
                          _ErrorPanel(message: _error!, onRetry: () => setState(() => _error = null)),
                        ],
                      ],
                    ),
                  ),
                ),
                if (_busy)
                  const Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: LinearProgressIndicator(minHeight: 3),
                  ),
              ],
            );
          },
        );
      },
    ),
  );

  Future<void> _confirm(String title, String message, Future<void> Function() action) async {
    final confirmed = await showDialog<bool>(context: context, builder: (context) => AlertDialog(title: Text(codexText(context, title)), content: Text(codexText(context, message)), actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: Text(codexText(context, 'إلغاء'))), FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(codexText(context, 'تأكيد')))]));
    if (confirmed == true) await action();
  }
}

String _permissionLabel(CodexPermission permission) {
  final parts = permissionKey(permission).split('.');
  const scopes = {
    'home': 'الرئيسية',
    'clients': 'العملاء',
    'targets': 'الأهداف',
    'crm': 'CRM',
    'tasks': 'المهام',
    'projects': 'المشروعات',
    'team': 'الفريق',
    'users': 'المستخدمين',
    'reports': 'التقارير',
    'settings': 'الإعدادات',
    'notifications': 'الإشعارات',
    'audit': 'التدقيق',
    'messages': 'الرسائل',
    'chat': 'المحادثات',
    'erp': 'ERP',
    'social': 'السوشيال',
    'finance': 'المالية',
    'subscriptions': 'الاشتراكات',
    'attendance': 'الحضور',
    'contracts': 'العقود',
    'knowledge': 'قاعدة المعرفة',
    'automation': 'الأتمتة',
    'ai': 'الذكاء الاصطناعي',
    'integrations': 'التكاملات',
    'phases': 'مراحل المشروعات',
    'qa': 'الجودة',
    'bugs': 'الأخطاء',
    'deployments': 'النشر',
    'sales': 'المبيعات',
    'infrastructure': 'البنية التحتية',
    'whatsapp': 'واتساب',
  };
  const actions = {
    'view': 'عرض',
    'view_all': 'عرض الكل',
    'manage': 'إدارة',
    'manage_team': 'إدارة الفريق',
    'delete': 'حذف',
    'delete_crm': 'حذف',
    'export_all': 'تصدير الكل',
    'import': 'استيراد',
    'assign': 'إسناد',
    'update_assigned': 'تحديث العناصر المسندة',
    'team_announce': 'إرسال إعلانات الفريق',
    'create': 'إنشاء',
    'edit': 'تعديل',
    'schedule': 'جدولة',
    'publish': 'تسجيل النشر',
    'generate_weekly': 'إنشاء التقرير الأسبوعي',
    'owner_weekly': 'عرض تقارير المالك',
  };
  if (parts.length != 2) return permissionKey(permission);
  final action = actions[parts[1]] ?? parts[1].replaceAll('_', ' ');
  final scope = scopes[parts[0]] ?? parts[0];
  return '$action $scope';
}

class _PermissionTile extends StatelessWidget {
  const _PermissionTile({
    required this.permission,
    required this.current,
    required this.onChanged,
    this.locked = false,
  });
  final CodexPermission permission;
  final bool? current;
  final ValueChanged<bool?> onChanged;
  final bool locked;

  @override
  Widget build(BuildContext context) {
    final allowed = current == true;
    final denied = current == false;
    final accent = locked
        ? const Color(0xFF7656D6)
        : allowed
            ? const Color(0xFF15966A)
            : denied
                ? const Color(0xFFD97706)
                : const Color(0xFF64748B);
    final status = locked
        ? 'صلاحية محمية للمالك'
        : allowed
            ? 'سماح مخصص لهذا المستخدم'
            : denied
                ? 'منع مخصص لهذا المستخدم'
                : 'يتبع الصلاحيات الافتراضية للدور';
    return Container(
      margin: const EdgeInsets.only(bottom: 7),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withOpacity(.16)),
      ),
      child: ListTile(
        dense: true,
        contentPadding: const EdgeInsetsDirectional.fromSTEB(12, 3, 9, 3),
        leading: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: accent.withOpacity(.10),
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(
            locked ? Icons.lock_rounded : allowed ? Icons.check_rounded : denied ? Icons.block_rounded : Icons.tune_rounded,
            color: accent,
            size: 17,
          ),
        ),
        title: Text(
          _permissionLabel(permission),
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900),
        ),
        subtitle: Text(
          status,
          style: TextStyle(fontSize: 9, color: accent, fontWeight: FontWeight.w700),
        ),
        trailing: locked
            ? const Icon(Icons.shield_rounded, color: Color(0xFF7656D6), size: 19)
            : DropdownButton<bool?>(
                value: current,
                borderRadius: BorderRadius.circular(12),
                items: [
                  DropdownMenuItem(value: null, child: Text(codexText(context, 'افتراضي'))),
                  DropdownMenuItem(value: true, child: Text(codexText(context, 'سماح'))),
                  DropdownMenuItem(value: false, child: Text(codexText(context, 'منع'))),
                ],
                onChanged: onChanged,
              ),
      ),
    );
  }
}

class _ErrorPanel extends StatelessWidget {
  const _ErrorPanel({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.cloud_off_outlined, size: 40), const SizedBox(height: 12), Text(message, textAlign: TextAlign.center), const SizedBox(height: 12), OutlinedButton(onPressed: onRetry, child: Text(codexText(context, 'إعادة المحاولة')))])));
}



class _TeamManagementHero extends StatefulWidget {
  const _TeamManagementHero();

  @override
  State<_TeamManagementHero> createState() => _TeamManagementHeroState();
}

class _TeamManagementHeroState extends State<_TeamManagementHero>
    with SingleTickerProviderStateMixin {
  late final AnimationController _orbit = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 22),
  )..repeat();

  @override
  void dispose() {
    _orbit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    return Container(
    clipBehavior: Clip.antiAlias,
    padding: const EdgeInsets.all(22),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [Color(0xFF2563EB), Color(0xFF173B86), Color(0xFF080A0F)],
        stops: [0, .56, 1],
      ),
      borderRadius: BorderRadius.circular(26),
      boxShadow: [
        BoxShadow(
          color: const Color(0xFF2563EB).withOpacity(.19),
          blurRadius: 34,
          offset: const Offset(0, 16),
        ),
      ],
    ),
    child: Stack(
      children: [
        Positioned(
          top: -95,
          left: -55,
          child: Container(
            width: 230,
            height: 230,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white.withOpacity(.07), width: 1.2),
            ),
          ),
        ),
        Positioned(
          top: -52,
          left: 8,
          child: Container(
            width: 145,
            height: 145,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white.withOpacity(.06), width: 1),
            ),
          ),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              flex: 6,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(.12),
                          borderRadius: BorderRadius.circular(30),
                          border: Border.all(color: Colors.white.withOpacity(.16)),
                        ),
                        child: const Text(
                          'CODEX  /  PEOPLE OPERATIONS',
                          style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: 1.1),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 17),
                  Text(codexText(context, 'إدارة المستخدمين'),
                    style: TextStyle(color: Colors.white, fontSize: 26, height: 1.2, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'مركز موحّد لإدارة الحسابات والأدوار والفرق والصلاحيات، بتجربة واضحة تمنحك تحكمًا كاملًا.',
                    style: TextStyle(color: Color(0xFFDCE8FF), fontSize: 12, height: 1.7),
                  ),
                  const SizedBox(height: 17),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: const [
                      _HeroCapability(icon: Icons.shield_outlined, label: 'تحكم بالصلاحيات'),
                      _HeroCapability(icon: Icons.hub_outlined, label: 'إدارة الأدوار'),
                      _HeroCapability(icon: Icons.bolt_rounded, label: 'إدارة سريعة'),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              flex: 4,
              child: SizedBox(
                height: 150,
                child: TickerMode(
                  enabled: !reduceMotion,
                  child: AnimatedBuilder(
                  animation: _orbit,
                  builder: (context, child) {
                    final angle = _orbit.value * math.pi * 2;
                    return Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.identity()
                        ..setEntry(3, 2, .0018)
                        ..rotateY(math.sin(angle) * .16)
                        ..rotateX(math.cos(angle) * .10)
                        ..rotateZ(math.sin(angle * .5) * .035),
                      child: child,
                    );
                  },
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Container(
                        width: 126,
                        height: 126,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white.withOpacity(.20), width: 1.2),
                          boxShadow: [
                            BoxShadow(color: const Color(0xFF55A5FF).withOpacity(.20), blurRadius: 35, spreadRadius: 4),
                          ],
                        ),
                      ),
                      Transform.rotate(
                        angle: -.45,
                        child: Container(
                          width: 112,
                          height: 45,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(100),
                            border: Border.all(color: const Color(0xFFB7D5FF).withOpacity(.60), width: 1.2),
                          ),
                        ),
                      ),
                      Transform.rotate(
                        angle: .75,
                        child: Container(
                          width: 112,
                          height: 45,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(100),
                            border: Border.all(color: Colors.white.withOpacity(.28), width: 1),
                          ),
                        ),
                      ),
                      Container(
                        width: 76,
                        height: 76,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xFF83B8FF), Color(0xFF2563EB), Color(0xFF102B65)],
                          ),
                          border: Border.all(color: Colors.white.withOpacity(.65), width: 1.5),
                          boxShadow: [
                            BoxShadow(color: const Color(0xFF64A9FF).withOpacity(.48), blurRadius: 24, spreadRadius: 1),
                            const BoxShadow(color: Color(0x66000000), blurRadius: 20, offset: Offset(0, 12)),
                          ],
                        ),
                        child: const Icon(Icons.groups_rounded, color: Colors.white, size: 34),
                      ),
                      const Positioned(
                        top: 8,
                        right: 14,
                        child: _OrbitNode(icon: Icons.shield_rounded),
                      ),
                      const Positioned(
                        bottom: 12,
                        left: 13,
                        child: _OrbitNode(icon: Icons.person_rounded),
                      ),
                    ],
                  ),
                  ),
                  ),
                ),
              ),
          ],
        ),
      ],
    ),
  );
  }
}

class _HeroCapability extends StatelessWidget {
  const _HeroCapability({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
    decoration: BoxDecoration(
      color: Colors.white.withOpacity(.10),
      borderRadius: BorderRadius.circular(30),
      border: Border.all(color: Colors.white.withOpacity(.13)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: const Color(0xFFBBD7FF), size: 13),
        const SizedBox(width: 5),
        Text(label, style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w700)),
      ],
    ),
  );
}

class _OrbitNode extends StatelessWidget {
  const _OrbitNode({required this.icon});
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    width: 30,
    height: 30,
    decoration: BoxDecoration(
      color: const Color(0xFF17458F),
      shape: BoxShape.circle,
      border: Border.all(color: Colors.white.withOpacity(.65)),
      boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 12, offset: Offset(0, 5))],
    ),
    child: Icon(icon, color: Colors.white, size: 15),
  );
}

class _TeamMetric extends StatelessWidget {
  const _TeamMetric({
    required this.label,
    required this.value,
    required this.icon,
    required this.accent,
  });
  final String label;
  final int value;
  final IconData icon;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    return TweenAnimationBuilder<double>(
    tween: Tween(begin: reduceMotion ? 1 : .86, end: 1),
    duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 520),
    curve: Curves.easeOutBack,
    builder: (context, scale, child) => Transform.scale(scale: scale, child: child),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Theme.of(context).dividerColor.withOpacity(.8)),
        boxShadow: [
          BoxShadow(color: accent.withOpacity(.07), blurRadius: 18, offset: const Offset(0, 7)),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: accent.withOpacity(.10),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(icon, color: accent, size: 20),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  transitionBuilder: (child, animation) => SlideTransition(
                    position: Tween<Offset>(begin: const Offset(0, .35), end: Offset.zero).animate(animation),
                    child: FadeTransition(opacity: animation, child: child),
                  ),
                  child: Text(
                    '$value',
                    key: ValueKey(value),
                    style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900, height: 1.05),
                  ),
                ),
                const SizedBox(height: 4),
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 9, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        ],
      ),
    ),
  );
  }
}

class _TeamFilterChip extends StatelessWidget {
  const _TeamFilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.color,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final accent = color ?? const Color(0xFF2563EB);
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 6),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: selected ? accent.withOpacity(.10) : Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: selected ? accent.withOpacity(.45) : Theme.of(context).dividerColor),
          boxShadow: selected ? [BoxShadow(color: accent.withOpacity(.08), blurRadius: 10, offset: const Offset(0, 3))] : [],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(30),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (selected) ...[
                    Icon(Icons.check_rounded, size: 13, color: accent),
                    const SizedBox(width: 4),
                  ],
                  Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: selected ? accent : Theme.of(context).colorScheme.onSurfaceVariant)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ManagedUserCard extends StatefulWidget {
  const _ManagedUserCard({
    required this.user,
    required this.index,
    required this.departmentLabel,
    required this.busy,
    required this.onDepartmentChanged,
    required this.onRoleChanged,
    required this.onActiveChanged,
    required this.onDelete,
    required this.onPermissions,
    required this.onTemplates,
  });
  final ManagedUser user;
  final int index;
  final String departmentLabel;
  final bool busy;
  final ValueChanged<String?> onDepartmentChanged;
  final ValueChanged<String?> onRoleChanged;
  final ValueChanged<bool> onActiveChanged;
  final VoidCallback onDelete;
  final VoidCallback onPermissions;
  final VoidCallback onTemplates;

  @override
  State<_ManagedUserCard> createState() => _ManagedUserCardState();
}

class _ManagedUserCardState extends State<_ManagedUserCard> {
  bool _hovered = false;

  Color get _roleColor => switch (widget.user.role) {
    'owner' => const Color(0xFF7656D6),
    'admin' => const Color(0xFF2563EB),
    _ => const Color(0xFF0891B2),
  };

  String get _roleLabel => switch (widget.user.role) {
    'owner' => 'OWNER · المالك',
    'admin' => 'ADMIN · مدير',
    _ => 'EMPLOYEE · موظف',
  };

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final user = widget.user;
    final templateMismatch = user.assignedTemplateDepartment != null &&
        user.assignedTemplateDepartment != user.department;
    final templateStatus = user.assignedTemplateName == null
        ? null
        : templateMismatch
            ? ' · غير متوافق'
            : user.assignedTemplateActive == false
                ? ' · مؤرشف'
                : '';
    final trimmedName = user.fullName.trim();
    final initials = trimmedName.isEmpty ? '?' : trimmedName.substring(0, 1).toUpperCase();
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: reduceMotion
          ? Duration.zero
          : Duration(milliseconds: 360 + math.min(widget.index, 10).toInt() * 35),
      curve: Curves.easeOutCubic,
      builder: (context, progress, child) => Opacity(
        opacity: progress,
        child: Transform.translate(offset: Offset(0, (1 - progress) * 18), child: child),
      ),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: AnimatedContainer(
          duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          transformAlignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, .0012)
            ..translate(0.0, _hovered && !reduceMotion ? -4.0 : 0.0)
            ..rotateX(_hovered && !reduceMotion ? .012 : 0)
            ..rotateY(_hovered && !reduceMotion ? -.012 : 0),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(21),
            border: Border.all(
              color: _hovered ? const Color(0xFF7AAEFF).withOpacity(.75) : Theme.of(context).dividerColor.withOpacity(.9),
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF183B70).withOpacity(_hovered ? .12 : .045),
                blurRadius: _hovered ? 28 : 15,
                offset: Offset(0, _hovered ? 13 : 6),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(21),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  height: 4,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [ _roleColor.withOpacity(.45), _roleColor, const Color(0xFF7CB8FF) ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 13),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [_roleColor.withOpacity(.95), _roleColor.withOpacity(.58)],
                              ),
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: [BoxShadow(color: _roleColor.withOpacity(.22), blurRadius: 14, offset: const Offset(0, 6))],
                            ),
                            child: Center(
                              child: Text(initials, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
                            ),
                          ),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(user.fullName, maxLines: 1, overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
                                const SizedBox(height: 3),
                                Text('@${user.username ?? '—'}', maxLines: 1, overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: const Color(0xFF64748B), fontSize: 10)),
                                if (user.email?.isNotEmpty == true) ...[
                                  const SizedBox(height: 2),
                                  Text(user.email!, maxLines: 1, overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 9)),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                            decoration: BoxDecoration(
                              color: user.isActive ? const Color(0xFF15966A).withOpacity(.10) : const Color(0xFFD97706).withOpacity(.11),
                              borderRadius: BorderRadius.circular(30),
                              border: Border.all(color: user.isActive ? const Color(0xFF15966A).withOpacity(.2) : const Color(0xFFD97706).withOpacity(.2)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(width: 6, height: 6, decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: user.isActive ? const Color(0xFF15966A) : const Color(0xFFD97706),
                                )),
                                const SizedBox(width: 5),
                                Text(user.isActive ? codexText(context, 'نشط') : codexText(context, 'موقوف'),
                                  style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900,
                                    color: user.isActive ? const Color(0xFF12805B) : const Color(0xFFB45309))),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 13),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          _UserInfoPill(label: _roleLabel, color: _roleColor, icon: Icons.verified_user_outlined),
                          if (user.department?.isNotEmpty == true)
                            _UserInfoPill(label: widget.departmentLabel, color: const Color(0xFF64748B), icon: Icons.apartment_rounded),
                          if (user.assignedTemplateName != null)
                            _UserInfoPill(
                              label: 'قالب: ' + user.assignedTemplateName! + templateStatus!,
                              color: templateMismatch || user.assignedTemplateActive == false
                                  ? const Color(0xFFD97706)
                                  : const Color(0xFF2563EB),
                              icon: templateMismatch || user.assignedTemplateActive == false
                                  ? Icons.warning_amber_rounded
                                  : Icons.admin_panel_settings_outlined,
                            ),
                          if (user.jobTitle?.isNotEmpty == true)
                            _UserInfoPill(label: user.jobTitle!, color: const Color(0xFF64748B), icon: Icons.work_outline_rounded),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Container(height: 1, color: Theme.of(context).dividerColor.withOpacity(.75)),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: Text(codexText(context, 'إدارة الحساب'), style: Theme.of(context).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w900)),
                          ),
                          if (user.role != 'owner')
                            TextButton.icon(
                              onPressed: widget.busy ? null : widget.onTemplates,
                              icon: const Icon(Icons.admin_panel_settings_outlined, size: 15),
                              label: Text(codexText(context, 'القالب')),
                              style: TextButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 8)),
                            ),
                            if (user.role != 'owner')
                              TextButton.icon(
                                onPressed: widget.busy ? null : widget.onPermissions,
                                icon: const Icon(Icons.tune_rounded, size: 15),
                                label: Text(codexText(context, 'الصلاحيات')),
                                style: TextButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 8)),
                              ),
                        ],
                      ),
                      if (user.role != 'owner')
                        Wrap(
                          spacing: 7,
                          runSpacing: 7,
                          children: [
                            SizedBox(
                              height: 38,
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  value: const ['admin', 'member'].contains(user.role) ? user.role : 'member',
                                  borderRadius: BorderRadius.circular(12),
                                  items: [
                                    DropdownMenuItem(value: 'admin', child: Text('Admin')),
                                    DropdownMenuItem(value: 'member', child: Text('Employee')),
                                  ],
                                  onChanged: widget.busy ? null : widget.onRoleChanged,
                                ),
                              ),
                            ),
                            if (user.role == 'member')
                              SizedBox(
                                height: 38,
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<String>(
                                    value: const ['sales', 'marketing', 'social'].contains(user.department) ? user.department : null,
                                    hint: Text(codexText(context, 'القسم')),
                                    borderRadius: BorderRadius.circular(12),
                                    items: [
                                      DropdownMenuItem(value: 'sales', child: Text('Sales')),
                                      DropdownMenuItem(value: 'marketing', child: Text('Marketing')),
                                      DropdownMenuItem(value: 'social', child: Text('Media')),
                                    ],
                                    onChanged: widget.busy ? null : widget.onDepartmentChanged,
                                  ),
                                ),
                              ),
                            OutlinedButton.icon(
                              onPressed: widget.busy ? null : () => widget.onActiveChanged(!user.isActive),
                              icon: Icon(user.isActive ? Icons.pause_circle_outline_rounded : Icons.play_circle_outline_rounded, size: 16),
                              label: Text(user.isActive ? codexText(context, 'إيقاف') : codexText(context, 'تفعيل')),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 38),
                                padding: const EdgeInsets.symmetric(horizontal: 10),
                                foregroundColor: user.isActive ? const Color(0xFFB45309) : const Color(0xFF12805B),
                              ),
                            ),
                            OutlinedButton.icon(
                              onPressed: widget.busy ? null : widget.onDelete,
                              icon: const Icon(Icons.delete_outline_rounded, size: 16),
                              label: Text(codexText(context, 'حذف')),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 38),
                                padding: const EdgeInsets.symmetric(horizontal: 10),
                                foregroundColor: const Color(0xFFB42318),
                              ),
                            ),
                          ],
                        )
                      else
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFF7656D6).withOpacity(.07),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.lock_rounded, size: 15, color: Color(0xFF7656D6)),
                              SizedBox(width: 7),
                              Expanded(child: Text(codexText(context, 'حساب المالك محمي ولا يمكن تعديل دوره من هنا.'), style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700))),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _UserInfoPill extends StatelessWidget {
  const _UserInfoPill({required this.label, required this.color, required this.icon});
  final String label;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
    decoration: BoxDecoration(
      color: color.withOpacity(.075),
      borderRadius: BorderRadius.circular(30),
      border: Border.all(color: color.withOpacity(.12)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 11, color: color),
        const SizedBox(width: 4),
        Text(label, style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: color)),
      ],
    ),
  );
}

class _TeamEmptyState extends StatelessWidget {
  const _TeamEmptyState();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 38, horizontal: 20),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: Theme.of(context).dividerColor),
    ),
    child: Column(
      children: [
        Container(
          width: 66,
          height: 66,
          decoration: BoxDecoration(color: const Color(0xFF2563EB).withOpacity(.09), shape: BoxShape.circle),
          child: const Icon(Icons.person_search_rounded, color: Color(0xFF2563EB), size: 30),
        ),
        const SizedBox(height: 12),
        Text(codexText(context, 'لا توجد نتائج مطابقة'), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
        const SizedBox(height: 5),
        Text(codexText(context, 'جرّب تغيير كلمات البحث أو خيارات التصفية.'), style: Theme.of(context).textTheme.bodySmall),
      ],
    ),
  );
}

class _FormGroupLabel extends StatelessWidget {
  const _FormGroupLabel({required this.title, required this.subtitle});
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
      const SizedBox(height: 3),
      Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
    ],
  );
}
