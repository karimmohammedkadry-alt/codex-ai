import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/layout/responsive.dart';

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
    final value = _newPassword.text;
    if (value.length < 10) { _message('كلمة المرور الجديدة يجب ألا تقل عن 10 أحرف'); return; }
    setState(() => _changing = true);
    try {
      await ref.read(authServiceProvider).updatePassword(value);
      _newPassword.clear(); _message('تم تغيير كلمة المرور');
    } catch (_) { _message('تعذر تغيير كلمة المرور. حاول مرة أخرى.'); }
    finally { if (mounted) setState(() => _changing = false); }
  }

  void _message(String value) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value))); }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(sessionUserProvider).valueOrNull;
    final username = user?.userMetadata?['username']?.toString() ?? '—';
    final fullName = user?.userMetadata?['full_name']?.toString() ?? username;
    return Directionality(textDirection: Directionality.of(context), child: Scaffold(
      appBar: AppBar(title: const Text('الملف الشخصي')),
      body: ResponsiveContent(maxWidth: 760, child: ListView(padding: const EdgeInsets.all(16), children: [
        Card(child: Padding(padding: const EdgeInsets.all(20), child: Column(children: [
          const CircleAvatar(radius: 34, child: Icon(Icons.person_outline, size: 34)),
          const SizedBox(height: 12), Text(fullName, style: Theme.of(context).textTheme.titleLarge),
          Text('@$username', textDirection: TextDirection.ltr),
          const SizedBox(height: 6), const Text('حساب داخلي تابع لشركة CODEX'),
        ]))),
        const SizedBox(height: 24), Text('تغيير كلمة المرور', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        TextField(controller: _newPassword, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة المرور الجديدة (10 أحرف على الأقل)', border: OutlineInputBorder(), prefixIcon: Icon(Icons.lock_reset))),
        const SizedBox(height: 10), FilledButton(onPressed: _changing ? null : _changePassword, child: Text(_changing ? 'جارٍ التغيير...' : 'تحديث كلمة المرور')),
        const SizedBox(height: 24), const Card(child: ListTile(leading: Icon(Icons.shield_outlined), title: Text('حساب مُدار مركزيًا'), subtitle: Text('لا يوجد تسجيل ذاتي. المدير الرئيسي هو المسؤول عن إنشاء الحسابات وإيقافها وتحديد صلاحياتها.'))),
        const SizedBox(height: 8), TextButton.icon(onPressed: () => context.pop(), icon: const Icon(Icons.arrow_back), label: const Text('رجوع')),
      ])),
    ));
  }
}
