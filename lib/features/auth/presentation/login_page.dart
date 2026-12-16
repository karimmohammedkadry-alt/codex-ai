import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:go_router/go_router.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/theme/codex_theme.dart';
import '../../settings/presentation/settings_providers.dart';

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
  bool _english = false;
  bool _darkPanel = false;
  String? _errorMessage;
  bool _showContent = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _showContent = true);
    });
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (!ref.read(supabaseReadyProvider)) {
      setState(() => _errorMessage = _english
          ? 'The connection to the authentication service is unavailable.'
          : 'النظام غير متصل بخدمة تسجيل الدخول.');
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    setState(() { _submitting = true; _errorMessage = null; });
    try {
      await ref.read(sessionRepositoryProvider).signIn(
        username: _usernameController.text.trim(),
        password: _passwordController.text,
      );
      if (mounted) context.go('/home');
    } catch (error) {
      if (mounted) setState(() => _errorMessage = _localizedAuthError(error));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  String _localizedAuthError(Object error) {
    final raw = error is AuthException ? error.message : error.toString();
    final value = raw.toLowerCase();

    if (value.contains('401') ||
        value.contains('غير صحيحة') ||
        value.contains('invalid username') ||
        value.contains('unauthorized')) {
      return _english
          ? 'Incorrect username or password, or this account is suspended. Check your details or contact the system administrator.'
          : 'اسم المستخدم أو كلمة المرور غير صحيحة، أو الحساب موقوف. راجع بيانات الدخول أو تواصل مع مسؤول النظام.';
    }
    if (value.contains('timeout') ||
        value.contains('network') ||
        value.contains('connection') ||
        value.contains('ضعيف') ||
        value.contains('بطيء') ||
        value.contains('انقطع')) {
      return _english
          ? 'Your internet connection is slow or unavailable. Check your network and try again.'
          : 'الاتصال بالإنترنت ضعيف أو انقطع. تأكد من الشبكة وحاول تسجيل الدخول مرة أخرى.';
    }
    if (value.contains('500') ||
        value.contains('502') ||
        value.contains('503') ||
        value.contains('غير متاحة')) {
      return _english
          ? 'The sign-in service is temporarily unavailable. Please try again shortly.'
          : 'خدمة تسجيل الدخول غير متاحة مؤقتًا. حاول مرة أخرى بعد قليل.';
    }
    if (value.contains('403') || value.contains('رفض')) {
      return _english
          ? 'The sign-in request was rejected. Contact the system administrator.'
          : 'تم رفض طلب تسجيل الدخول. تواصل مع مسؤول النظام.';
    }
    return _english
        ? 'Could not complete sign-in. Check your internet connection and try again.'
        : 'تعذر إتمام تسجيل الدخول. تحقق من الإنترنت وحاول مرة أخرى.';
  }

  @override
  Widget build(BuildContext context) {
    final configured = ref.watch(supabaseReadyProvider);
    return AnimatedSlide(
      offset: _showContent ? Offset.zero : const Offset(0, .025),
      duration: const Duration(milliseconds: 520),
      curve: Curves.easeOutCubic,
      child: AnimatedOpacity(
        opacity: _showContent ? 1 : 0,
        duration: const Duration(milliseconds: 520),
        curve: Curves.easeOutCubic,
        child: Scaffold(
      backgroundColor: _darkPanel ? const Color(0xFF0A1425) : const Color(0xFFF2F6FC),
      body: SafeArea(
        child: LayoutBuilder(builder: (context, constraints) {
          final wide = constraints.maxWidth >= 980 && constraints.maxHeight >= 560;
          final hero = _HeroPanel();
          final form = _LoginPanel(
            formKey: _formKey,
            usernameController: _usernameController,
            passwordController: _passwordController,
            hidePassword: _hidePassword,
            submitting: _submitting,
            configured: configured,
            errorMessage: _errorMessage,
            english: _english,
            dark: _darkPanel,
            onTogglePassword: () => setState(() => _hidePassword = !_hidePassword),
            onSignIn: _signIn,
            onToggleLanguage: () => setState(() {
              _english = !_english;
              ref.read(preferredLocaleProvider.notifier).state = _english ? 'en' : 'ar';
            }),
            onToggleTheme: () => setState(() {
              _darkPanel = !_darkPanel;
              ref.read(preferredThemeProvider.notifier).state = _darkPanel ? 'dark' : 'light';
            }),
          );

          if (wide) {
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1560, maxHeight: 920),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(28),
                    child: Row(
                      textDirection: TextDirection.ltr,
                      children: [
                        Expanded(flex: 11, child: hero),
                        Expanded(flex: 10, child: form),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }

          final compact = constraints.maxWidth < 600;
          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(compact ? 12 : 24, 12, compact ? 12 : 24, 18),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: Column(
                  children: [
                    SizedBox(height: compact ? 190 : 260, child: ClipRRect(
                      borderRadius: BorderRadius.circular(22), child: hero,
                    )),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(22),
                      child: form,
                    ),
                    const SizedBox(height: 14),
                    Text('© 2026 CODEX SYSTEM',
                      style: TextStyle(color: _darkPanel ? Colors.white54 : CodexColors.secondary, fontSize: 11)),
                  ],
                ),
              ),
            ),
          );
        }),
      ),
    ),
  ),
); 
}

}

