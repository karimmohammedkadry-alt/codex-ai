import 'package:flutter/material.dart';
import '../../../core/layout/responsive.dart';

class AiWorkspacePage extends StatelessWidget {
  const AiWorkspacePage({super.key});

  static const _capabilities = <(IconData, String, String)>[
    (Icons.summarize_outlined, 'تلخيص التقارير', 'استخراج النقاط المهمة من تقارير العمل.'),
    (Icons.insights_outlined, 'تحليل الأداء', 'قراءة مؤشرات الأداء بعد توفر مصادر بيانات موثوقة.'),
    (Icons.task_alt_outlined, 'اقتراح المتابعات', 'اقتراح خطوات تالية مع اعتماد الموظف المسؤول.'),
    (Icons.account_tree_outlined, 'أتمتة الإجراءات', 'تصميم مسارات عمل بموافقات وسجل تنفيذ.'),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('مساعد CODEX الذكي')),
      body: ResponsiveContent(child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: LinearGradient(colors: [colors.primaryContainer, colors.surfaceContainerHighest], begin: Alignment.topRight, end: Alignment.bottomLeft),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.auto_awesome, size: 34, color: colors.primary),
              const SizedBox(height: 14),
              Text('مساعد العمل الذكي', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              const Text('مساعد لتحليل المعلومات واقتراح الخطوات، مع بقاء القرار والتنفيذ تحت تحكم المستخدم.'),
            ]),
          ),
          const SizedBox(height: 22),
          Text('قدرات المساعد', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          for (final item in _capabilities)
            Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                leading: CircleAvatar(backgroundColor: colors.primaryContainer, child: Icon(item.$1, color: colors.primary)),
                title: Text(item.$2, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(item.$3),
                trailing: const Icon(Icons.lock_outline, size: 18),
              ),
            ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: colors.surfaceContainer, borderRadius: BorderRadius.circular(16), border: Border.all(color: colors.outlineVariant)),
            child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.shield_outlined),
              SizedBox(width: 10),
              Expanded(child: Text('لم يتم ربط مزود ذكاء اصطناعي أو أدوات تنفيذ معتمدة. المحادثة وتنفيذ الأوامر غير متاحين، ولن يتم عرض ردود مولدة على أنها نتائج حقيقية.')),
            ]),
          ),
        ],
      )),
    );
  }
}
