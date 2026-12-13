import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/security/app_lock_service.dart';
import 'app_lock_pattern_pad.dart';

String _normalizeLockPinDigits(String value) => value.replaceAllMapped(
      RegExp('[٠-٩۰-۹]'),
      (match) {
        final code = match[0]!.codeUnitAt(0);
        final digit = code >= 0x0660 && code <= 0x0669
            ? code - 0x0660
            : code - 0x06F0;
        return String.fromCharCode(0x30 + digit);
      },
    );

class AppLockGuard extends ConsumerStatefulWidget {
  const AppLockGuard({required this.child, super.key});
  final Widget child;

  @override
  ConsumerState<AppLockGuard> createState() => _AppLockGuardState();
}

class _AppLockGuardState extends ConsumerState<AppLockGuard>
    with WidgetsBindingObserver {
  AppLockConfig? _config;
  String? _userId;
  int _seenConfigRevision = -1;
  bool _loading = false;
  bool _loadFailed = false;
  bool _locked = false;
  bool _privacyShield = false;
  bool _busy = false;
  String? _error;
  final _secretController = TextEditingController();
  DateTime? _backgroundedAt;
  DateTime? _blockedUntil;
  Timer? _cooldownTimer;
  int _cooldownSeconds = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _secretController.dispose();
    _cooldownTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      _backgroundedAt ??= DateTime.now();
      if (mounted) setState(() => _privacyShield = true);
      return;
    }
    if (state == AppLifecycleState.resumed) {
      final config = _config;
      final elapsed = _backgroundedAt == null
          ? Duration.zero
          : DateTime.now().difference(_backgroundedAt!);
      final shouldLock = config != null &&
          (config.timeoutMinutes == 0 ||
              elapsed >= Duration(minutes: config.timeoutMinutes));
      _backgroundedAt = null;
      if (mounted) {
        setState(() {
          _privacyShield = false;
          if (shouldLock) {
            _locked = true;
            _error = null;
            _secretController.clear();
          }
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(sessionUserProvider).valueOrNull;
    final configRevision = ref.watch(appLockConfigRevisionProvider);
    final nextUserId = user?.id;
    if (nextUserId != _userId) {
      _cooldownTimer?.cancel();
      _cooldownSeconds = 0;
      _blockedUntil = null;
      _userId = nextUserId;
      _busy = false;
      _secretController.clear();
      _config = null;
      _loadFailed = false;
      _locked = false;
      _loading = nextUserId != null;
      _seenConfigRevision = configRevision;
      _error = null;
      _backgroundedAt = null;
      if (nextUserId != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _load(nextUserId));
      }
    } else if (configRevision != _seenConfigRevision) {
      _seenConfigRevision = configRevision;
      _loading = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final currentUserId = _userId;
        if (currentUserId != null) _load(currentUserId);
      });
    }

    if (user == null) return widget.child;
    if (_loading) {
      return Stack(
        fit: StackFit.expand,
        children: [widget.child, const ColoredBox(color: Colors.black)],
      );
    }
    if (_loadFailed) {
      return _buildRecoveryScreen(context);
    }
    if (_locked && _config != null) {
      return Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          Positioned.fill(child: _buildLockScreen(context)),
        ],
      );
    }
    if (_privacyShield) {
      return Stack(
        fit: StackFit.expand,
        children: [widget.child, const ColoredBox(color: Color(0xFF10131B))],
      );
    }
    return widget.child;
  }

  Future<void> _load(String userId) async {
    try {
      final service = ref.read(appLockServiceProvider);
      final config = await service.readConfig(userId);
      final remaining = config == null ? 0 : await service.remainingLockoutSeconds(userId);
      if (!mounted || _userId != userId) return;
      setState(() {
        _config = config;
        _loading = false;
        _locked = config != null;
      });
      if (remaining > 0) _startCooldown(remaining);
    } catch (_) {
      if (!mounted || _userId != userId) return;
      setState(() {
        _config = null;
        _loading = false;
        _loadFailed = true;
        _locked = true;
      });
    }
  }

  Widget _buildLockScreen(BuildContext context) {
    final config = _config!;
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    final isPin = config.method == AppLockMethod.pin;
    final isPattern = config.method == AppLockMethod.pattern;
    final windowsHello = defaultTargetPlatform == TargetPlatform.windows;
    final blocked = _cooldownSeconds > 0;
    final colorScheme = Theme.of(context).colorScheme;
    return Material(
      color: colorScheme.surface,
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.lock_rounded, size: 58, color: Color(0xFF5478D4)),
                  const SizedBox(height: 18),
                  Text(
                    'C O ᗪ Ξ X',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w900, letterSpacing: 2),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    arabic ? 'التطبيق مقفول' : 'App locked',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    arabic ? 'أكمل التحقق للوصول إلى مساحة العمل.' : 'Verify your identity to access the workspace.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 26),
                  if (isPattern) ...[
                    Text(arabic ? 'ارسم نمط القفل' : 'Draw your unlock pattern', textAlign: TextAlign.center),
                    const SizedBox(height: 10),
                    AppLockPatternPad(
                      key: ValueKey('unlock-${_userId ?? ''}'),
                      enabled: !_busy && !blocked,
                      onComplete: (value) {
                        if (value.isNotEmpty) _verify(value);
                      },
                    ),
                  ] else ...[
                    TextField(
                      controller: _secretController,
                      autofocus: true,
                      obscureText: true,
                      textAlign: TextAlign.center,
                      keyboardType: isPin ? TextInputType.number : TextInputType.visiblePassword,
                      inputFormatters: isPin ? [FilteringTextInputFormatter.allow(RegExp('[0-9٠-٩۰-۹]'))] : const [],
                      onSubmitted: (_) => _verify(isPin ? _normalizeLockPinDigits(_secretController.text) : _secretController.text),
                      decoration: InputDecoration(
                        labelText: isPin
                            ? (arabic ? 'أدخل رمز PIN' : 'Enter PIN')
                            : (arabic ? 'أدخل كلمة المرور' : 'Enter password'),
                        border: const OutlineInputBorder(),
                        prefixIcon: const Icon(Icons.key_rounded),
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: _busy || blocked ? null : () => _verify(isPin ? _normalizeLockPinDigits(_secretController.text) : _secretController.text),
                      child: Text(arabic ? 'فتح التطبيق' : 'Unlock'),
                    ),
                  ],
                  if (config.biometricEnabled) ...[
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _busy || blocked ? null : _verifyBiometric,
                      icon: const Icon(Icons.fingerprint_rounded),
                      label: Text(windowsHello
                          ? (arabic ? 'استخدام Windows Hello' : 'Use Windows Hello')
                          : (arabic ? 'استخدام بصمة الجهاز / الوجه' : 'Use fingerprint / face')),
                    ),
                  ],
                  if (_busy) ...[
                    const SizedBox(height: 12),
                    const LinearProgressIndicator(),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: colorScheme.error)),
                  ],
                  if (blocked) ...[
                    const SizedBox(height: 8),
                    Text(
                      arabic ? 'انتظر $_cooldownSeconds ثانية ثم حاول مجددًا.' : 'Try again in $_cooldownSeconds seconds.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                  const SizedBox(height: 18),
                  Text(
                    arabic
                        ? 'نسيت وسيلة القفل؟ سجّل الخروج ثم ادخل مجددًا بكلمة مرور حسابك.'
                        : 'Forgot your lock? Sign out and sign in again with your account password.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 10),
                  TextButton.icon(
                    onPressed: _busy ? null : _signOut,
                    icon: const Icon(Icons.logout_rounded),
                    label: Text(arabic ? 'تسجيل الخروج وإعادة ضبط القفل' : 'Sign out & reset local lock'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }


  Widget _buildRecoveryScreen(BuildContext context) {
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    return Material(
      color: Theme.of(context).colorScheme.surface,
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.shield_outlined, size: 56),
                  const SizedBox(height: 16),
                  Text(
                    arabic ? 'تعذر قراءة إعداد القفل الآمن' : 'Secure lock settings could not be read',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    arabic
                        ? 'تم إخفاء مساحة العمل احتياطيًا. سجّل الخروج ثم ادخل مجددًا، وبعدها أعد إعداد قفل التطبيق من هذا الجهاز.'
                        : 'The workspace is hidden for safety. Sign out, sign in again, then configure App Lock again on this device.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    onPressed: _signOut,
                    icon: const Icon(Icons.logout_rounded),
                    label: Text(arabic ? 'تسجيل الخروج وإعادة ضبط القفل' : 'Sign out & reset local lock'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _signOut() async {
    try {
      final userId = _userId;
      final client = ref.read(supabaseClientProvider);
      if (client == null) throw StateError('Authentication is unavailable.');
      // Never remove the local lock until the account session is actually closed.
      await client.auth.signOut();
      if (userId != null) {
        await ref.read(appLockServiceProvider).disable(userId);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = Localizations.localeOf(context).languageCode == 'ar'
            ? 'تعذر تأكيد تسجيل الخروج؛ ظل قفل التطبيق محفوظًا.'
            : 'Sign out could not be confirmed; the local app lock remains enabled.');
      }
    }
  }

  Future<void> _verify(String secret) async {
    final userId = _userId;
    if (_busy || _cooldownSeconds > 0 || secret.isEmpty || userId == null) return;
    setState(() { _busy = true; _error = null; });
    bool valid;
    try {
      valid = await ref.read(appLockServiceProvider).verify(userId, secret);
    } catch (_) {
      if (!mounted || _userId != userId) return;
      setState(() {
        _busy = false;
        _error = Localizations.localeOf(context).languageCode == 'ar'
            ? 'تعذر التحقق من بيانات القفل الآمن. سجّل الخروج وأعد ضبط القفل.'
            : 'Secure lock verification failed. Sign out and reset the lock.';
      });
      return;
    }
    if (!mounted || _userId != userId) return;
    setState(() => _busy = false);
    if (valid) {
      await _unlock(userId);
    } else {
      await _registerFailure(userId);
    }
  }

  Future<void> _verifyBiometric() async {
    final userId = _userId;
    if (_busy || _cooldownSeconds > 0 || userId == null) return;
    setState(() { _busy = true; _error = null; });
    final valid = await ref.read(appLockServiceProvider).authenticateBiometric();
    if (!mounted || _userId != userId) return;
    setState(() => _busy = false);
    if (valid) {
      await _unlock(userId);
    } else {
      setState(() => _error = Localizations.localeOf(context).languageCode == 'ar'
          ? 'لم ينجح التحقق. استخدم وسيلة القفل الأساسية.'
          : 'Verification failed. Use your primary lock method.');
    }
  }

  Future<void> _registerFailure(String userId) async {
    if (_userId != userId) return;
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    try {
      final cooldown = await ref.read(appLockServiceProvider).recordFailedAttempt(userId);
      if (!mounted || _userId != userId) return;
      setState(() {
        _secretController.clear();
        _error = arabic ? 'وسيلة القفل غير صحيحة. حاول مرة أخرى.' : 'Incorrect lock method. Try again.';
      });
      if (cooldown > 0) _startCooldown(cooldown);
    } catch (_) {
      if (!mounted || _userId != userId) return;
      setState(() {
        _secretController.clear();
        _error = arabic
            ? 'تعذر حفظ محاولة التحقق. أعد المحاولة بعد التأكد من التخزين الآمن.'
            : 'Could not save the verification attempt. Check secure storage and try again.';
      });
    }
  }

  void _startCooldown(int seconds) {
    if (seconds <= 0) return;
    _cooldownTimer?.cancel();
    _blockedUntil = DateTime.now().add(Duration(seconds: seconds));
    setState(() => _cooldownSeconds = seconds);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final remaining = _blockedUntil!.difference(DateTime.now()).inSeconds;
      setState(() => _cooldownSeconds = remaining.clamp(0, seconds).toInt());
      if (remaining <= 0) {
        timer.cancel();
        setState(() {
          _error = null;
          _blockedUntil = null;
        });
      }
    });
  }

  Future<void> _unlock(String userId) async {
    if (_userId != userId) return;
    try {
      await ref.read(appLockServiceProvider).clearFailedAttempts(userId);
      if (!mounted || _userId != userId) return;
      _cooldownTimer?.cancel();
      setState(() {
        _locked = false;
        _error = null;
        _cooldownSeconds = 0;
        _blockedUntil = null;
        _secretController.clear();
      });
    } catch (_) {
      if (mounted && _userId == userId) {
        setState(() => _error = Localizations.localeOf(context).languageCode == 'ar'
            ? 'تعذر تحديث سجل محاولات القفل الآمن؛ لم يتم فتح التطبيق.'
            : 'Could not update secure lock attempts; the app remains locked.');
      }
    }
  }
}
