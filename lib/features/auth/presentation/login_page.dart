import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
    } catch (_) {
      if (mounted) setState(() => _errorMessage = _english
          ? 'Incorrect username or password, or this account is disabled.'
          : 'اسم المستخدم أو كلمة المرور غير صحيحة، أو الحساب موقوف.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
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
          final compact = constraints.maxWidth < 600;
          final hero = _HeroPanel(vertical: wide);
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

          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(compact ? 12 : 24, 12, compact ? 12 : 24, 18),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: Column(
                  children: [
                    SizedBox(height: compact ? (constraints.maxHeight < 650 ? 118 : 150) : 240, child: ClipRRect(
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

class _HeroPanel extends StatelessWidget {
  const _HeroPanel({required this.vertical});
  final bool vertical;
  @override
  Widget build(BuildContext context) => ClipRect(
    child: CustomPaint(
      painter: _CodexHeroPainter(),
      child: Stack(fit: StackFit.expand, children: [
        PositionedDirectional(
          start: vertical ? 30 : 22, top: vertical ? 28 : 18,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(color: const Color(0x332C91FF),
              borderRadius: BorderRadius.circular(30),
              border: Border.all(color: const Color(0x665EAFFF))),
            child: const Text('CODEX  •  BUSINESS SYSTEM',
              style: TextStyle(color: Color(0xFFEAF4FF), fontSize: 10,
                fontWeight: FontWeight.w800, letterSpacing: 1.1)),
          ),
        ),
        PositionedDirectional(
          start: vertical ? 30 : 22, bottom: vertical ? 34 : 18,
          child: const Text('Software built to help your business grow.',
            style: TextStyle(color: Color(0xFFD6E6FA), fontSize: 12,
              fontWeight: FontWeight.w600,
              shadows: [Shadow(color: Color(0x99000000), blurRadius: 12)])),
        ),
      ]),
    ),
  );
}

class _CodexHeroPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas.drawRect(bounds, Paint()..shader = const LinearGradient(
      begin: Alignment.topLeft, end: Alignment.bottomRight,
      colors: [Color(0xFF020817), Color(0xFF071B3A), Color(0xFF030B1B)],
    ).createShader(bounds));
    canvas.drawRect(bounds, Paint()..shader = RadialGradient(colors: [
      const Color(0xFF087BFF).withOpacity(.38), Colors.transparent,
    ]).createShader(Rect.fromCircle(
      center: Offset(size.width * .78, size.height * .58), radius: size.width * .72,
    )));
    final panels = Paint()..style = PaintingStyle.stroke..strokeWidth = 1.2
      ..shader = const LinearGradient(colors: [
        Color(0x0064B5FF), Color(0xCC168BFF), Color(0x3364B5FF),
      ]).createShader(bounds);
    for (var i = 0; i < 4; i++) {
      final x = size.width * (.58 + i * .105);
      final top = size.height * (.16 + (i % 2) * .12);
      final p = Path()..moveTo(x, top + size.height * .18)..lineTo(x, top)
        ..lineTo(x + size.width * .13, top - size.height * .10)
        ..lineTo(x + size.width * .13, top + size.height * .28);
      canvas.drawPath(p, panels);
    }
    final ribbon = Path()..moveTo(-size.width * .08, size.height * .72)
      ..cubicTo(size.width * .20, size.height * .56, size.width * .40,
        size.height * .95, size.width * .66, size.height * .66)
      ..cubicTo(size.width * .82, size.height * .49, size.width * .90,
        size.height * .37, size.width * 1.12, size.height * .26);
    canvas.drawPath(ribbon, Paint()..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round..strokeWidth = math.max(2.0, size.width * .004).toDouble()
      ..shader = const LinearGradient(colors: [
        Color(0x002B8CFF), Color(0xFF087BFF), Color(0xFF55C7FF), Color(0x002B8CFF),
      ]).createShader(bounds));
    final second = Path()..moveTo(-size.width * .05, size.height * .83)
      ..cubicTo(size.width * .26, size.height * .66, size.width * .42,
        size.height * .98, size.width * .70, size.height * .78)
      ..cubicTo(size.width * .86, size.height * .65, size.width * .96,
        size.height * .52, size.width * 1.10, size.height * .47);
    canvas.drawPath(second, Paint()..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.0, size.width * .0018).toDouble()
      ..color = const Color(0x6676BFFF));
    final floorRect = Rect.fromLTWH(0, size.height * .76, size.width, size.height * .24);
    canvas.drawRect(floorRect, Paint()..shader = const LinearGradient(
      begin: Alignment.topCenter, end: Alignment.bottomCenter,
      colors: [Colors.transparent, Color(0x660477FF), Color(0x000477FF)],
    ).createShader(floorRect));
  }
  @override
  bool shouldRepaint(covariant _CodexHeroPainter oldDelegate) => false;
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
    final compact = MediaQuery.sizeOf(context).width < 420;
    final foreground = dark ? Colors.white : const Color(0xFF111C31);
    final muted = dark ? const Color(0xFFB6C3D7) : const Color(0xFF64748B);
    final surface = dark ? const Color(0xFF111E32) : Colors.white;
    final direction = english ? TextDirection.ltr : TextDirection.rtl;
    final fieldFill = dark ? const Color(0xFF17263D) : const Color(0xFFF7F9FD);

    return Directionality(
      textDirection: direction,
      child: Container(
        color: surface,
        padding: EdgeInsets.fromLTRB(compact ? 18 : 30, compact ? 16 : 22, compact ? 18 : 30, compact ? 18 : 22),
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
                        Text(
                          errorMessage ?? (english ? 'Authentication service is not configured.' : 'خدمة تسجيل الدخول غير متصلة.'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Color(0xFFDC3545), fontSize: 12),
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
                    ],
                  ),
              ),
            ),
          ),
        ),
      ),
      ),
    );
  }
}
