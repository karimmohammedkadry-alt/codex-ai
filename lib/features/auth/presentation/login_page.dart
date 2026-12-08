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
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (!ref.read(supabaseReadyProvider)) {
      setState(() => _errorMessage = 'النظام غير متصل بخدمة Supabase. راجع إعدادات التشغيل.');
      return;
    }
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _submitting = true;
      _errorMessage = null;
    });

    try {
      await ref.read(sessionRepositoryProvider).signIn(
        username: _usernameController.text.trim(),
        password: _passwordController.text,
      );
      if (mounted) context.go('/home');
    } catch (_) {
      if (mounted) {
        setState(() => _errorMessage = 'اسم المستخدم أو كلمة المرور غير صحيحة، أو الحساب موقوف.');
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final configured = ref.watch(supabaseReadyProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: isDark ? const Color(0xFF0B1220) : const Color(0xFFF1F5FB),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 900;
              final compact = constraints.maxWidth < 520;

              final hero = _HeroPanel(compact: !wide, isDark: isDark);
              final login = _LoginPanel(
                formKey: _formKey,
                usernameController: _usernameController,
                passwordController: _passwordController,
                hidePassword: _hidePassword,
                submitting: _submitting,
                configured: configured,
                errorMessage: _errorMessage,
                onTogglePassword: () => setState(() => _hidePassword = !_hidePassword),
                onSignIn: _signIn,
                compact: compact,
                isDark: isDark,
              );

              if (wide) {
                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1480, maxHeight: 860),
                    child: Padding(
                      padding: const EdgeInsets.all(22),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(32),
                        child: Row(
                          textDirection: TextDirection.ltr,
                          children: [
                            Expanded(flex: 12, child: hero),
                            Expanded(flex: 9, child: login),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }

              return SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(compact ? 16 : 28, 18, compact ? 16 : 28, 24),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Column(
                      children: [
                        SizedBox(height: compact ? 220 : 285, child: hero),
                        const SizedBox(height: 18),
                        login,
                        const SizedBox(height: 16),
                        Text(
                          '© 2026 CODEX SYSTEM',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: isDark ? Colors.white54 : CodexColors.secondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _HeroPanel extends StatelessWidget {
  const _HeroPanel({required this.compact, required this.isDark});

  final bool compact;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF071426), Color(0xFF102B50), Color(0xFF06101F)],
        ),
      ),
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          Positioned(
            top: -110,
            right: -80,
            child: Container(
              width: 300,
              height: 300,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: CodexColors.primary.withOpacity(.22),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF168BFF).withOpacity(.28),
                    blurRadius: 90,
                    spreadRadius: 25,
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            bottom: -170,
            left: -90,
            child: Container(
              width: 360,
              height: 360,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white.withOpacity(.08), width: 1.5),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.all(compact ? 20 : 42),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: compact ? 42 : 58,
                      height: compact ? 42 : 58,
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(.08),
                        borderRadius: BorderRadius.circular(17),
                        border: Border.all(color: Colors.white.withOpacity(.17)),
                      ),
                      child: Icon(Icons.code_rounded,
                        color: const Color(0xFF168BFF), size: compact ? 27 : 38),
                    ),
                    const SizedBox(width: 14),
                    RichText(
                      text: TextSpan(
                        style: TextStyle(
                          fontSize: compact ? 27 : 43,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.4,
                        ),
                        children: const [
                          TextSpan(text: 'CODE', style: TextStyle(color: Colors.white)),
                          TextSpan(text: 'X', style: TextStyle(color: Color(0xFF168BFF))),
                        ],
                      ),
                    ),
                  ],
                ),
                SizedBox(height: compact ? 8 : 18),
                Text(
                  'نظام واحد لإدارة أعمالك',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: compact ? 17 : 27,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (!compact) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Software built to help your business grow.',
                    style: TextStyle(color: Colors.white.withOpacity(.72), fontSize: 15),
                  ),
                  const SizedBox(height: 30),
                  const Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      _FeatureCard(icon: Icons.rocket_launch_outlined, title: 'إنتاجية أعلى', subtitle: 'أنجز أعمالك بذكاء'),
                      _FeatureCard(icon: Icons.insights_outlined, title: 'إدارة أوضح', subtitle: 'تابع أعمالك بسهولة'),
                      _FeatureCard(icon: Icons.cloud_sync_outlined, title: 'مزامنة آمنة', subtitle: 'وصول من أي مكان'),
                      _FeatureCard(icon: Icons.verified_user_outlined, title: 'حماية موثوقة', subtitle: 'صلاحيات لكل مستخدم'),
                    ],
                  ),
                  const Spacer(),
                  Text(
                    'INNOVATE  •  AUTOMATE  •  GROW',
                    style: TextStyle(
                      color: Colors.white.withOpacity(.62),
                      fontSize: 11,
                      letterSpacing: 1.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ] else ...[
                  const SizedBox(height: 6),
                  Text(
                    'Software built to help your business grow.',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: Colors.white.withOpacity(.7), fontSize: 11),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FeatureTile extends StatelessWidget {
  const _FeatureTile({required this.icon, required this.title, required this.subtitle});

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: const Color(0xFF168BFF).withOpacity(.13),
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: const Color(0xFF168BFF).withOpacity(.3)),
          ),
          child: Icon(icon, color: const Color(0xFF3EA0FF), size: 23),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14)),
              const SizedBox(height: 3),
              Text(subtitle, style: TextStyle(color: Colors.white.withOpacity(.62), fontSize: 12)),
            ],
          ),
        ),
      ],
    );
  }
}

