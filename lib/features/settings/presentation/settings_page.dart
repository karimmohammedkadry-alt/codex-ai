import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/layout/responsive.dart';
import '../../../core/repositories/user_preferences_repository.dart';
import '../../../core/theme/codex_theme.dart';

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  bool _saving = false;

  Future<void> _save(CodexUserPreferences next) async {
    final user = ref.read(sessionUserProvider).valueOrNull;
    if (user == null || _saving) return;

    setState(() => _saving = true);
    try {
      await ref.read(userPreferencesRepositoryProvider).save(user.id, next);
      ref.invalidate(userPreferencesProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم حفظ التفضيلات على حسابك.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر حفظ التفضيلات: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionUserProvider);
    final preferences = ref.watch(userPreferencesProvider);
    final supabaseReady = ref.watch(supabaseReadyProvider);

    return Directionality(
      textDirection: Directionality.of(context),
      child: Scaffold(
        appBar: AppBar(title: const Text('الإعدادات')),
        body: session.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, __) => const Center(child: Text('تعذر التحقق من جلسة الحساب.')),
          data: (user) => ResponsiveContent(
            maxWidth: 900,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: ListTile(
                    leading: const CircleAvatar(child: Icon(Icons.person_outline)),
                    title: const Text('الحساب الحالي'),
                    subtitle: Text(user?.email ?? 'لا يوجد حساب مسجل الدخول'),
                    trailing: Icon(user == null ? Icons.person_off_outlined : Icons.verified_user_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.manage_accounts_outlined, color: CodexColors.primary),
                    title: const Text('الملف الشخصي'),
                    subtitle: const Text('عرض بيانات الحساب وتغيير كلمة المرور'),
                    trailing: const Icon(Icons.chevron_left),
                    onTap: () => context.push('/profile'),
                  ),
                ),
                const SizedBox(height: 18),
                const _SectionTitle('تفضيلات التطبيق'),
                preferences.when(
                  loading: () => const Card(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  ),
                  error: (error, _) => Card(
                    child: ListTile(
                      leading: const Icon(Icons.cloud_off_outlined, color: CodexColors.warning),
                      title: const Text('تعذر تحميل التفضيلات'),
                      subtitle: const Text('لم نغيّر أي إعداد محليًا. تحقق من اتصال قاعدة البيانات وحاول مرة أخرى.'),
                      trailing: IconButton(
                        tooltip: 'إعادة المحاولة',
                        onPressed: () => ref.invalidate(userPreferencesProvider),
                        icon: const Icon(Icons.refresh),
                      ),
                    ),
                  ),
                  data: (value) => Column(
                    children: [
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Row(
                                children: [
                                  Icon(Icons.palette_outlined, color: CodexColors.primary),
                                  SizedBox(width: 10),
                                  Text('مظهر التطبيق', style: TextStyle(fontWeight: FontWeight.w700)),
                                ],
                              ),
                              const SizedBox(height: 14),
                              SegmentedButton<String>(
                                showSelectedIcon: false,
                                segments: const [
                                  ButtonSegment(value: 'light', label: Text('فاتح'), icon: Icon(Icons.light_mode_outlined)),
                                  ButtonSegment(value: 'dark', label: Text('داكن'), icon: Icon(Icons.dark_mode_outlined)),
                                  ButtonSegment(value: 'system', label: Text('النظام'), icon: Icon(Icons.settings_brightness_outlined)),
                                ],
                                selected: {value.themeMode},
                                onSelectionChanged: _saving
                                    ? null
                                    : (selected) => _save(value.copyWith(themeMode: selected.first)),
                              ),
                              if (_saving) const LinearProgressIndicator(minHeight: 2),
                            ],
                          ),
                        ),
                      ),
                      Card(
                        child: SwitchListTile(
                          secondary: const Icon(Icons.notifications_active_outlined, color: CodexColors.primary),
                          title: const Text('تنبيهات المهام داخل التطبيق'),
                          subtitle: const Text('إظهار تنبيهات المهام المتأخرة ومواعيد التسليم القريبة'),
                          value: value.notificationsEnabled,
                          onChanged: _saving
                              ? null
                              : (enabled) => _save(value.copyWith(notificationsEnabled: enabled)),
                        ),
                      ),
                    ],
                  ),
                ),
                const Card(
                  child: ListTile(
                    leading: Icon(Icons.language, color: CodexColors.primary),
                    title: Text('لغة الواجهة'),
                    subtitle: Text('العربية مفعّلة حاليًا. اختيار الإنجليزية سيُتاح بعد استكمال ترجمة جميع الشاشات حتى لا تختلط اللغتان.'),
                  ),
                ),
                const SizedBox(height: 18),
                const _SectionTitle('حالة النظام'),
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: Icon(
                          supabaseReady ? Icons.cloud_done_outlined : Icons.cloud_off_outlined,
                          color: supabaseReady ? Colors.green : CodexColors.warning,
                        ),
                        title: const Text('اتصال Supabase'),
                        subtitle: Text(supabaseReady ? 'عميل قاعدة البيانات مهيأ داخل التطبيق' : 'إعدادات الاتصال غير متاحة'),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.account_circle_outlined),
                        title: const Text('حالة تسجيل الدخول'),
                        subtitle: Text(user == null ? 'لا توجد جلسة مستخدم نشطة' : 'تم تسجيل الدخول'),
                      ),
                      const Divider(height: 1),
                      const ListTile(
                        leading: Icon(Icons.apps),
                        title: Text('C O ᗪ Ξ X System'),
                        subtitle: Text('منصة إدارة الأعمال'),
                        trailing: Text('2.0.0'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: () => context.pop(),
                  icon: const Icon(Icons.arrow_back),
                  label: const Text('رجوع'),
                ),
                const SizedBox(height: 8),
                const Text(
                  'المظهر والتنبيهات يُحفظان في حسابك على Supabase. لا يتم تأكيد الحفظ إلا بعد نجاح قاعدة البيانات.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: CodexColors.secondary, fontSize: 11),
                ),
              ],
            ),
          ),
        ),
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
        child: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.w800, color: CodexColors.text),
        ),
      );
}
