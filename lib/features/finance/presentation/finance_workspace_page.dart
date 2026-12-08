import 'package:flutter/material.dart';
import '../../../core/layout/responsive.dart';

class FinanceWorkspacePage extends StatelessWidget {
  const FinanceWorkspacePage({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final sections = <(IconData, String, String)>[
      (Icons.trending_up, 'الإيرادات', 'الفواتير والتحصيل ومصادر الدخل'),
      (Icons.trending_down, 'المصروفات', 'الموردون والمصروفات التشغيلية'),
      (Icons.receipt_long_outlined, 'الفواتير', 'فواتير العملاء وحالات السداد'),
      (Icons.account_balance_outlined, 'الميزانيات', 'الميزانيات ومراكز التكلفة'),
      (Icons.bar_chart_outlined, 'التقارير المالية', 'التدفقات النقدية والربحية'),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('الإدارة المالية')),
      body: ResponsiveContent(child: ListView(padding: const EdgeInsets.all(20), children: [
        Text('نظرة عامة مالية', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text('ستظهر المؤشرات بعد ربط دفتر مالي موثوق.', style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant)),
        const SizedBox(height: 16),
        GridView.count(
          crossAxisCount: MediaQuery.sizeOf(context).width >= 1200 ? 4 : MediaQuery.sizeOf(context).width >= 800 ? 3 : 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: MediaQuery.sizeOf(context).width < 380 ? 1.2 : 1.45,
          children: const [
            _FinanceMetric(title: 'إجمالي الإيرادات'),
            _FinanceMetric(title: 'إجمالي المصروفات'),
            _FinanceMetric(title: 'صافي الربح'),
            _FinanceMetric(title: 'مستحقات معلقة'),
          ],
        ),
        const SizedBox(height: 22),
        Text('الأقسام المالية', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        for (final item in sections)
          Card(
            margin: const EdgeInsets.only(bottom: 9),
            child: ListTile(
              leading: CircleAvatar(backgroundColor: colors.primaryContainer, child: Icon(item.$1, color: colors.primary)),
              title: Text(item.$2, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(item.$3),
              trailing: const Icon(Icons.lock_outline, size: 18),
            ),
          ),
        const SizedBox(height: 10),
        const _FinanceNotice(),
      ])),
    );
  }
}

class _FinanceMetric extends StatelessWidget {
  const _FinanceMetric({required this.title});
  final String title;
  @override
  Widget build(BuildContext context) => Card(child: Padding(
    padding: const EdgeInsets.all(12),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
      Text(title, style: Theme.of(context).textTheme.bodySmall),
      Text('—', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
      Text('غير متاح', style: Theme.of(context).textTheme.labelSmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
    ]),
  ));
}

class _FinanceNotice extends StatelessWidget {
  const _FinanceNotice();
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainer, borderRadius: BorderRadius.circular(14)),
    child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(Icons.lock_outline),
      SizedBox(width: 10),
      Expanded(child: Text('لا توجد حاليًا جداول دفتر مالي معتمدة ومتصلة. تم تعطيل القيود والفواتير والتحصيل والتصدير حتى تجهيز قاعدة البيانات وسياسات الوصول.')),
    ]),
  );
}
