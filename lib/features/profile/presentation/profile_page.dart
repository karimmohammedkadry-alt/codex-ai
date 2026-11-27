import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/providers/core_providers.dart';

class ProfilePage extends ConsumerStatefulWidget {
  const ProfilePage({super.key});
  @override
  ConsumerState<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends ConsumerState<ProfilePage> {
  final _newPassword = TextEditingController();
  bool _changing = false;
  @override
  void dispose() { _newPassword.dispose(); super.dispose(); }

  Future<void> _changePassword() async {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final value = _newPassword.text;
    if (value.length < 10) { _message(isArabic ? 'كلمة المرور الجديدة يجب ألا تقل عن 10 أحرف' : 'Password must be at least 10 characters'); return; }
    setState(() => _changing = true);
    try {
      await ref.read(authServiceProvider).updatePassword(value);
      _newPassword.clear(); _message(isArabic ? 'تم تغيير كلمة المرور' : 'Password updated');
    } catch (_) { _message(isArabic ? 'تعذر تغيير كلمة المرور. حاول مرة أخرى.' : 'Could not update password. Try again.'); }
    finally { if (mounted) setState(() => _changing = false); }
  }

  void _message(String value) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value))); }

  @override
  Widget build(BuildContext context) {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final user = ref.watch(sessionUserProvider).valueOrNull;
    final username = user?.userMetadata?['username']?.toString() ?? '—';
    final fullName = user?.userMetadata?['full_name']?.toString() ?? username;
    return Directionality(textDirection: Localizations.localeOf(context).languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr, child: Scaffold(
      appBar: AppBar(title: Text(isArabic ? 'الملف الشخصي' : 'Profile')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(child: Padding(padding: const EdgeInsets.all(20), child: Column(children: [
          const CircleAvatar(radius: 34, child: Icon(Icons.person_outline, size: 34)),
          const SizedBox(height: 12), Text(fullName, style: Theme.of(context).textTheme.titleLarge),
          Text('@$username', textDirection: TextDirection.ltr),
          const SizedBox(height: 6), Text(isArabic ? 'حساب داخلي تابع لشركة CODEX' : 'Internal CODEX company account'),
        ]))),
        const SizedBox(height: 24), Text(isArabic ? 'تغيير كلمة المرور' : 'Change password', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        TextField(controller: _newPassword, obscureText: true, decoration: const InputDecoration(labelText: isArabic ? 'كلمة المرور الجديدة (10 أحرف على الأقل)' : 'New password (at least 10 characters)', border: OutlineInputBorder(), prefixIcon: Icon(Icons.lock_reset))),
        const SizedBox(height: 10), FilledButton(onPressed: _changing ? null : _changePassword, child: Text(_changing ? (isArabic ? 'جارٍ التغيير...' : 'Updating...') : (isArabic ? 'تحديث كلمة المرور' : 'Update password'))),
        const SizedBox(height: 24), Card(child: ListTile(leading: const Icon(Icons.shield_outlined), title: Text(isArabic ? 'حساب مُدار مركزيًا' : 'Centrally managed account'), subtitle: Text(isArabic ? 'لا يوجد تسجيل ذاتي. المدير الرئيسي هو المسؤول عن إنشاء الحسابات وإيقافها وتحديد صلاحياتها.' : 'Self-registration is disabled. The primary administrator creates, disables, and manages account permissions.'))),
        const SizedBox(height: 8), TextButton.icon(onPressed: () => context.pop(), icon: const Icon(Icons.arrow_back), label: Text(isArabic ? 'رجوع' : 'Back')),
      ]),
    ));
  }
}
