import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/theme/codex_theme.dart';
import '../../../core/security/access_policy.dart';

import 'settings_providers.dart';
import 'app_lock_settings_card.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = ref.watch(preferredLocaleProvider);
    final savedTheme = ref.watch(preferredThemeProvider);
    final theme = switch (savedTheme) {
      'dark' => 'dark',
      'system' => 'system',
      _ => 'light',
    };
    final notifications = ref.watch(notificationsEnabledProvider);
    final access = ref.watch(accessPolicyProvider);
    final user = ref.watch(sessionUserProvider).valueOrNull;
    final username = user?.userMetadata?['username']?.toString() ?? 'غير متاح';
    return Directionality(
      textDirection: locale == 'ar' ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(title: Text(locale == 'ar' ? 'الإعدادات' : 'Settings')),
        body: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 920), child: ListView(padding: const EdgeInsets.fromLTRB(18, 18, 18, 36), children: [
          _SettingsHero(locale: locale, username: username),
          const SizedBox(height: 14),
          Card(child: ListTile(
            leading: const CircleAvatar(child: Icon(Icons.person_outline)),
            title: Text(locale == 'ar' ? 'الحساب' : 'Account'),
            subtitle: Text(locale == 'ar' ? 'اسم المستخدم: $username' : 'Username: $username'),
            trailing: const Icon(Icons.verified_user_outlined),
          )),
          const SizedBox(height: 12),
          Card(child: ListTile(
            leading: const Icon(Icons.manage_accounts_outlined, color: CodexColors.primary),
            title: Text(locale == 'ar' ? 'الملف الشخصي' : 'User profile'),
            subtitle: Text(locale == 'ar' ? 'تعديل الاسم وكلمة المرور' : 'Edit display name and password'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/profile'),
          )),
          const SizedBox(height: 12),
          const AppLockSettingsCard(),
          const SizedBox(height: 12),
          if (access.maybeWhen(
            data: (p) => p.allows(CodexPermission.manageSettings) ||
                p.allows(CodexPermission.importClients),
            orElse: () => false,
          ))
            Card(child: ListTile(
              leading: const Icon(Icons.model_training_outlined, color: CodexColors.primary),
              title: Text(locale == 'ar' ? 'تدريب استيراد Excel' : 'Excel import training'),
              subtitle: Text(locale == 'ar' ? 'ارفع نموذجًا واحفظ طريقة مطابقة أعمدته لاستخدامها لاحقًا.' : 'Save a reusable column mapping from a sample workbook.'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/control-center/settings/excel-training'),
            )),
          if (access.maybeWhen(data: (p) => p.role == CodexRole.owner, orElse: () => false)) ...[
            const SizedBox(height: 12),
            Card(child: ListTile(
              leading: const Icon(Icons.monitor_heart_outlined, color: CodexColors.primary),
              title: Text(locale == 'ar' ? 'حالة النظام والسجلات' : 'System health & logs'),
              subtitle: Text(locale == 'ar' ? 'متابعة الأخطاء والتحذيرات وتشخيص أسبابها' : 'Review errors, warnings and diagnostic details'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/control-center/settings/system-logs'),
            )),
          ],
          const SizedBox(height: 12),
          _SectionTitle(locale == 'ar' ? 'التفضيلات' : 'Preferences'),
          Card(child: Column(children: [
            ListTile(
              leading: const Icon(Icons.language, color: CodexColors.primary),
              title: Text(locale == 'ar' ? 'لغة التطبيق' : 'App language'),
              subtitle: Text(locale == 'ar' ? 'العربية' : 'English'),
              trailing: DropdownButton<String>(value: locale, underline: const SizedBox(), items: const [
                DropdownMenuItem(value: 'ar', child: Text('العربية')),
                DropdownMenuItem(value: 'en', child: Text('English')),
              ], onChanged: (value) async {
                if (value == null) return;
                final previousLocale = ref.read(preferredLocaleProvider);
                ref.read(preferredLocaleProvider.notifier).state = value;
                try {
                  await ref.read(settingsRepositoryProvider).save(
                    locale: value,
                    themeMode: ref.read(preferredThemeProvider),
                    notificationsEnabled: ref.read(notificationsEnabledProvider),
                  );
                } catch (error, stackTrace) {
                  AppLogger.error('Language preference save failed', error, stackTrace);
                  ref.read(preferredLocaleProvider.notifier).state = previousLocale;
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(locale == 'ar' ? 'تعذر حفظ اللغة. حاول مرة أخرى.' : 'Could not save the language. Please try again.')), 
                  );
                }
              }),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.palette_outlined, color: CodexColors.primary),
              title: Text(locale == 'ar' ? 'المظهر' : 'Appearance'),
              subtitle: Text(switch (theme) {
                'dark' => locale == 'ar' ? 'داكن' : 'Dark',
                'system' => locale == 'ar' ? 'حسب الجهاز' : 'System',
                _ => locale == 'ar' ? 'فاتح' : 'Light',
              }),
              trailing: DropdownButton<String>(value: theme, underline: const SizedBox(), items: [
                DropdownMenuItem(value: 'light', child: Text(locale == 'ar' ? 'فاتح' : 'Light')),
                DropdownMenuItem(value: 'dark', child: Text(locale == 'ar' ? 'داكن' : 'Dark')),
                DropdownMenuItem(value: 'system', child: Text(locale == 'ar' ? 'حسب الجهاز' : 'System')),
              ], onChanged: (value) async {
                if (value == null) return;
                final previousTheme = ref.read(preferredThemeProvider);
                ref.read(preferredThemeProvider.notifier).state = value;
                try {
                  await ref.read(settingsRepositoryProvider).save(
                    locale: ref.read(preferredLocaleProvider),
                    themeMode: value,
                    notificationsEnabled: ref.read(notificationsEnabledProvider),
                  );
                } catch (error, stackTrace) {
                  AppLogger.error('Appearance preference save failed', error, stackTrace);
                  ref.read(preferredThemeProvider.notifier).state = previousTheme;
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(locale == 'ar' ? 'تعذر حفظ المظهر. حاول مرة أخرى.' : 'Could not save the appearance. Please try again.')), 
                  );
                }
              }),
            ),
            const Divider(height: 1),
            SwitchListTile(
              secondary: const Icon(Icons.notifications_active_outlined, color: CodexColors.primary),
              title: Text(locale == 'ar' ? 'الإشعارات داخل التطبيق' : 'In-app notifications'),
              value: notifications,
              onChanged: (value) async {
                final previousNotifications = ref.read(notificationsEnabledProvider);
                ref.read(notificationsEnabledProvider.notifier).state = value;
                try {
                  await ref.read(settingsRepositoryProvider).save(
                    locale: ref.read(preferredLocaleProvider),
                    themeMode: ref.read(preferredThemeProvider),
                    notificationsEnabled: value,
                  );
                } catch (error, stackTrace) {
                  AppLogger.error('Notification preference save failed', error, stackTrace);
                  ref.read(notificationsEnabledProvider.notifier).state = previousNotifications;
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(locale == 'ar' ? 'تعذر حفظ إعداد الإشعارات. حاول مرة أخرى.' : 'Could not save notification settings. Please try again.')), 
                  );
                }
              },
            ),
          ])),
          const SizedBox(height: 18),
          _SectionTitle(locale == 'ar' ? 'عن التطبيق' : 'About'),
          Card(child: Column(children: [
            ListTile(leading: const Icon(Icons.apps), title: const Text('C O ᗪ Ξ X System'), subtitle: Text(locale == 'ar' ? 'منصة إدارة الأعمال' : 'Business management platform')),
            const Divider(height: 1),
            ListTile(leading: const Icon(Icons.info_outline), title: Text(locale == 'ar' ? 'الإصدار' : 'Version'), trailing: const Text('2.0.0')),
            const Divider(height: 1),
            ListTile(leading: const Icon(Icons.privacy_tip_outlined), title: Text(locale == 'ar' ? 'حالة الاتصال' : 'Connection status'), subtitle: Text(user == null ? (locale == 'ar' ? 'لا توجد جلسة مستخدم نشطة' : 'No active user session') : (locale == 'ar' ? 'تم تسجيل الدخول' : 'Signed in'))),
          ])),
          const SizedBox(height: 16),
          OutlinedButton.icon(onPressed: () => context.pop(), icon: const Icon(Icons.arrow_back), label: Text(locale == 'ar' ? 'رجوع' : 'Back')),
          const SizedBox(height: 8),
        ]))),
      ),
    );
  }
}



class _SettingsHero extends StatelessWidget {
  const _SettingsHero({required this.locale, required this.username});
  final String locale;
  final String username;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(19),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.outlineVariant.withOpacity(.7)),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: colors.primary.withOpacity(.09),
              borderRadius: BorderRadius.circular(15),
            ),
            child: Icon(Icons.tune_rounded, color: colors.primary, size: 25),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CODEX CONTROL CENTER',
                  style: TextStyle(
                    color: colors.primary,
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.1,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  locale == 'ar' ? 'إعدادات مساحة العمل' : 'Workspace settings',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  locale == 'ar'
                      ? 'تحكم في حسابك وتفضيلات اللغة والمظهر والتنبيهات.'
                      : 'Manage your account, language, appearance, and notifications.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.5),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest.withOpacity(.55),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '${locale == 'ar' ? 'المستخدم' : 'User'}: $username',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w800),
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


class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.label);
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(start: 4, bottom: 2),
    child: Text(
      label,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(
        fontWeight: FontWeight.w900,
      ),
    ),
  );
}
