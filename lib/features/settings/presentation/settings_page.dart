import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/theme/codex_theme.dart';
import 'settings_providers.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = ref.watch(preferredLocaleProvider);
    final theme = ref.watch(preferredThemeProvider);
    final notifications = ref.watch(notificationsEnabledProvider);
    final user = ref.watch(sessionUserProvider).valueOrNull;
    final username = user?.userMetadata?['username']?.toString() ?? 'غير متاح';
    return Directionality(
      textDirection: locale == 'ar' ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(title: Text(locale == 'ar' ? 'الإعدادات' : 'Settings')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          Card(child: ListTile(
            leading: const CircleAvatar(child: Icon(Icons.person_outline)),
            title: Text(locale == 'ar' ? 'الحساب' : 'Account'),
            subtitle: Text('اسم المستخدم: $username'),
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
                ref.read(preferredLocaleProvider.notifier).state = value;
                final prefs = await SharedPreferences.getInstance();
                await prefs.setString('codex_locale', value);
              }),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.palette_outlined, color: CodexColors.primary),
              title: Text(locale == 'ar' ? 'المظهر' : 'Appearance'),
              subtitle: Text(theme == 'dark' ? (locale == 'ar' ? 'داكن' : 'Dark') : theme == 'system' ? (locale == 'ar' ? 'حسب الجهاز' : 'System') : (locale == 'ar' ? 'فاتح' : 'Light')),
              trailing: DropdownButton<String>(value: theme, underline: const SizedBox(), items: [
                DropdownMenuItem(value: 'light', child: Text(locale == 'ar' ? 'فاتح' : 'Light')),
                DropdownMenuItem(value: 'dark', child: Text(locale == 'ar' ? 'داكن' : 'Dark')),
                DropdownMenuItem(value: 'system', child: Text(locale == 'ar' ? 'حسب الجهاز' : 'System')),
              ], onChanged: (value) async {
                if (value == null) return;
                ref.read(preferredThemeProvider.notifier).state = value;
                final prefs = await SharedPreferences.getInstance();
                await prefs.setString('codex_theme', value);
              }),
            ),
            const Divider(height: 1),
            SwitchListTile(
              secondary: const Icon(Icons.notifications_active_outlined, color: CodexColors.primary),
              title: Text(locale == 'ar' ? 'الإشعارات داخل التطبيق' : 'In-app notifications'),
              value: notifications,
              onChanged: (value) async {
                ref.read(notificationsEnabledProvider.notifier).state = value;
                final prefs = await SharedPreferences.getInstance();
                await prefs.setBool('codex_notifications', value);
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
          Text(locale == 'ar' ? 'يتم حفظ تفضيلاتك على هذا الجهاز.' : 'Your preferences are saved on this device.', textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 11)),
        ]),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);
  final String title;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(start: 4, bottom: 8),
    child: Text(title, style: TextStyle(fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.onSurface)),
  );
}