class _LoginPanel extends StatelessWidget {
  const _LoginPanel({
    required this.formKey,
    required this.usernameController,
    required this.passwordController,
    required this.hidePassword,
    required this.submitting,
    required this.configured,
    required this.errorMessage,
    required this.onTogglePassword,
    required this.onSignIn,
    required this.compact,
    required this.isDark,
  });

  final GlobalKey<FormState> formKey;
  final TextEditingController usernameController;
  final TextEditingController passwordController;
  final bool hidePassword;
  final bool submitting;
  final bool configured;
  final String? errorMessage;
  final VoidCallback onTogglePassword;
  final VoidCallback onSignIn;
  final bool compact;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = isDark ? Colors.white : CodexColors.text;
    final muted = isDark ? Colors.white60 : CodexColors.secondary;

    return Container(
      width: double.infinity,
      color: isDark ? const Color(0xFF111D30) : const Color(0xFFFCFDFF),
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 20 : 42,
        vertical: compact ? 26 : 48,
      ),
      child: SingleChildScrollView(child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 430),
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!compact) const SizedBox(height: 12),
                Icon(Icons.lock_person_outlined, size: 42, color: CodexColors.primary),
                const SizedBox(height: 17),
                Text(
                  'مرحبًا بعودتك',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: foreground,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'سجّل الدخول للمتابعة إلى حسابك',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(color: muted),
                ),
                const SizedBox(height: 34),
                TextFormField(
                  controller: usernameController,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.username],
                  decoration: const InputDecoration(
                    labelText: 'اسم المستخدم',
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'اكتب اسم المستخدم'
                      : null,
                ),
                const SizedBox(height: 17),
                TextFormField(
                  controller: passwordController,
                  obscureText: hidePassword,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.password],
                  onFieldSubmitted: (_) => onSignIn(),
                  decoration: InputDecoration(
                    labelText: 'كلمة المرور',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      tooltip: hidePassword ? 'إظهار كلمة المرور' : 'إخفاء كلمة المرور',
                      onPressed: onTogglePassword,
                      icon: Icon(hidePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                    ),
                  ),
                  validator: (value) => value == null || value.isEmpty
                      ? 'اكتب كلمة المرور'
                      : null,
                ),
                if (!configured) ...[
                  const SizedBox(height: 14),
                  const Text(
                    'أدخل إعدادات Supabase لتفعيل تسجيل الدخول.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: CodexColors.warning, fontSize: 12),
                  ),
                ],
                if (errorMessage != null) ...[
                  const SizedBox(height: 14),
                  Text(
                    errorMessage!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: CodexColors.danger),
                  ),
                ],
                const SizedBox(height: 25),
                SizedBox(
                  height: 54,
                  child: FilledButton(
                    onPressed: (submitting || !configured) ? null : onSignIn,
                    style: FilledButton.styleFrom(
                      backgroundColor: CodexColors.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: submitting
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.login_rounded, size: 21),
                              SizedBox(width: 10),
                              Text('تسجيل الدخول', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                            ],
                          ),
                  ),
                ),
                const SizedBox(height: 22),
                Text(
                  'نظام داخلي آمن — الحسابات يديرها المدير الرئيسي',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: muted, fontSize: 11),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  }
}

class _FeatureCard extends StatelessWidget {
  const _FeatureCard({required this.icon, required this.title, required this.subtitle});
  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Container(
    width: 138,
    constraints: const BoxConstraints(minHeight: 112),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFF0D2B50).withOpacity(.72),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: const Color(0xFF168BFF).withOpacity(.32)),
      boxShadow: [BoxShadow(color: const Color(0xFF168BFF).withOpacity(.07), blurRadius: 16)],
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, color: const Color(0xFF32A5FF), size: 25),
      const SizedBox(height: 10),
      Text(title, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w900)),
      const SizedBox(height: 4),
      Text(subtitle, maxLines: 2, style: TextStyle(color: Colors.white.withOpacity(.68), fontSize: 10, height: 1.35)),
    ]),
  );
}
