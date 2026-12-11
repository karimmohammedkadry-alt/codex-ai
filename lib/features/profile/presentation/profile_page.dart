import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/providers/core_providers.dart';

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
      ref.invalidate(currentProfileProvider);
      _message('تم تحديث الاسم الظاهر.');
    } catch (error) {
      _message('تعذر تحديث الاسم: $error');
    } finally {
      if (mounted) setState(() => _savingName = false);
    }
  }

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
    final profile = ref.watch(currentProfileProvider).valueOrNull;
    final username = profile?['username']?.toString() ?? '—';
    final fullName = profile?['full_name']?.toString() ??
        user?.userMetadata?['full_name']?.toString() ?? username;
    final role = switch (profile?['role']?.toString()) {
      'owner' => 'مالك النظام',
      'admin' => 'مدير',
      'member' => 'موظف',
      _ => 'عضو فريق',
    };
    final jobTitle = profile?['job_title']?.toString() ?? '';
    final department = profile?['department']?.toString() ?? '';
    if (!_nameInitialized && fullName != '—') { _displayName.text = fullName; _nameInitialized = true; }
    return Directionality(textDirection: TextDirection.rtl, child: Scaffold(
      appBar: AppBar(title: const Text('الملف الشخصي')),
      body: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 920), child: ListView(padding: const EdgeInsets.fromLTRB(18, 18, 18, 36), children: [
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF071426), Color(0xFF123C82), Color(0xFF0879C9)]),
            borderRadius: BorderRadius.circular(24),
          ),
          child: const Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('ملفك الشخصي', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
              SizedBox(height: 6),
              Text('إدارة بيانات الحساب وأمان كلمة المرور.', style: TextStyle(color: Color(0xFFDCEBFF), fontSize: 12)),
            ])),
            Icon(Icons.manage_accounts_outlined, color: Colors.white, size: 36),
          ]),
        ),
        const SizedBox(height: 14),
        Card(child: Padding(padding: const EdgeInsets.all(20), child: Column(children: [
          const CircleAvatar(radius: 34, child: Icon(Icons.person_outline, size: 34)),
          const SizedBox(height: 12), Text(fullName, style: Theme.of(context).textTheme.titleLarge),
          Text('@$username', textDirection: TextDirection.ltr),
          const SizedBox(height: 6),
          Text(role, style: const TextStyle(fontWeight: FontWeight.w700)),
          if (jobTitle.isNotEmpty || department.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text([jobTitle, department].where((v) => v.isNotEmpty).join(' • ')),
          ],
          const SizedBox(height: 6),
          const Text('بيانات الحساب تُقرأ من قاعدة بيانات CODEX.'),
        ]))),
        const SizedBox(height: 24),
        Text('الاسم الظاهر', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        TextField(controller: _displayName, maxLength: 100, decoration: const InputDecoration(labelText: 'اسم العرض', border: OutlineInputBorder(), prefixIcon: Icon(Icons.badge_outlined))),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: _savingName ? null : _saveDisplayName,
          icon: const Icon(Icons.save_outlined),
          label: Text(_savingName ? 'جارٍ الحفظ...' : 'حفظ الاسم'),
        ),
        const SizedBox(height: 24), Text('تغيير كلمة المرور', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        TextField(controller: _newPassword, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة المرور الجديدة (10 أحرف على الأقل)', border: OutlineInputBorder(), prefixIcon: Icon(Icons.lock_reset))),
        const SizedBox(height: 10), FilledButton(onPressed: _changing ? null : _changePassword, child: Text(_changing ? 'جارٍ التغيير...' : 'تحديث كلمة المرور')),
        const SizedBox(height: 24), const Card(child: ListTile(leading: Icon(Icons.shield_outlined), title: Text('حساب مُدار مركزيًا'), subtitle: Text('لا يوجد تسجيل ذاتي. المدير الرئيسي هو المسؤول عن إنشاء الحسابات وإيقافها وتحديد صلاحياتها.'))),
        const SizedBox(height: 8), TextButton.icon(onPressed: () => context.pop(), icon: const Icon(Icons.arrow_back), label: const Text('رجوع')),
      ]))),
    ));
  }
}
