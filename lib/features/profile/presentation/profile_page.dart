import '../../../core/localization/codex_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/password_security_service.dart';

/// Shared password rule used by the profile form and its regression tests.
bool isValidProfilePassword(String value) =>
    PasswordSecurityService.meetsMinimumStrength(value);

final currentProfileProvider = FutureProvider<Map<String, dynamic>?>((ref) async {
  final client = ref.watch(supabaseClientProvider);
  final uid = client?.auth.currentUser?.id;
  if (client == null || uid == null) return null;
  return await client.from('app_users')
      .select('full_name,username,role,job_title,department,is_active')
      .eq('firebase_uid', uid)
      .maybeSingle();
});

class ProfilePage extends ConsumerStatefulWidget {
  const ProfilePage({super.key});
  @override
  ConsumerState<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends ConsumerState<ProfilePage> {
  final _newPassword = TextEditingController();
  final _displayName = TextEditingController();
  bool _changing = false;
  bool _savingName = false;
  bool _nameInitialized = false;
  @override
  void dispose() { _newPassword.dispose(); _displayName.dispose(); super.dispose(); }

  Future<void> _saveDisplayName() async {
    final value = _displayName.text.trim();
    if (value.length < 2 || value.length > 100) {
      _message('الاسم يجب أن يكون من 2 إلى 100 حرف.');
      return;
    }
    setState(() => _savingName = true);
    try {
      final client = ref.read(supabaseClientProvider);
      if (client == null) throw StateError('خدمة قاعدة البيانات غير متاحة.');
      await client.rpc('update_own_profile_name', params: {'p_full_name': value});
      if (!mounted) return;
      ref.invalidate(currentProfileProvider);
      _message('تم تحديث الاسم الظاهر.');
    } catch (_) {
      // Keep database/RPC details out of user-facing notifications.
      _message('تعذر تحديث الاسم. حاول مرة أخرى، وإذا استمرت المشكلة تواصل مع مسؤول النظام.');
    } finally {
      if (mounted) setState(() => _savingName = false);
    }
  }

  Future<void> _changePassword() async {
    final value = _newPassword.text;
    if (!isValidProfilePassword(value)) {
      _message('كلمة المرور لازم تكون 12 حرف على الأقل.');
      return;
    }
    setState(() => _changing = true);
    try {
      await ref.read(authServiceProvider).updatePassword(value);
      if (!mounted) return;
      _newPassword.clear();
      _message('تم تغيير كلمة المرور');
    } on PasswordSecurityException catch (error) {
      _message(error.message);
    } catch (_) {
      _message('تعذر تغيير كلمة المرور. حاول مرة أخرى.');
    } finally {
      if (mounted) setState(() => _changing = false);
    }
  }

  void _message(String value) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value))); }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(sessionUserProvider).valueOrNull;
    final profile = ref.watch(currentProfileProvider).valueOrNull;
    final username = profile?['username']?.toString() ?? '—';
    final fullName = profile?['full_name']?.toString() ??
        user?.userMetadata?['full_name']?.toString() ?? username;
    final role = codexText(context, switch (profile?['role']?.toString()) {
      'owner' => 'مالك النظام',
      'admin' => 'مدير',
      'member' => 'موظف',
      _ => 'عضو فريق',
    });
    final jobTitle = profile?['job_title']?.toString() ?? '';
    final department = profile?['department']?.toString() ?? '';
    if (!_nameInitialized && fullName != '—') { _displayName.text = fullName; _nameInitialized = true; }
    return Directionality(textDirection: Directionality.of(context), child: Scaffold(
      appBar: AppBar(title: Text(codexText(context, 'الملف الشخصي'))),
      body: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 920), child: ListView(padding: const EdgeInsets.fromLTRB(18, 18, 18, 36), children: [
        _ProfileHero(name: fullName, username: username, role: role, jobTitle: jobTitle, department: department),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Icon(Icons.badge_outlined, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(width: 9),
                  Text(
                    codexText(context, 'الاسم الظاهر'),
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w900),
                  ),
                ]),
                const SizedBox(height: 14),
                TextField(
                  controller: _displayName,
                  maxLength: 100,
                  decoration: InputDecoration(
                    labelText: codexText(context, 'اسم العرض'),
                    border: const OutlineInputBorder(),
                    prefixIcon: const Icon(Icons.person_outline_rounded),
                  ),
                ),
                const SizedBox(height: 4),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: FilledButton.icon(
                    onPressed: _savingName ? null : _saveDisplayName,
                    icon: const Icon(Icons.save_outlined),
                    label: Text(_savingName ? codexText(context, 'جارٍ الحفظ...') : codexText(context, 'حفظ الاسم')),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Icon(Icons.lock_reset_rounded, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(width: 9),
                  Text(
                    codexText(context, 'تغيير كلمة المرور'),
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w900),
                  ),
                ]),
                const SizedBox(height: 14),
                TextField(
                  controller: _newPassword,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: codexText(context, 'كلمة المرور الجديدة (12 حرف على الأقل)'),
                    border: const OutlineInputBorder(),
                    prefixIcon: const Icon(Icons.lock_outline_rounded),
                  ),
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: FilledButton(
                    onPressed: _changing ? null : _changePassword,
                    child: Text(_changing ? codexText(context, 'جارٍ التغيير...') : codexText(context, 'تحديث كلمة المرور')),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: ListTile(
            leading: const Icon(Icons.shield_outlined),
            title: Text(codexText(context, 'حساب مُدار مركزيًا')),
            subtitle: Text(codexText(context, 'لا يوجد تسجيل ذاتي. المدير الرئيسي هو المسؤول عن إنشاء الحسابات وإيقافها وتحديد صلاحياتها.')),
          ),
        ),
        const SizedBox(height: 8), TextButton.icon(onPressed: () => context.pop(), icon: const Icon(Icons.arrow_back), label: Text(codexText(context, 'رجوع'))),
      ]))),
    ));
  }
}


