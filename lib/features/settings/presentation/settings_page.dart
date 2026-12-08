import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/layout/responsive.dart';
import '../../../core/theme/codex_theme.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionUserProvider);
    final supabaseReady = ref.watch(supabaseReadyProvider);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('الإعدادات')),
        body: session.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, __) => const Center(child: Text('تعذر التحقق من جلسة الحساب.')),
          data: (user) => ResponsiveContent(maxWidth: 900, child: ListView(padding: const EdgeInsets.all(16), children: [
            Card(child: ListTile(
              leading: const CircleAvatar(child: Icon(Icons.person_outline)),
              title: const Text('الحساب الحالي'),
              subtitle: Text(user?.email ?? 'لا يوجد حساب مسجل الدخول'),
              trailing: Icon(user == null ? Icons.person_off_outlined : Icons.verified_user_outlined),
            )),
            const SizedBox(height: 12),
            Card(child: ListTile(
              leading: const Icon(Icons.manage_accounts_outlined, color: CodexColors.primary),
              title: const Text('الملف الشخصي'),
              subtitle: const Text('عرض بيانات الحساب وتغيير كلمة المرور'),
              trailing: const Icon(Icons.chevron_left),
              onTap: () => context.push('/profile'),
            )),
            const SizedBox(height: 18),
            const _SectionTitle('تفضيلات التطبيق'),
            const Card(child: Padding(
              padding: EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [Icon(Icons.language, color: CodexColors.primary), SizedBox(width: 10), Text('اللغة: العربية')]),
                SizedBox(height: 8),
                Text('اختيار العربية أو الإنجليزية غير مفعّل بعد؛ واجهات التطبيق الحالية مضبوطة على العربية.'),
                Divider(height: 24),
                Row(children: [Icon(Icons.palette_outlined, color: CodexColors.primary), SizedBox(width: 10), Text('المظهر: فاتح')]),
                SizedBox(height: 8),
                Text('التبديل بين الفاتح والداكن ووضع النظام يحتاج إلى تخزين تفضيل المستخدم وربطه بإعدادات التطبيق.'),
                Divider(height: 24),
                Row(children: [Icon(Icons.notifications_active_outlined, color: CodexColors.primary), SizedBox(width: 10), Text('تفضيلات الإشعارات')]),
                SizedBox(height: 8),
                Text('إدارة الإشعارات الدائمة والتنبيهات الفورية غير متاحة بعد. التنبيهات الحالية مستخرجة مباشرة من مواعيد المهام.'),
              ]),
            )),
            const SizedBox(height: 18),
            const _SectionTitle('حالة النظام'),
            Card(child: Column(children: [
              ListTile(
                leading: Icon(supabaseReady ? Icons.cloud_done_outlined : Icons.cloud_off_outlined, color: supabaseReady ? Colors.green : CodexColors.warning),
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
            ])),
            const SizedBox(height: 16),
            OutlinedButton.icon(onPressed: () => context.pop(), icon: const Icon(Icons.arrow_back), label: const Text('رجوع')),
            const SizedBox(height: 8),
            const Text('لن نعرض عناصر تحكم شكلية لا تحفظ تغييراتك. سيتم تفعيل التفضيلات بعد تجهيز التخزين الدائم واختبار تطبيقها على جميع المنصات.', textAlign: TextAlign.center, style: TextStyle(color: CodexColors.secondary, fontSize: 11)),
          ])),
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
    child: Text(title, style: const TextStyle(fontWeight: FontWeight.w800, color: CodexColors.text)),
  );
}
