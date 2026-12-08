import 'package:flutter/material.dart';
import '../../../core/layout/responsive.dart';

class HrWorkspacePage extends StatelessWidget {
  const HrWorkspacePage({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final sections = <(IconData, String, String)>[
      (Icons.badge_outlined, 'ملفات الموظفين', 'البيانات الوظيفية والأدوار'),
      (Icons.fact_check_outlined, 'الحضور والانصراف', 'سجل الحضور وساعات العمل'),
      (Icons.calendar_month_outlined, 'الورديات', 'الجداول وتوزيع ساعات العمل'),
      (Icons.event_available_outlined, 'الإجازات', 'الطلبات والأرصدة والموافقات'),
      (Icons.payments_outlined, 'الرواتب', 'الاستحقاقات والخصومات وكشوف الرواتب'),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('الموارد البشرية')),
      body: ResponsiveContent(child: ListView(padding: const EdgeInsets.all(20), children: [
        Text('إدارة فريق العمل', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text('ملفات الموارد البشرية وسجلات الدوام ستظهر بعد اعتماد مصادر البيانات.', style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant)),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: colors.surfaceContainer, borderRadius: BorderRadius.circular(16), border: Border.all(color: colors.outlineVariant)),
          child: const Row(children: [Icon(Icons.groups_outlined, size: 30), SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('دليل الموظفين'), SizedBox(height: 4), Text('لا توجد سجلات موارد بشرية متاحة للعرض حاليًا.')]))]),
        ),
        const SizedBox(height: 20),
        Text('أقسام الموارد البشرية', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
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
        Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(color: colors.surfaceContainer, borderRadius: BorderRadius.circular(14)),
          child: const Text('لا توجد جداول مخصصة للحضور أو الإجازات أو الورديات أو الرواتب مؤكدة حاليًا. جميع عمليات الإضافة والتعديل والموافقات متوقفة لحين تجهيز Backend وصلاحياته.'),
        ),
      ])),
    );
  }
}