class _ProfileHero extends StatelessWidget {
  const _ProfileHero({required this.name, required this.username, required this.role, required this.jobTitle, required this.department});
  final String name;
  final String username;
  final String role;
  final String jobTitle;
  final String department;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: theme.colorScheme.surface, borderRadius: BorderRadius.circular(22), border: Border.all(color: theme.colorScheme.outlineVariant.withOpacity(.72)), boxShadow: [BoxShadow(color: theme.colorScheme.shadow.withOpacity(.035), blurRadius: 18, offset: const Offset(0, 7))]),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CircleAvatar(radius: 28, backgroundColor: theme.colorScheme.primary.withOpacity(.11),
          child: Icon(Icons.person_outline_rounded, size: 29, color: theme.colorScheme.primary)),
        const SizedBox(width: 15),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('CODEX ACCOUNT', style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.primary, letterSpacing: 1.1, fontWeight: FontWeight.w900)),
          const SizedBox(height: 6),
          Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
          const SizedBox(height: 3),
          Text('@$username', textDirection: TextDirection.ltr, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          const SizedBox(height: 11),
          Wrap(spacing: 7, runSpacing: 7, children: [
            _ProfileTag(label: role, icon: Icons.shield_outlined),
            if (jobTitle.isNotEmpty) _ProfileTag(label: jobTitle, icon: Icons.work_outline_rounded),
            if (department.isNotEmpty) _ProfileTag(label: department, icon: Icons.apartment_rounded),
          ]),
        ])),
      ]),
    );
  }
}
class _ProfileTag extends StatelessWidget {
  const _ProfileTag({required this.label, required this.icon});
  final String label;
  final IconData icon;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(color: theme.colorScheme.surfaceContainerHighest.withOpacity(.55), borderRadius: BorderRadius.circular(30)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 13, color: theme.colorScheme.primary),
        const SizedBox(width: 5),
        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w800)),
      ]),
    );
  }
}
