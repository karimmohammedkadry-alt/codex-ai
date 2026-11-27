import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/providers/core_providers.dart';
import '../domain/profile_validation.dart';

class ProfilePage extends ConsumerStatefulWidget {
  const ProfilePage({super.key});

  @override
  ConsumerState<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends ConsumerState<ProfilePage> {
  final _newPassword = TextEditingController();
  final _confirmPassword = TextEditingController();
  bool _changing = false;
  bool _showPassword = false;
  bool _showConfirmation = false;

  @override
  void dispose() {
    _newPassword.dispose();
    _confirmPassword.dispose();
    super.dispose();
  }

  Future<void> _changePassword() async {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final value = _newPassword.text;
    final validationError = passwordChangeValidationError(
      password: value,
      confirmation: _confirmPassword.text,
    );
    if (validationError == 'too_short') {
      _message(isArabic ? 'كلمة المرور يجب ألا تقل عن 10 أحرف' : 'Password must be at least 10 characters');
      return;
    }
    if (validationError == 'mismatch') {
      _message(isArabic ? 'تأكيد كلمة المرور غير مطابق' : 'Password confirmation does not match');
      return;
    }

    setState(() => _changing = true);
    try {
      await ref.read(authServiceProvider).updatePassword(value);
      _newPassword.clear();
      _confirmPassword.clear();
      _message(isArabic ? 'تم تحديث كلمة المرور بنجاح' : 'Password updated successfully');
    } catch (_) {
      _message(isArabic ? 'تعذر تحديث كلمة المرور. تحقق من الاتصال وحاول مجددًا.' : 'Could not update the password. Check your connection and try again.');
    } finally {
      if (mounted) setState(() => _changing = false);
    }
  }

  void _message(String value) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final user = ref.watch(sessionUserProvider).valueOrNull;
    final username = user?.userMetadata?['username']?.toString() ?? '—';
    final fullName = user?.userMetadata?['full_name']?.toString() ?? username;
    final email = user?.email ?? '—';

    return Directionality(
      textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(title: Text(isArabic ? 'الملف الشخصي' : 'Profile')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    const CircleAvatar(radius: 36, child: Icon(Icons.person_outline, size: 36)),
                    const SizedBox(height: 12),
                    Text(fullName, style: Theme.of(context).textTheme.titleLarge, textAlign: TextAlign.center),
                    const SizedBox(height: 4),
                    Text('@$username', textDirection: TextDirection.ltr),
                    const SizedBox(height: 16),
                    const Divider(),
                    _ProfileDetail(
                      icon: Icons.alternate_email,
                      label: isArabic ? 'البريد الإلكتروني' : 'Email address',
                      value: email,
                    ),
                    _ProfileDetail(
                      icon: Icons.badge_outlined,
                      label: isArabic ? 'اسم المستخدم' : 'Username',
                      value: username,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 22),
            Text(
              isArabic ? 'أمان الحساب' : 'Account security',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(isArabic ? 'تغيير كلمة المرور' : 'Change password', style: Theme.of(context).textTheme.titleSmall),
                    const SizedBox(height: 6),
                    Text(
                      isArabic ? 'استخدم كلمة مرور لا تقل عن 10 أحرف، وأعد كتابتها للتأكيد.' : 'Use a password with at least 10 characters and enter it again to confirm.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _newPassword,
                      obscureText: !_showPassword,
                      autofillHints: const [AutofillHints.newPassword],
                      decoration: InputDecoration(
                        labelText: isArabic ? 'كلمة المرور الجديدة' : 'New password',
                        border: const OutlineInputBorder(),
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          tooltip: isArabic ? 'إظهار أو إخفاء كلمة المرور' : 'Show or hide password',
                          onPressed: () => setState(() => _showPassword = !_showPassword),
                          icon: Icon(_showPassword ? Icons.visibility_off : Icons.visibility),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _confirmPassword,
                      obscureText: !_showConfirmation,
                      decoration: InputDecoration(
                        labelText: isArabic ? 'تأكيد كلمة المرور' : 'Confirm password',
                        border: const OutlineInputBorder(),
                        prefixIcon: const Icon(Icons.verified_user_outlined),
                        suffixIcon: IconButton(
                          tooltip: isArabic ? 'إظهار أو إخفاء التأكيد' : 'Show or hide confirmation',
                          onPressed: () => setState(() => _showConfirmation = !_showConfirmation),
                          icon: Icon(_showConfirmation ? Icons.visibility_off : Icons.visibility),
                        ),
                      ),
                      onSubmitted: (_) { if (!_changing) _changePassword(); },
                    ),
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      onPressed: _changing ? null : _changePassword,
                      icon: _changing
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.lock_reset),
                      label: Text(_changing
                          ? (isArabic ? 'جارٍ التحديث...' : 'Updating...')
                          : (isArabic ? 'تحديث كلمة المرور' : 'Update password')),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                leading: const Icon(Icons.admin_panel_settings_outlined),
                title: Text(isArabic ? 'حساب مُدار مركزيًا' : 'Centrally managed account'),
                subtitle: Text(isArabic
                    ? 'بيانات الهوية والصلاحيات يديرها مسؤول النظام. هذه الصفحة لا تغيّر الدور أو صلاحيات الوصول.'
                    : 'Identity and access permissions are managed by the system administrator. This page does not change roles or access rights.'),
              ),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: () => context.pop(),
              icon: const Icon(Icons.arrow_back),
              label: Text(isArabic ? 'رجوع' : 'Back'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileDetail extends StatelessWidget {
  const _ProfileDetail({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          children: [
            Icon(icon, size: 19, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 10),
            Expanded(child: Text(label, style: Theme.of(context).textTheme.bodySmall)),
            const SizedBox(width: 12),
            Flexible(child: Text(value, textAlign: TextAlign.end, maxLines: 2, overflow: TextOverflow.ellipsis)),
          ],
        ),
      );
}