class _HeroPanel extends StatelessWidget {
  const _HeroPanel();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxHeight < 680;
        return Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFF050B16),
                Color(0xFF0A1C35),
                Color(0xFF102F58),
              ],
            ),
          ),
          child: Stack(
            children: [
              Positioned(
                top: -115,
                right: -95,
                child: Container(
                  width: 310,
                  height: 310,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white.withOpacity(.07), width: 1.4),
                  ),
                ),
              ),
              Positioned(
                bottom: -150,
                left: -110,
                child: Container(
                  width: 360,
                  height: 360,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF087BFF).withOpacity(.09),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.all(compact ? 20 : 46),
                child: compact
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _brandMark(),
                            const SizedBox(height: 13),
                            const Text(
                              'إدارة أذكى. رؤية أوضح.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 21,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'كل أعمالك في مساحة واحدة',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Color(0xFFB9CBE0), fontSize: 12),
                            ),
                          ],
                        ),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _brandMark(),
                          const Spacer(),
                          const Text(
                            'إدارة أذكى.\nرؤية أوضح.',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 38,
                              height: 1.25,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 13),
                          const Text(
                            'منظومة واحدة لإدارة العملاء والمشروعات والفريق والعمليات، بواجهة واضحة وصلاحيات منظمة.',
                            style: TextStyle(
                              color: Color(0xFFB9CBE0),
                              fontSize: 14,
                              height: 1.8,
                            ),
                          ),
                          const SizedBox(height: 28),
                          const _HeroDashboardPreview(),
                          const Spacer(),
                          Row(
                            children: const [
                              Icon(Icons.verified_user_outlined, color: Color(0xFF83BFFF), size: 18),
                              SizedBox(width: 9),
                              Text(
                                'مساحة عمل منظمة • صلاحيات واضحة • بيانات مركزية',
                                style: TextStyle(
                                  color: Color(0xFFB9CBE0),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  static Widget _brandMark() => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 43,
            height: 43,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(13),
            ),
            child: const Center(
              child: Text(
                'C',
                style: TextStyle(
                  color: Color(0xFF07172D),
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          const Text(
            'CODEX',
            style: TextStyle(
              color: Colors.white,
              fontSize: 21,
              fontWeight: FontWeight.w900,
              letterSpacing: 2.5,
            ),
          ),
        ],
      );
}

class _HeroDashboardPreview extends StatelessWidget {
  const _HeroDashboardPreview();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(.065),
        borderRadius: BorderRadius.circular(19),
        border: Border.all(color: Colors.white.withOpacity(.13)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              const Icon(Icons.dashboard_customize_rounded, color: Color(0xFF8FC7FF), size: 19),
              const SizedBox(width: 9),
              const Text(
                'WORKSPACE OVERVIEW',
                style: TextStyle(
                  color: Color(0xFFEAF4FF),
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.1,
                ),
              ),
              const Spacer(),
              for (var i = 0; i < 3; i++)
                Padding(
                  padding: const EdgeInsets.only(left: 5),
                  child: Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(
                      color: Color(0xFF8FC7FF),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 15),
          Row(
            children: const [
              Expanded(child: _HeroMetric(value: '01', label: 'CLIENTS', icon: Icons.people_alt_outlined)),
              SizedBox(width: 9),
              Expanded(child: _HeroMetric(value: '02', label: 'PROJECTS', icon: Icons.work_outline_rounded)),
              SizedBox(width: 9),
              Expanded(child: _HeroMetric(value: '03', label: 'TEAM', icon: Icons.groups_2_outlined)),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            height: 72,
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(.13),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final height in [22.0, 34.0, 27.0, 45.0, 38.0, 55.0, 48.0, 61.0, 52.0, 66.0])
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: Container(
                          height: height,
                          decoration: BoxDecoration(
                            color: const Color(0xFF72B9FF).withOpacity(.82),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroMetric extends StatelessWidget {
  const _HeroMetric({
    required this.value,
    required this.label,
    required this.icon,
  });

  final String value;
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(.07),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: const Color(0xFF8FC7FF), size: 16),
          const SizedBox(height: 9),
          Text(value, style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900)),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(color: Color(0xFFB9CBE0), fontSize: 8, letterSpacing: .8)),
        ],
      ),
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
    required this.english,
    required this.dark,
    required this.onTogglePassword,
    required this.onSignIn,
    required this.onToggleLanguage,
    required this.onToggleTheme,
  });

  final GlobalKey<FormState> formKey;
  final TextEditingController usernameController;
  final TextEditingController passwordController;
  final bool hidePassword, submitting, configured, english, dark;
  final String? errorMessage;
  final VoidCallback onTogglePassword, onSignIn, onToggleLanguage, onToggleTheme;

  @override
  Widget build(BuildContext context) {
    final foreground = dark ? Colors.white : const Color(0xFF111C31);
    final muted = dark ? const Color(0xFFB6C3D7) : const Color(0xFF64748B);
    final surface = dark ? const Color(0xFF111E32) : Colors.white;
    final direction = english ? TextDirection.ltr : TextDirection.rtl;
    final fieldFill = dark ? const Color(0xFF17263D) : const Color(0xFFF7F9FD);

    return Directionality(
      textDirection: direction,
      child: Container(
        color: surface,
        padding: const EdgeInsets.fromLTRB(30, 22, 30, 22),
        child: SingleChildScrollView(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(children: [
                        TextButton.icon(
                          onPressed: onToggleLanguage,
                          icon: Icon(Icons.language_rounded, size: 19, color: muted),
                          label: Text(english ? 'العربية' : 'English', style: TextStyle(color: foreground, fontWeight: FontWeight.w600)),
                        ),
                        const Spacer(),
                        IconButton(
                          onPressed: onToggleTheme,
                          tooltip: english ? 'Toggle theme' : 'تغيير المظهر',
                          icon: Icon(dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined, color: foreground),
                        ),
                      ]),
                      const SizedBox(height: 12),
                      Column(children: [
                        Container(
                          width: 74, height: 74,
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: dark ? const Color(0xFF17263D) : Colors.white,
                            borderRadius: BorderRadius.circular(19),
                            boxShadow: [BoxShadow(color: const Color(0xFF087BFF).withOpacity(.14), blurRadius: 22, offset: const Offset(0, 8))],
                          ),
                          child: Image.asset(
                            'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png',
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => const Icon(Icons.code_rounded, color: Color(0xFF087BFF), size: 38),
                          ),
                        ),
                        const SizedBox(height: 9),
                        Text.rich(TextSpan(
                          style: TextStyle(fontSize: 31, fontWeight: FontWeight.w900, letterSpacing: 1.2, color: foreground),
                          children: const [
                            TextSpan(text: 'CODE'),
                            TextSpan(text: 'X', style: TextStyle(color: Color(0xFF087BFF))),
                          ],
                        )),
                      ]),
                      const SizedBox(height: 24),
                      Text(english ? 'Welcome Back!' : 'مرحبًا بعودتك!',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: foreground, fontSize: 27, fontWeight: FontWeight.w900, letterSpacing: -.5)),
                      const SizedBox(height: 7),
                      Text(
                        english ? 'Sign in to your account to continue' : 'سجّل الدخول إلى حسابك للمتابعة',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: muted, fontSize: 14),
                      ),
                      const SizedBox(height: 30),
                      Text(english ? 'Username' : 'اسم المستخدم',
                        style: TextStyle(color: foreground, fontSize: 13, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: usernameController,
                        textDirection: TextDirection.ltr,
                        textAlign: TextAlign.left,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.username],
                        decoration: InputDecoration(
                          hintText: english ? 'Enter your username' : 'اكتب اسم المستخدم',
                          hintStyle: TextStyle(color: muted, fontSize: 14),
                          prefixIcon: const Icon(Icons.person_outline_rounded, color: Color(0xFF3984D8)),
                          filled: true, fillColor: fieldFill,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
                          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide(color: dark ? const Color(0xFF2B3D58) : const Color(0xFFD9E1ED))),
                          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: const BorderSide(color: Color(0xFF087BFF), width: 1.6)),
                          errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: const BorderSide(color: Colors.red)),
                          focusedErrorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: const BorderSide(color: Colors.red)),
                        ),
                        validator: (value) => value == null || value.trim().isEmpty
                          ? (english ? 'Enter your username' : 'اكتب اسم المستخدم') : null,
                      ),
                      const SizedBox(height: 17),
                      Text(english ? 'Password' : 'كلمة المرور',
                        style: TextStyle(color: foreground, fontSize: 13, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: passwordController,
                        obscureText: hidePassword,
                        textDirection: TextDirection.ltr,
                        textAlign: TextAlign.left,
                        textInputAction: TextInputAction.done,
                        autofillHints: const [AutofillHints.password],
                        onFieldSubmitted: (_) => onSignIn(),
                        decoration: InputDecoration(
                          hintText: english ? 'Enter your password' : 'اكتب كلمة المرور',
                          hintStyle: TextStyle(color: muted, fontSize: 14),
                          prefixIcon: const Icon(Icons.lock_outline_rounded, color: Color(0xFF3984D8)),
                          suffixIcon: IconButton(
                            tooltip: hidePassword ? (english ? 'Show password' : 'إظهار كلمة المرور') : (english ? 'Hide password' : 'إخفاء كلمة المرور'),
                            onPressed: onTogglePassword,
                            icon: Icon(hidePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined, color: muted),
                          ),
                          filled: true, fillColor: fieldFill,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
                          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide(color: dark ? const Color(0xFF2B3D58) : const Color(0xFFD9E1ED))),
                          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: const BorderSide(color: Color(0xFF087BFF), width: 1.6)),
                          errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: const BorderSide(color: Colors.red)),
                          focusedErrorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: const BorderSide(color: Colors.red)),
                        ),
                        validator: (value) => value == null || value.isEmpty
                          ? (english ? 'Enter your password' : 'اكتب كلمة المرور') : null,
                      ),
                      if (!configured || errorMessage != null) ...[
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF1F0),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFF5D0CC)),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(Icons.info_outline_rounded, color: Color(0xFFC43D36), size: 19),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Text(
                                  errorMessage ?? (english
                                      ? 'The sign-in service could not be initialized. Reload the app or contact the system administrator.'
                                      : 'تعذر تهيئة خدمة تسجيل الدخول. أعد تحميل التطبيق أو تواصل مع مسؤول النظام.'),
                                  textAlign: TextAlign.start,
                                  style: const TextStyle(
                                    color: Color(0xFF9F302B),
                                    fontSize: 12,
                                    height: 1.55,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 24),
                      SizedBox(
                        height: 55,
                        child: FilledButton(
                          onPressed: submitting || !configured ? null : onSignIn,
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF087BFF),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                            elevation: 2,
                          ),
                          child: submitting
                            ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                                const Icon(Icons.login_rounded, size: 21),
                                const SizedBox(width: 10),
                                Text(english ? 'Login' : 'تسجيل الدخول', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                              ]),
                        ),
                      ),
                      const SizedBox(height: 26),
                      Text('© 2026 CODEX SYSTEM. All rights reserved.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: muted, fontSize: 10.5)),
                      const SizedBox(height: 7),
                      Text(english ? 'Innovate  •  Automate  •  Grow' : 'ابتكر • أتمت • انطلق',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 8),
                      TextButton.icon(
                        onPressed: () => context.go('/welcome'),
                        icon: const Icon(Icons.home_outlined, size: 17),
                        label: Text(english ? 'Back to overview' : 'العودة إلى صفحة التعريف'),
                        style: TextButton.styleFrom(foregroundColor: muted),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
    );
  }
}
