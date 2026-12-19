import 'package:flutter/material.dart';
import '../../../core/widgets/codex_loading_skeleton.dart';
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
    if (repository == null) throw StateError('تعذر تحميل بيانات الموظفين. حاول مرة أخرى.');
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
      if (password.text.length < 10) {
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

    final confirmed = await showDialog<bool>(context: context, builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: const Text('إنشاء حساب موظف / مدير'),
        content: SizedBox(width: 460, child: SingleChildScrollView(child: Form(key: formKey, child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextFormField(controller: fullName, focusNode: fullNameFocus, textInputAction: TextInputAction.next, onFieldSubmitted: (_) => advanceEmployeeForm(dialogContext, 0), decoration: const InputDecoration(labelText: 'الاسم الكامل'), validator: (v) => v == null || v.trim().length < 2 ? 'اكتب الاسم الكامل' : null),
          TextFormField(controller: username, focusNode: usernameFocus, textInputAction: TextInputAction.next, onFieldSubmitted: (_) => advanceEmployeeForm(dialogContext, 1), decoration: const InputDecoration(labelText: 'اسم المستخدم'), validator: (v) => v == null || !RegExp(r'^[a-zA-Z0-9._-]{3,40}$').hasMatch(v.trim()) ? '3 إلى 40 حرفًا إنجليزيًا أو رقمًا' : null),
          TextFormField(controller: password, focusNode: passwordFocus, obscureText: true, textInputAction: TextInputAction.next, onFieldSubmitted: (_) => advanceEmployeeForm(dialogContext, 2), decoration: const InputDecoration(labelText: 'كلمة المرور (10 أحرف على الأقل)'), validator: (v) => v == null || v.length < 10 ? 'استخدم 10 أحرف على الأقل' : null),
          DropdownButtonFormField<String>(
        value: department,
        decoration: const InputDecoration(labelText: 'القسم الوظيفي'),
        items: const [
          DropdownMenuItem(value: 'sales', child: Text('Sales — المبيعات')),
          DropdownMenuItem(value: 'marketing', child: Text('Marketing — التسويق')),
          DropdownMenuItem(value: 'social', child: Text('Media — الميديا')),
        ],
        onChanged: role == 'admin' ? null : (value) => setDialogState(() => department = value ?? 'sales'),
      ),
          TextFormField(controller: jobTitle, focusNode: jobTitleFocus, textInputAction: TextInputAction.done, onFieldSubmitted: (_) => advanceEmployeeForm(dialogContext, 3), decoration: const InputDecoration(labelText: 'المسمى الوظيفي (اختياري)')), 
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(value: role, decoration: const InputDecoration(labelText: 'الدور'), items: const [DropdownMenuItem(value: 'owner', enabled: false, child: Text('Owner — المالك (إجراء خاص)')), DropdownMenuItem(value: 'admin', child: Text('Admin — مدير')), DropdownMenuItem(value: 'member', child: Text('Employee — موظف'))], onChanged: (v) => setDialogState(() => role = v ?? 'member')),
          const SizedBox(height: 8), const Text('يمكن إنشاء Admin أو Employee. إنشاء Owner محجوز لإجراء إداري آمن منفصل. صلاحيات كل حساب قابلة للتخصيص، والقسم يحدد صلاحيات الموظف الافتراضية.', style: TextStyle(fontSize: 12)),
        ])))),
        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(dialogContext, formKey.currentState?.validate() == true), child: const Text('إنشاء الحساب'))],
      ),
    ));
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
            if (snapshot.hasError) return _ErrorPanel(message: 'تعذر تحميل بيانات الموظفين. حاول مرة أخرى.', onRetry: _refresh);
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
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                        colors: [Color(0xFF2563EB), Color(0xFF173B86), Color(0xFF080A0F)],
                      ),
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(.14),
                                borderRadius: BorderRadius.circular(13),
                              ),
                              child: const Icon(Icons.groups_rounded, color: Colors.white),
                            ),
                            const SizedBox(width: 12),
                            const Expanded(
                              child: Text(
                                'TEAM MANAGEMENT',
                                style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: 1.1),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(.13),
                                borderRadius: BorderRadius.circular(30),
                              ),
                              child: Text(
                                '${users.length} عضو',
                                style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        const Text(
                          'إدارة فريق CODEX',
                          style: TextStyle(color: Colors.white, fontSize: 23, fontWeight: FontWeight.w900),
                        ),
                        const SizedBox(height: 7),
                        const Text(
                          'الحسابات والأدوار وصلاحيات الوصول في مساحة عمل منظمة.',
                          style: TextStyle(color: Color(0xFFE2EAFA), fontSize: 12, height: 1.6),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  LayoutBuilder(builder: (context, constraints) {
                    final columns = constraints.maxWidth >= 620 ? 3 : 2;
                    final width = (constraints.maxWidth - (columns - 1) * 9) / columns;
                    final active = users.where((user) => user.isActive).length;
                    final admins = users.where((user) => user.role == 'admin' || user.role == 'owner').length;
                    Widget metric(String label, int value, IconData icon) => SizedBox(
                      width: width,
                      child: Card(
                        margin: EdgeInsets.zero,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
                          child: Row(
                            children: [
                              Icon(icon, color: const Color(0xFF2563EB), size: 20),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('$value', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
                                    Text(label, style: Theme.of(context).textTheme.bodySmall, overflow: TextOverflow.ellipsis),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                    return Wrap(
                      spacing: 9,
                      runSpacing: 9,
                      children: [
                        metric('إجمالي الفريق', users.length, Icons.groups_outlined),
                        metric('حسابات نشطة', active, Icons.check_circle_outline),
                        metric('إدارة', admins, Icons.admin_panel_settings_outlined),
                      ],
                    );
                  }),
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
                            subtitle: Text(['@${user.username ?? '—'}', if (user.department?.isNotEmpty == true) _departmentLabel(user.department), if (user.jobTitle?.isNotEmpty == true) user.jobTitle!].join('\n')),
                            isThreeLine: true,
                          ),
                          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                            if (user.role == 'member')
                              DropdownButton<String>(
                                value: const ['sales', 'marketing', 'social'].contains(user.department) ? user.department : null,
                                hint: const Text('بدون قسم'),
                                items: const [
                                  DropdownMenuItem(value: 'sales', child: Text('Sales')),
                                  DropdownMenuItem(value: 'marketing', child: Text('Marketing')),
                                  DropdownMenuItem(value: 'social', child: Text('Media')),
                                ],
                                onChanged: _busy ? null : (value) {
                                  if (value != null && value != user.department) {
                                    _confirm('تغيير القسم', 'تغيير قسم ' + user.fullName + ' إلى ' + _departmentLabel(value) + '؟',
                                      () => _run(() => ref.read(userManagementRepositoryProvider)!.setDepartment(user.uid, value)));
                                  }
                                },
                              ),
                            DropdownButton<String>(
                              value: const ['owner', 'admin', 'member'].contains(user.role) ? user.role : 'member',
                              items: const [DropdownMenuItem(value: 'owner', enabled: false, child: Text('Owner')), DropdownMenuItem(value: 'admin', child: Text('Admin — مدير')), DropdownMenuItem(value: 'member', child: Text('Employee — موظف'))],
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
