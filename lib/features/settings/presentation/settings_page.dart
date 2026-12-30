import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/theme/codex_theme.dart';
import '../../../core/config/app_config.dart';
import '../../../core/security/access_policy.dart';
import '../../../core/widgets/codex_page_header.dart';

import 'settings_providers.dart';
import 'app_lock_settings_card.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final preferences = ref.watch(userPreferencesProvider);
    final persisted = preferences.valueOrNull;
    final locale = persisted?.locale ?? ref.watch(preferredLocaleProvider);
    final theme = persisted?.themeMode ?? ref.watch(preferredThemeProvider);
    final notifications = persisted?.notificationsEnabled ?? ref.watch(notificationsEnabledProvider);
    final access = ref.watch(accessPolicyProvider);
    final user = ref.watch(sessionUserProvider).valueOrNull;
    final username = user?.userMetadata?['username']?.toString() ?? 'غير متاح';
    return Directionality(
      textDirection: locale == 'ar' ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(title: Text(locale == 'ar' ? 'الإعدادات' : 'Settings')),
        body: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 920), child: ListView(padding: const EdgeInsets.fromLTRB(18, 18, 18, 36), children: [
          CodexPageHeader(
            icon: Icons.tune_rounded,
            title: locale == 'ar' ? 'تخصيص CODEX' : 'Customize CODEX',
            subtitle: locale == 'ar' ? 'اضبط اللغة والمظهر والتنبيهات حسب طريقة عملك.' : 'Set language, appearance and notifications for your workflow.',
          ),
          const SizedBox(height: 14),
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
          const AppLockSettingsCard(),
          const SizedBox(height: 12),
          if (access.maybeWhen(data: (p) => p.allows(CodexPermission.manageSettings), orElse: () => false))
            Card(child: ListTile(
              leading: const Icon(Icons.model_training_outlined, color: CodexColors.primary),
              title: Text(locale == 'ar' ? 'تدريب استيراد Excel' : 'Excel import training'),
              subtitle: Text(locale == 'ar' ? 'ارفع نموذجًا واحفظ طريقة مطابقة أعمدته لاستخدامها لاحقًا.' : 'Save a reusable column mapping from a sample workbook.'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/settings/excel-training'),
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
                final previous = locale;
                ref.read(preferredLocaleProvider.notifier).state = value;
                try {
                  await ref.read(settingsRepositoryProvider).save(
                    locale: value,
                    themeMode: theme,
                    notificationsEnabled: notifications,
                  );
                  ref.invalidate(userPreferencesProvider);
                } catch (_) {
                  ref.read(preferredLocaleProvider.notifier).state = previous;
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('تعذر حفظ اللغة في قاعدة البيانات.')),
                  );
                }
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
                final previous = theme;
                ref.read(preferredThemeProvider.notifier).state = value;
                try {
                  await ref.read(settingsRepositoryProvider).save(
                    locale: locale,
                    themeMode: value,
                    notificationsEnabled: notifications,
                  );
                  ref.invalidate(userPreferencesProvider);
                } catch (_) {
                  ref.read(preferredThemeProvider.notifier).state = previous;
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('تعذر حفظ المظهر في قاعدة البيانات.')),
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
                final previous = ref.read(notificationsEnabledProvider);
                ref.read(notificationsEnabledProvider.notifier).state = value;
                try {
                  await ref.read(settingsRepositoryProvider).save(
                    locale: ref.read(preferredLocaleProvider),
                    themeMode: ref.read(preferredThemeProvider),
                    notificationsEnabled: value,
                  );
                  ref.invalidate(userPreferencesProvider);
                } catch (_) {
                  ref.read(notificationsEnabledProvider.notifier).state = previous;
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('تعذر حفظ إعداد الإشعارات في قاعدة البيانات.')),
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
          const _SystemHealthCard(),
          const SizedBox(height: 16),
          OutlinedButton.icon(onPressed: () => context.pop(), icon: const Icon(Icons.arrow_back), label: Text(locale == 'ar' ? 'رجوع' : 'Back')),
          const SizedBox(height: 8),
          const Text('تُحفظ تفضيلات اللغة والمظهر والإشعارات في قاعدة بيانات حسابك على Supabase.', textAlign: TextAlign.center, style: TextStyle(color: CodexColors.secondary, fontSize: 11)),
        ]))),
      ),
    );
  }
}


class _SystemHealthCard extends ConsumerStatefulWidget {
  const _SystemHealthCard();
  @override
  ConsumerState<_SystemHealthCard> createState() => _SystemHealthCardState();
}
class _SystemHealthCardState extends ConsumerState<_SystemHealthCard> {
  Future<Map<String,String>> _check() async {
    final client = ref.read(supabaseClientProvider);
    if (client == null) return {'الاتصال':'غير مهيأ'};
    Future<String> table(String name) async {
      try { await client.from(name).select('*').limit(1); return 'متصل'; }
      catch (_) { return 'غير متاح أو لا توجد صلاحية'; }
    }
    final results = await Future.wait([
      table('app_users'), table('clients'), table('tasks'), table('client_activities'),
      table('internal_messages'), table('employee_targets'), table('task_attachments'),
      table('client_invoices'), table('client_payments'), table('operational_expenses'), table('client_subscriptions'),
    ]);
    return {
      'قاعدة البيانات': results[0],
      'العملاء CRM': results[1],
      'المهام': results[2],
      'أنشطة CRM': results[3],
      'محادثات الفريق': results[4],
      'الأهداف الأسبوعية والشهرية': results[5],
      'مرفقات Word وPDF': results[6],
      'الفواتير': results[7],
      'المدفوعات والتحصيل': results[8],
      'المصروفات التشغيلية': results[9],
      'اشتراكات العملاء': results[10],
      'الإرسال الآلي عبر WhatsApp': 'بانتظار إعداد WhatsApp Business Cloud API',
    };
  }
  @override
  Widget build(BuildContext context) => Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Row(children: [
      const Expanded(child: Text('حالة النظام التفصيلية', style: TextStyle(fontWeight: FontWeight.w900))),
      IconButton(onPressed: () => setState(() {}), icon: const Icon(Icons.refresh), tooltip: 'فحص الحالة'),
    ]),
    Text('CODEX System • الإصدار ${AppConfig.appVersion} • ${AppConfig.environment}', style: Theme.of(context).textTheme.bodySmall),
    const SizedBox(height: 10),
    FutureBuilder<Map<String,String>>(future: _check(), builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) return const LinearProgressIndicator();
      if (snapshot.hasError) return const Text('تعذر فحص حالة الخدمات.');
      final values = snapshot.data ?? {};
      return Column(children: values.entries.map((entry) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text(entry.key, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
          const SizedBox(width: 8),
          Flexible(child: Text(entry.value, textAlign: TextAlign.start, style: TextStyle(fontSize: 11, color: entry.value == 'متصل' ? Colors.green.shade700 : Theme.of(context).colorScheme.onSurfaceVariant))),
        ]),
      )).toList());
    }),
  ])));
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);
  final String title;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(start: 4, bottom: 8),
    child: Text(title, style: const TextStyle(fontWeight: FontWeight.w800, color: CodexColors.text)),
  );
}
