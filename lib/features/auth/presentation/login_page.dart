import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/theme/codex_theme.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});
  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _submitting = false;
  bool _hidePassword = true;
  String? _errorMessage;

  @override
  void dispose() { _usernameController.dispose(); _passwordController.dispose(); super.dispose(); }

  String _text(BuildContext context, String ar, String en) =>
      Localizations.localeOf(context).languageCode == 'ar' ? ar : en;

  Future<void> _signIn() async {
    if (!ref.read(supabaseReadyProvider)) {
      setState(() => _errorMessage = _text(context, 'النظام غير متصل بخدمة Supabase. راجع إعدادات التشغيل.', 'Supabase is not connected. Check your runtime configuration.'));
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    setState(() { _submitting = true; _errorMessage = null; });
    try {
      await ref.read(sessionRepositoryProvider).signIn(
        username: _usernameController.text, password: _passwordController.text,
      );
      if (mounted) context.go('/home');
    } catch (_) {
      if (mounted) setState(() => _errorMessage = _text(context, 'اسم المستخدم أو كلمة المرور غير صحيحة، أو الحساب موقوف.', 'Invalid username or password, or the account is disabled.'));
    } finally { if (mounted) setState(() => _submitting = false); }
  }

  @override
  Widget build(BuildContext context) {
    final configured = ref.watch(supabaseReadyProvider);
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    return Directionality(
      textDirection: (Localizations.localeOf(context).languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr),
      child: Scaffold(body: SafeArea(child: Center(child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 430), child: Form(
          key: _formKey,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SizedBox(height: 24),
            const Icon(Icons.hexagon_outlined, size: 58, color: CodexColors.primary),
            const SizedBox(height: 12),
            const Text('C O ᗪ Ξ X', textAlign: TextAlign.center, style: TextStyle(fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
            const SizedBox(height: 8),
            Text(isArabic ? 'نظام إدارة الشركة' : 'Company Management System', textAlign: TextAlign.center, style: TextStyle(color: CodexColors.secondary, letterSpacing: 1.2, fontWeight: FontWeight.w600)),
            const SizedBox(height: 42),
            TextFormField(controller: _usernameController, textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.username], decoration: const InputDecoration(labelText: isArabic ? 'اسم المستخدم' : 'Username', prefixIcon: Icon(Icons.person_outline)),
              validator: (v) => v == null || v.trim().isEmpty ? (isArabic ? 'اكتب اسم المستخدم' : 'Enter your username') : null),
            const SizedBox(height: 16),
            TextFormField(controller: _passwordController, obscureText: _hidePassword, textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.password], onFieldSubmitted: (_) => _signIn(),
              decoration: InputDecoration(labelText: isArabic ? 'كلمة المرور' : 'Password', prefixIcon: const Icon(Icons.lock_outline), suffixIcon: IconButton(onPressed: () => setState(() => _hidePassword = !_hidePassword), icon: Icon(_hidePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined))),
              validator: (v) => v == null || v.isEmpty ? (isArabic ? 'اكتب كلمة المرور' : 'Enter your password') : null),
            if (!configured) ...[const SizedBox(height: 14), Text(isArabic ? 'أدخل إعدادات Supabase لتفعيل تسجيل الدخول.' : 'Configure Supabase to enable sign-in.', textAlign: TextAlign.center, style: TextStyle(color: CodexColors.warning, fontSize: 12))],
            if (_errorMessage != null) ...[const SizedBox(height: 14), Text(_errorMessage!, textAlign: TextAlign.center, style: const TextStyle(color: CodexColors.danger))],
            const SizedBox(height: 24),
            SizedBox(height: 52, child: FilledButton(onPressed: (_submitting || !configured) ? null : _signIn,
              child: _submitting ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)) : Text(isArabic ? 'تسجيل الدخول' : 'Sign in'))),
            const SizedBox(height: 18),
            Text(isArabic ? 'نظام داخلي مغلق — الحسابات ينشئها المدير الرئيسي فقط' : 'Private workspace — accounts are created by the owner only', textAlign: TextAlign.center, style: TextStyle(color: CodexColors.secondary, fontSize: 12)),
          ]),
        )),
      )))),
    );
  }
}
