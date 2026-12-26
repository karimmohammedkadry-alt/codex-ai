import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:go_router/go_router.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/providers/core_providers.dart';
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
  String? _errorMessage;

  bool get _english => ref.read(preferredLocaleProvider) == 'en';

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (_submitting) return;

    if (!ref.read(supabaseReadyProvider)) {
      setState(() {
        _errorMessage = _english
            ? 'We could not connect right now. Please try again in a moment.'
            : 'تعذر الاتصال حاليًا. حاول مرة أخرى بعد قليل.';
      });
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
      TextInput.finishAutofillContext(shouldSave: true);
      if (mounted) context.go('/home');
    } catch (error, stackTrace) {
      AppLogger.error('Authentication sign-in failed', error, stackTrace);
      if (mounted) {
        setState(() => _errorMessage = _localizedAuthError(error));
      }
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
          ? 'The username or password is incorrect. Please check your details and try again.'
          : 'اسم المستخدم أو كلمة المرور غير صحيحة. راجع بياناتك وحاول مرة أخرى.';
    }
    if (value.contains('timeout') ||
        value.contains('network') ||
        value.contains('connection') ||
        value.contains('ضعيف') ||
        value.contains('بطيء') ||
        value.contains('انقطع')) {
      return _english
          ? 'Your connection seems unstable. Check your internet and try again.'
          : 'الاتصال بالإنترنت غير مستقر. تأكد من الشبكة وحاول مرة أخرى.';
    }
    if (value.contains('500') ||
        value.contains('502') ||
        value.contains('503') ||
        value.contains('504') ||
        value.contains('غير متاحة')) {
      return _english
          ? 'Sign-in is temporarily unavailable. Please try again shortly.'
          : 'تسجيل الدخول غير متاح مؤقتًا. حاول مرة أخرى بعد قليل.';
    }
    if (value.contains('403') || value.contains('رفض')) {
      return _english
          ? 'You do not have access to sign in. Please contact your administrator.'
          : 'لا يمكن الدخول بهذا الحساب. تواصل مع مسؤول النظام.';
    }
    return _english
        ? 'We could not sign you in. Please try again.'
        : 'تعذر تسجيل الدخول. حاول مرة أخرى.';
  }

  @override
  Widget build(BuildContext context) {
    final configured = ref.watch(supabaseReadyProvider);
    final english = ref.watch(preferredLocaleProvider) == 'en';

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: AutofillGroup(
                    child: Form(
                    key: _formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            width: 76,
                            height: 76,
                            decoration: BoxDecoration(
                              color: const Color(0xFFEFF6FF),
                              borderRadius: BorderRadius.circular(22),
                              border: Border.all(color: const Color(0xFFDBEAFE)),
                            ),
                            alignment: Alignment.center,
                            child: const Text(
                              'C',
                              style: TextStyle(
                                color: Color(0xFF2563EB),
                                fontSize: 54,
                                height: 1,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        const Text(
                          'CODEX SYSTEM',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Color(0xFF111827),
                            fontSize: 18,
                            letterSpacing: 2.2,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 30),
                        _FieldLabel(english ? 'Username' : 'اسم المستخدم'),
                        const SizedBox(height: 9),
                        TextFormField(
                          controller: _usernameController,
                          onChanged: (_) {
                            if (_errorMessage != null) {
                              setState(() => _errorMessage = null);
                            }
                          },
                          textDirection: TextDirection.ltr,
                          textAlign: TextAlign.left,
                          textCapitalization: TextCapitalization.none,
                          keyboardType: TextInputType.text,
                          autocorrect: false,
                          enableSuggestions: false,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.username],
                          decoration: _inputDecoration(
                            hint: english ? 'Username' : 'اسم المستخدم',
                            icon: Icons.person_outline_rounded,
                          ),
                          validator: (value) {
                            final username = value?.trim().toLowerCase() ?? '';
                            if (username.isEmpty) {
                              return english ? 'Enter your username' : 'اكتب اسم المستخدم';
                            }
                            final validUsername =
                                RegExp(r'[a-z0-9._-]{3,40}').stringMatch(username) == username;
                            if (!validUsername) {
                              return english
                                  ? 'Use 3–40 characters: letters, numbers, dots, underscores, or hyphens.'
                                  : 'اسم المستخدم لازم يكون من 3 لـ 40 حرف، ويقبل الحروف الإنجليزية والأرقام والنقطة والشرطة فقط.';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 22),
                        _FieldLabel(english ? 'Password' : 'كلمة المرور'),
                        const SizedBox(height: 9),
                        TextFormField(
                          controller: _passwordController,
                          onChanged: (_) {
                            if (_errorMessage != null) {
                              setState(() => _errorMessage = null);
                            }
                          },
                          obscureText: _hidePassword,
                          textDirection: TextDirection.ltr,
                          textAlign: TextAlign.left,
                          autocorrect: false,
                          enableSuggestions: false,
                          textInputAction: TextInputAction.done,
                          autofillHints: const [AutofillHints.password],
                          onFieldSubmitted: (_) => _signIn(),
                          decoration: _inputDecoration(
                            hint: english ? 'Password' : 'كلمة المرور',
                            icon: Icons.lock_outline_rounded,
                          ).copyWith(
                            suffixIcon: IconButton(
                              tooltip: _hidePassword
                                  ? (english ? 'Show password' : 'إظهار كلمة المرور')
                                  : (english ? 'Hide password' : 'إخفاء كلمة المرور'),
                              onPressed: () => setState(() => _hidePassword = !_hidePassword),
                              icon: Icon(
                                _hidePassword
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                                color: const Color(0xFF64748B),
                              ),
                            ),
                          ),
                          validator: (value) => value == null || value.isEmpty
                              ? (english ? 'Enter your password' : 'اكتب كلمة المرور')
                              : null,
                        ),
                        if (!configured || _errorMessage != null) ...[
                          const SizedBox(height: 18),
                          Container(
                            padding: const EdgeInsets.all(13),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFF1F0),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFF5D0CC)),
                            ),
                            child: Text(
                              _errorMessage ??
                                  (english
                                      ? 'We could not connect right now. Please try again later.'
                                      : 'تعذر الاتصال حاليًا. حاول مرة أخرى لاحقًا.'),
                              textAlign: TextAlign.start,
                              style: const TextStyle(
                                color: Color(0xFF9F302B),
                                fontSize: 13,
                                height: 1.5,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 30),
                        SizedBox(
                          height: 54,
                          child: FilledButton(
                            onPressed: submittingOrUnavailable(configured),
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFF2563EB),
                              foregroundColor: Colors.white,
                              disabledBackgroundColor: const Color(0xFF93B4F5),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(13),
                              ),
                              elevation: 0,
                            ),
                            child: _submitting
                                ? const SizedBox(
                                    width: 21,
                                    height: 21,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Text(
                                    english ? 'Sign In' : 'تسجيل الدخول',
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                          ),
                        ),
                      ],
                    ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  VoidCallback? submittingOrUnavailable(bool configured) =>
      _submitting || !configured ? null : _signIn;

  InputDecoration _inputDecoration({
    required String hint,
    required IconData icon,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
      prefixIcon: Icon(icon, color: const Color(0xFF2563EB)),
      filled: true,
      fillColor: const Color(0xFFF8FAFC),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(color: Color(0xFF2563EB), width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(color: Color(0xFFDC2626)),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(color: Color(0xFFDC2626)),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: const TextStyle(
        color: Color(0xFF111827),
        fontSize: 13,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}
).hasMatch(username)) {
                              return english
                                  ? 'Use 3–40 characters: letters, numbers, dots, underscores, or hyphens.'
                                  : 'اسم المستخدم لازم يكون من 3 لـ 40 حرف، ويقبل الحروف الإنجليزية والأرقام والنقطة والشرطة فقط.';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 22),
                        _FieldLabel(english ? 'Password' : 'كلمة المرور'),
                        const SizedBox(height: 9),
                        TextFormField(
                          controller: _passwordController,
                          onChanged: (_) {
                            if (_errorMessage != null) {
                              setState(() => _errorMessage = null);
                            }
                          },
                          obscureText: _hidePassword,
                          textDirection: TextDirection.ltr,
                          textAlign: TextAlign.left,
                          textInputAction: TextInputAction.done,
                          autofillHints: const [AutofillHints.password],
                          onFieldSubmitted: (_) => _signIn(),
                          decoration: _inputDecoration(
                            hint: english ? 'Password' : 'كلمة المرور',
                            icon: Icons.lock_outline_rounded,
                          ).copyWith(
                            suffixIcon: IconButton(
                              tooltip: _hidePassword
                                  ? (english ? 'Show password' : 'إظهار كلمة المرور')
                                  : (english ? 'Hide password' : 'إخفاء كلمة المرور'),
                              onPressed: () => setState(() => _hidePassword = !_hidePassword),
                              icon: Icon(
                                _hidePassword
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                                color: const Color(0xFF64748B),
                              ),
                            ),
                          ),
                          validator: (value) => value == null || value.isEmpty
                              ? (english ? 'Enter your password' : 'اكتب كلمة المرور')
                              : null,
                        ),
                        if (!configured || _errorMessage != null) ...[
                          const SizedBox(height: 18),
                          Container(
                            padding: const EdgeInsets.all(13),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFF1F0),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFF5D0CC)),
                            ),
                            child: Text(
                              _errorMessage ??
                                  (english
                                      ? 'We could not connect right now. Please try again later.'
                                      : 'تعذر الاتصال حاليًا. حاول مرة أخرى لاحقًا.'),
                              textAlign: TextAlign.start,
                              style: const TextStyle(
                                color: Color(0xFF9F302B),
                                fontSize: 13,
                                height: 1.5,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 30),
                        SizedBox(
                          height: 54,
                          child: FilledButton(
                            onPressed: submittingOrUnavailable(configured),
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFF2563EB),
                              foregroundColor: Colors.white,
                              disabledBackgroundColor: const Color(0xFF93B4F5),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(13),
                              ),
                              elevation: 0,
                            ),
                            child: _submitting
                                ? const SizedBox(
                                    width: 21,
                                    height: 21,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Text(
                                    english ? 'Sign In' : 'تسجيل الدخول',
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                          ),
                        ),
                      ],
                    ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  VoidCallback? submittingOrUnavailable(bool configured) =>
      _submitting || !configured ? null : _signIn;

  InputDecoration _inputDecoration({
    required String hint,
    required IconData icon,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
      prefixIcon: Icon(icon, color: const Color(0xFF2563EB)),
      filled: true,
      fillColor: const Color(0xFFF8FAFC),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(color: Color(0xFF2563EB), width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(color: Color(0xFFDC2626)),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(color: Color(0xFFDC2626)),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: const TextStyle(
        color: Color(0xFF111827),
        fontSize: 13,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}
).hasMatch(username)) {
                              return english
                                  ? 'Use 3–40 characters: letters, numbers, dots, underscores, or hyphens.'
                                  : 'اسم المستخدم لازم يكون من 3 لـ 40 حرف، ويقبل الحروف الإنجليزية والأرقام والنقطة والشرطة فقط.';
                            }
                            return null;
                          },
                        const SizedBox(height: 22),
                        _FieldLabel(english ? 'Password' : 'كلمة المرور'),
                        const SizedBox(height: 9),
                        TextFormField(
                          controller: _passwordController,
                          onChanged: (_) {
                            if (_errorMessage != null) {
                              setState(() => _errorMessage = null);
                            }
                          },
                          obscureText: _hidePassword,
                          textDirection: TextDirection.ltr,
                          textAlign: TextAlign.left,
                          autocorrect: false,
                          enableSuggestions: false,
                          textInputAction: TextInputAction.done,
                          autofillHints: const [AutofillHints.password],
                          onFieldSubmitted: (_) => _signIn(),
                          decoration: _inputDecoration(
                            hint: english ? 'Password' : 'كلمة المرور',
                            icon: Icons.lock_outline_rounded,
                          ).copyWith(
                            suffixIcon: IconButton(
                              tooltip: _hidePassword
                                  ? (english ? 'Show password' : 'إظهار كلمة المرور')
                                  : (english ? 'Hide password' : 'إخفاء كلمة المرور'),
                              onPressed: () => setState(() => _hidePassword = !_hidePassword),
                              icon: Icon(
                                _hidePassword
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                                color: const Color(0xFF64748B),
                              ),
                            ),
                          ),
                          validator: (value) => value == null || value.isEmpty
                              ? (english ? 'Enter your password' : 'اكتب كلمة المرور')
                              : null,
                        ),
                        if (!configured || _errorMessage != null) ...[
                          const SizedBox(height: 18),
                          Container(
                            padding: const EdgeInsets.all(13),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFF1F0),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFF5D0CC)),
                            ),
                            child: Text(
                              _errorMessage ??
                                  (english
                                      ? 'We could not connect right now. Please try again later.'
                                      : 'تعذر الاتصال حاليًا. حاول مرة أخرى لاحقًا.'),
                              textAlign: TextAlign.start,
                              style: const TextStyle(
                                color: Color(0xFF9F302B),
                                fontSize: 13,
                                height: 1.5,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 30),
                        SizedBox(
                          height: 54,
                          child: FilledButton(
                            onPressed: submittingOrUnavailable(configured),
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFF2563EB),
                              foregroundColor: Colors.white,
                              disabledBackgroundColor: const Color(0xFF93B4F5),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(13),
                              ),
                              elevation: 0,
                            ),
                            child: _submitting
                                ? const SizedBox(
                                    width: 21,
                                    height: 21,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Text(
                                    english ? 'Sign In' : 'تسجيل الدخول',
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                          ),
                        ),
                      ],
                    ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  VoidCallback? submittingOrUnavailable(bool configured) =>
      _submitting || !configured ? null : _signIn;

  InputDecoration _inputDecoration({
    required String hint,
    required IconData icon,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
      prefixIcon: Icon(icon, color: const Color(0xFF2563EB)),
      filled: true,
      fillColor: const Color(0xFFF8FAFC),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(color: Color(0xFF2563EB), width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(color: Color(0xFFDC2626)),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(color: Color(0xFFDC2626)),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: const TextStyle(
        color: Color(0xFF111827),
        fontSize: 13,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}
).hasMatch(username)) {
                              return english
                                  ? 'Use 3–40 characters: letters, numbers, dots, underscores, or hyphens.'
                                  : 'اسم المستخدم لازم يكون من 3 لـ 40 حرف، ويقبل الحروف الإنجليزية والأرقام والنقطة والشرطة فقط.';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 22),
                        _FieldLabel(english ? 'Password' : 'كلمة المرور'),
                        const SizedBox(height: 9),
                        TextFormField(
                          controller: _passwordController,
                          onChanged: (_) {
                            if (_errorMessage != null) {
                              setState(() => _errorMessage = null);
                            }
                          },
                          obscureText: _hidePassword,
                          textDirection: TextDirection.ltr,
                          textAlign: TextAlign.left,
                          textInputAction: TextInputAction.done,
                          autofillHints: const [AutofillHints.password],
                          onFieldSubmitted: (_) => _signIn(),
                          decoration: _inputDecoration(
                            hint: english ? 'Password' : 'كلمة المرور',
                            icon: Icons.lock_outline_rounded,
                          ).copyWith(
                            suffixIcon: IconButton(
                              tooltip: _hidePassword
                                  ? (english ? 'Show password' : 'إظهار كلمة المرور')
                                  : (english ? 'Hide password' : 'إخفاء كلمة المرور'),
                              onPressed: () => setState(() => _hidePassword = !_hidePassword),
                              icon: Icon(
                                _hidePassword
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                                color: const Color(0xFF64748B),
                              ),
                            ),
                          ),
                          validator: (value) => value == null || value.isEmpty
                              ? (english ? 'Enter your password' : 'اكتب كلمة المرور')
                              : null,
                        ),
                        if (!configured || _errorMessage != null) ...[
                          const SizedBox(height: 18),
                          Container(
                            padding: const EdgeInsets.all(13),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFF1F0),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFF5D0CC)),
                            ),
                            child: Text(
                              _errorMessage ??
                                  (english
                                      ? 'We could not connect right now. Please try again later.'
                                      : 'تعذر الاتصال حاليًا. حاول مرة أخرى لاحقًا.'),
                              textAlign: TextAlign.start,
                              style: const TextStyle(
                                color: Color(0xFF9F302B),
                                fontSize: 13,
                                height: 1.5,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 30),
                        SizedBox(
                          height: 54,
                          child: FilledButton(
                            onPressed: submittingOrUnavailable(configured),
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFF2563EB),
                              foregroundColor: Colors.white,
                              disabledBackgroundColor: const Color(0xFF93B4F5),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(13),
                              ),
                              elevation: 0,
                            ),
                            child: _submitting
                                ? const SizedBox(
                                    width: 21,
                                    height: 21,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Text(
                                    english ? 'Sign In' : 'تسجيل الدخول',
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                          ),
                        ),
                      ],
                    ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  VoidCallback? submittingOrUnavailable(bool configured) =>
      _submitting || !configured ? null : _signIn;

  InputDecoration _inputDecoration({
    required String hint,
    required IconData icon,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
      prefixIcon: Icon(icon, color: const Color(0xFF2563EB)),
      filled: true,
      fillColor: const Color(0xFFF8FAFC),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(color: Color(0xFF2563EB), width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(color: Color(0xFFDC2626)),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(color: Color(0xFFDC2626)),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: const TextStyle(
        color: Color(0xFF111827),
        fontSize: 13,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}
