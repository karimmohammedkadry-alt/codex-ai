import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/security/app_lock_service.dart';
import 'app_lock_pattern_pad.dart';

String _normalizePinDigits(String value) => value.replaceAllMapped(
      RegExp('[٠-٩۰-۹]'),
      (match) {
        final code = match[0]!.codeUnitAt(0);
        final digit = code >= 0x0660 && code <= 0x0669
            ? code - 0x0660
            : code - 0x06F0;
        return String.fromCharCode(0x30 + digit);
      },
    );

class AppLockSettingsCard extends ConsumerStatefulWidget {
  const AppLockSettingsCard({super.key});

  @override
  ConsumerState<AppLockSettingsCard> createState() => _AppLockSettingsCardState();
}

class _AppLockSettingsCardState extends ConsumerState<AppLockSettingsCard> {
  AppLockConfig? _config;
  bool _loading = true;
  String? _loadedUserId;

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(sessionUserProvider).valueOrNull;
    if (user?.id != _loadedUserId) {
      _loadedUserId = user?.id;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _load(user?.id);
      });
    }
    final locale = Localizations.localeOf(context).languageCode;
    final arabic = locale == 'ar';
    return Card(
      child: ListTile(
        leading: const Icon(Icons.lock_outline_rounded, color: Color(0xFF5478D4)),
        title: Text(arabic ? 'قفل التطبيق App Lock' : 'App Lock'),
        subtitle: Text(
          _loading
              ? (arabic ? 'جارٍ التحقق من الإعدادات…' : 'Checking settings…')
              : _config == null
                  ? (arabic ? 'غير مفعّل — اختر طريقة حماية التطبيق' : 'Off — choose an app protection method')
                  : (arabic
                      ? 'مفعّل • ${_methodLabel(_config!.method, true)}'
                      : 'Enabled • ${_methodLabel(_config!.method, false)}'),
        ),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: _loading || user == null ? null : () => _openDialog(user.id, arabic),
      ),
    );
  }

  Future<void> _load(String? userId) async {
    if (userId == null) {
      if (mounted) setState(() { _config = null; _loading = false; });
      return;
    }
    if (mounted) setState(() => _loading = true);
    try {
      final config = await ref.read(appLockServiceProvider).readConfig(userId);
      if (mounted && _loadedUserId == userId) {
        setState(() { _config = config; _loading = false; });
      }
    } catch (_) {
      if (mounted && _loadedUserId == userId) setState(() => _loading = false);
    }
  }

  Future<void> _openDialog(String userId, bool arabic) async {
    final service = ref.read(appLockServiceProvider);
    final biometrics = await service.availableBiometrics();
    if (!mounted) return;
    var method = _config?.method ?? AppLockMethod.pin;
    var timeout = _config?.timeoutMinutes ?? 1;
    var biometricEnabled = _config?.biometricEnabled == true && biometrics.isNotEmpty;
    var secret = '';
    var confirmation = '';
    var firstPattern = '';
    var secondPattern = '';
    var saving = false;
    String? error;

    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final isPattern = method == AppLockMethod.pattern;
          final isPin = method == AppLockMethod.pin;
          final title = arabic ? 'إعداد قفل التطبيق' : 'Set up App Lock';
          final secretLabel = isPin
              ? (arabic ? 'رمز PIN (من 4 إلى 8 أرقام)' : 'PIN (4 to 8 digits)')
              : (arabic ? 'كلمة المرور' : 'Password');
          return AlertDialog(
            title: Text(title),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      arabic
                          ? 'اختر وسيلة القفل الأساسية. يمكنك إضافة تحقق الجهاز كبصمة أو وجه إذا كان مدعومًا.'
                          : 'Choose a primary lock method. Device biometrics can be added when supported.',
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<AppLockMethod>(
                      value: method,
                      decoration: InputDecoration(
                        labelText: arabic ? 'طريقة القفل' : 'Lock method',
                        border: const OutlineInputBorder(),
                      ),
                      items: [
                        DropdownMenuItem(value: AppLockMethod.pin, child: Text(arabic ? 'رمز PIN' : 'PIN')),
                        DropdownMenuItem(value: AppLockMethod.pattern, child: Text(arabic ? 'رسم نمط' : 'Pattern')),
                        DropdownMenuItem(value: AppLockMethod.password, child: Text(arabic ? 'كلمة مرور' : 'Password')),
                      ],
                      onChanged: saving ? null : (value) => setDialogState(() {
                        if (value == null) return;
                        method = value;
                        secret = '';
                        confirmation = '';
                        firstPattern = '';
                        secondPattern = '';
                        error = null;
                      }),
                    ),
                    const SizedBox(height: 14),
                    if (isPattern) ...[
                      Text(arabic ? 'ارسم النمط الأول (4 نقاط على الأقل)' : 'Draw your pattern (at least 4 dots)'),
                      const SizedBox(height: 8),
                      AppLockPatternPad(
                        key: ValueKey('first-${method.name}'),
                        onComplete: (value) => setDialogState(() {
                          firstPattern = value;
                          error = null;
                        }),
                      ),
                      const SizedBox(height: 10),
                      Text(arabic ? 'أعد رسم النمط للتأكيد' : 'Draw it again to confirm'),
                      const SizedBox(height: 8),
                      AppLockPatternPad(
                        key: ValueKey('second-${method.name}'),
                        onComplete: (value) => setDialogState(() {
                          secondPattern = value;
                          error = null;
                        }),
                      ),
                      Text(
                        arabic
                            ? 'النمط الأول: ${firstPattern.isEmpty ? 'لم يكتمل بعد' : 'تم'} • التأكيد: ${secondPattern.isEmpty ? 'لم يكتمل بعد' : 'تم'}'
                            : 'First: ${firstPattern.isEmpty ? 'not set' : 'set'} • Confirmation: ${secondPattern.isEmpty ? 'not set' : 'set'}',
                        style: Theme.of(dialogContext).textTheme.bodySmall,
                      ),
                    ] else ...[
                      TextField(
                        obscureText: true,
                        keyboardType: isPin ? TextInputType.number : TextInputType.visiblePassword,
                        inputFormatters: isPin
                            ? [FilteringTextInputFormatter.allow(RegExp('[0-9٠-٩۰-۹]')), LengthLimitingTextInputFormatter(8)]
                            : const [],
                        onChanged: (value) => secret = isPin ? _normalizePinDigits(value) : value,
                        decoration: InputDecoration(
                          labelText: secretLabel,
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        obscureText: true,
                        keyboardType: isPin ? TextInputType.number : TextInputType.visiblePassword,
                        inputFormatters: isPin
                            ? [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(8)]
                            : const [],
                        onChanged: (value) => confirmation = isPin ? _normalizePinDigits(value) : value,
                        decoration: InputDecoration(
                          labelText: arabic ? 'تأكيد وسيلة القفل' : 'Confirm lock method',
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    DropdownButtonFormField<int>(
                      value: timeout,
                      decoration: InputDecoration(
                        labelText: arabic ? 'القفل بعد مغادرة التطبيق' : 'Lock after leaving app',
                        border: const OutlineInputBorder(),
                      ),
                      items: [
                        DropdownMenuItem(value: 0, child: Text(arabic ? 'فورًا' : 'Immediately')),
                        DropdownMenuItem(value: 1, child: Text(arabic ? 'دقيقة واحدة' : '1 minute')),
                        DropdownMenuItem(value: 5, child: Text(arabic ? '5 دقائق' : '5 minutes')),
                        DropdownMenuItem(value: 15, child: Text(arabic ? '15 دقيقة' : '15 minutes')),
                      ],
                      onChanged: (value) => setDialogState(() => timeout = value ?? 1),
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: biometricEnabled,
                      onChanged: biometrics.isEmpty
                          ? null
                          : (value) => setDialogState(() => biometricEnabled = value),
                      title: Text(arabic ? 'استخدام بصمة الجهاز / الوجه' : 'Use device fingerprint / face'),
                      subtitle: Text(
                        biometrics.isEmpty
                            ? (arabic ? 'لا توجد وسيلة تحقق بيومترية مسجلة أو مدعومة.' : 'No enrolled or supported biometric method found.')
                            : (arabic ? 'يتم التحقق بواسطة نظام الجهاز، دون تخزين بيانات البصمة داخل CODEX.' : 'Verified by the device OS; CODEX never stores biometric data.'),
                      ),
                    ),
                    if (error != null) ...[
                      const SizedBox(height: 8),
                      Text(error!, style: TextStyle(color: Theme.of(dialogContext).colorScheme.error)),
                    ],
                    if (saving) const LinearProgressIndicator(),
                  ],
                ),
              ),
            ),
            actions: [
              if (_config != null)
                TextButton(
                  onPressed: saving
                      ? null
                      : () async {
                          setDialogState(() => saving = true);
                          try {
                            await service.disable(userId);
                            if (dialogContext.mounted) Navigator.of(dialogContext).pop(true);
                          } catch (_) {
                            setDialogState(() { saving = false; error = arabic ? 'تعذر تعطيل القفل.' : 'Could not disable the lock.'; });
                          }
                        },
                  child: Text(arabic ? 'تعطيل القفل' : 'Turn off'),
                ),
              TextButton(
                onPressed: saving ? null : () => Navigator.of(dialogContext).pop(false),
                child: Text(arabic ? 'إلغاء' : 'Cancel'),
              ),
              FilledButton(
                onPressed: saving
                    ? null
                    : () async {
                        final chosenSecret = isPattern ? firstPattern : secret;
                        final confirmed = isPattern ? secondPattern : confirmation;
                        final valid = isPattern
                            ? chosenSecret.isNotEmpty && chosenSecret == confirmed
                            : isPin
                                ? RegExp(r'^\d{4,8}$').hasMatch(chosenSecret) && chosenSecret == confirmed
                                : chosenSecret.length >= 8 && chosenSecret == confirmed;
                        if (!valid) {
                          setDialogState(() => error = isPattern
                              ? (arabic ? 'ارسم نمطًا من 4 نقاط على الأقل وأعد رسمه بنفس الترتيب.' : 'Draw at least 4 dots and repeat the same pattern.')
                              : isPin
                                  ? (arabic ? 'أدخل PIN من 4 إلى 8 أرقام متطابقة.' : 'Enter a matching PIN of 4 to 8 digits.')
                                  : (arabic ? 'كلمة المرور يجب أن تكون 8 أحرف على الأقل ومتطابقة.' : 'Password must be at least 8 characters and match.'));
                          return;
                        }
                        setDialogState(() => saving = true);
                        try {
                          await service.configure(
                            userId: userId,
                            method: method,
                            secret: chosenSecret,
                            timeoutMinutes: timeout,
                            biometricEnabled: biometricEnabled,
                          );
                          if (dialogContext.mounted) Navigator.of(dialogContext).pop(true);
                        } catch (_) {
                          setDialogState(() {
                            saving = false;
                            error = arabic ? 'تعذر حفظ إعداد القفل على هذا الجهاز.' : 'Could not securely save the lock on this device.';
                          });
                        }
                      },
                child: Text(arabic ? 'حفظ وتفعيل' : 'Save & enable'),
              ),
            ],
          );
        },
      ),
    );
    if (saved == true && mounted) {
      ref.read(appLockConfigRevisionProvider.notifier).state++;
      await _load(userId);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(arabic ? 'تم تحديث إعداد قفل التطبيق على هذا الجهاز.' : 'App Lock settings updated on this device.')),
      );
    }
  }

  String _methodLabel(AppLockMethod method, bool arabic) {
    switch (method) {
      case AppLockMethod.pin:
        return arabic ? 'PIN' : 'PIN';
      case AppLockMethod.pattern:
        return arabic ? 'نمط' : 'Pattern';
      case AppLockMethod.password:
        return arabic ? 'كلمة مرور' : 'Password';
    }
  }
}
).hasMatch(chosenSecret) && chosenSecret == confirmed
                                : chosenSecret.length >= 8 && chosenSecret == confirmed;
                        if (!valid) {
                          setDialogState(() => error = isPattern
                              ? (arabic ? 'ارسم نمطًا من 4 نقاط على الأقل وأعد رسمه بنفس الترتيب.' : 'Draw at least 4 dots and repeat the same pattern.')
                              : isPin
                                  ? (arabic ? 'أدخل PIN من 4 إلى 8 أرقام متطابقة.' : 'Enter a matching PIN of 4 to 8 digits.')
                                  : (arabic ? 'كلمة المرور يجب أن تكون 8 أحرف على الأقل ومتطابقة.' : 'Password must be at least 8 characters and match.'));
                          return;
                        }
                        setDialogState(() => saving = true);
                        try {
                          await service.configure(
                            userId: userId,
                            method: method,
                            secret: chosenSecret,
                            timeoutMinutes: timeout,
                            biometricEnabled: biometricEnabled,
                          );
                          if (dialogContext.mounted) Navigator.of(dialogContext).pop(true);
                        } catch (_) {
                          setDialogState(() {
                            saving = false;
                            error = arabic ? 'تعذر حفظ إعداد القفل على هذا الجهاز.' : 'Could not securely save the lock on this device.';
                          });
                        }
                      },
                child: Text(arabic ? 'حفظ وتفعيل' : 'Save & enable'),
              ),
            ],
          );
        },
      ),
    );
    if (saved == true && mounted) {
      ref.read(appLockConfigRevisionProvider.notifier).state++;
      await _load(userId);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(arabic ? 'تم تحديث إعداد قفل التطبيق على هذا الجهاز.' : 'App Lock settings updated on this device.')),
      );
    }
  }

  String _methodLabel(AppLockMethod method, bool arabic) {
    switch (method) {
      case AppLockMethod.pin:
        return arabic ? 'PIN' : 'PIN';
      case AppLockMethod.pattern:
        return arabic ? 'نمط' : 'Pattern';
      case AppLockMethod.password:
        return arabic ? 'كلمة مرور' : 'Password';
    }
  }
}
