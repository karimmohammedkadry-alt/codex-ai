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
  bool _signingOut = false;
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
      _message('كلمة المرور لازم تكون 6 أحرف على الأقل.');
      return;
    }
    setState(() => _changing = true);
    try {
      await ref.read(authServiceProvider).updatePassword(value);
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

  Future<void> _signOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(codexText(context, 'تسجيل الخروج')),
        content: Text(codexText(context, 'هل تريد إنهاء جلسة CODEX على هذا الجهاز؟')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(codexText(context, 'إلغاء')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(codexText(context, 'تأكيد الخروج')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _signingOut = true);
    try {
      await ref.read(authServiceProvider).signOut();
      if (mounted) context.go('/login');
    } catch (_) {
      _message('تعذر تسجيل الخروج. حاول مرة أخرى.');
    } finally {
      if (mounted) setState(() => _signingOut = false);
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
        const SizedBox(height: 28),
        Text(codexText(context, 'الاسم الظاهر'), style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        TextField(controller: _displayName, maxLength: 100, decoration: InputDecoration(labelText: codexText(context, 'اسم العرض'), border: OutlineInputBorder(), prefixIcon: Icon(Icons.badge_outlined))),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: _savingName ? null : _saveDisplayName,
          icon: const Icon(Icons.save_outlined),
          label: Text(_savingName ? codexText(context, 'جارٍ الحفظ...') : codexText(context, 'حفظ الاسم')),
        ),
        const SizedBox(height: 24), Text(codexText(context, 'تغيير كلمة المرور'), style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        TextField(controller: _newPassword, obscureText: true, decoration: InputDecoration(labelText: codexText(context, 'كلمة المرور الجديدة (6 أحرف على الأقل)'), border: OutlineInputBorder(), prefixIcon: Icon(Icons.lock_reset))),
        const SizedBox(height: 10), FilledButton(onPressed: _changing ? null : _changePassword, child: Text(_changing ? codexText(context, 'جارٍ التغيير...') : codexText(context, 'تحديث كلمة المرور'))),
        SizedBox(height: 24), Card(child: ListTile(leading: Icon(Icons.shield_outlined), title: Text(codexText(context, 'حساب مُدار مركزيًا')), subtitle: Text(codexText(context, 'لا يوجد تسجيل ذاتي. المدير الرئيسي هو المسؤول عن إنشاء الحسابات وإيقافها وتحديد صلاحياتها.')))),
        const SizedBox(height: 18),
        OutlinedButton.icon(
          onPressed: _signingOut ? null : _signOut,
          icon: const Icon(Icons.logout_rounded),
          label: Text(_signingOut ? codexText(context, 'جارٍ تسجيل الخروج...') : codexText(context, 'تسجيل الخروج')),
          style: OutlinedButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
        ),
        const SizedBox(height: 8), TextButton.icon(onPressed: () => context.pop(), icon: const Icon(Icons.arrow_back), label: Text(codexText(context, 'رجوع'))),
      ]))),
    ));
  }
}


class _ProfileHero extends StatelessWidget {
  const _ProfileHero({
    required this.name,
    required this.username,
    required this.role,
    required this.jobTitle,
    required this.department,
  });

  final String name;
  final String username;
  final String role;
  final String jobTitle;
  final String department;

  @override
  Widget build(BuildContext context) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [Color(0xFF2563EB), Color(0xFF173B86), Color(0xFF080A0F)],
      ),
      borderRadius: BorderRadius.circular(24),
      boxShadow: [
        BoxShadow(color: const Color(0xFF2563EB).withValues(alpha: .14), blurRadius: 22, offset: const Offset(0, 11)),
      ],
    ),
    child: Stack(
      children: [
        PositionedDirectional(
          end: -34,
          top: -48,
          child: Container(
            width: 170,
            height: 170,
            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white.withValues(alpha: .09), width: 1.2)),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .14),
                  borderRadius: BorderRadius.circular(19),
                  border: Border.all(color: Colors.white.withValues(alpha: .17)),
                ),
                child: const Icon(Icons.manage_accounts_rounded, color: Colors.white, size: 34),
              ),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('CODEX ACCOUNT', style: TextStyle(color: Color(0xFFBFD4FF), fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: 1.15)),
                    const SizedBox(height: 7),
                    Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w900, height: 1.2)),
                    const SizedBox(height: 4),
                    Text('@$username', textDirection: TextDirection.ltr, style: const TextStyle(color: Color(0xFFDCE8FF), fontSize: 11, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 9),
                    Wrap(
                      spacing: 7,
                      runSpacing: 6,
                      children: [
                        _ProfileTag(label: role, icon: Icons.shield_outlined),
                        if (jobTitle.isNotEmpty) _ProfileTag(label: jobTitle, icon: Icons.work_outline_rounded),
                        if (department.isNotEmpty) _ProfileTag(label: department, icon: Icons.apartment_rounded),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _ProfileTag extends StatelessWidget {
  const _ProfileTag({required this.label, required this.icon});
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
    decoration: BoxDecoration(color: Colors.white.withValues(alpha: .12), borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.white.withValues(alpha: .12))),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: const Color(0xFFBFD4FF), size: 12),
        const SizedBox(width: 5),
        Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w800))),
      ],
    ),
  );
}
