import 'package:flutter/material.dart';

class ErpPage extends StatelessWidget {
  const ErpPage({super.key});

  static const _modules = <_ErpModule>[
    _ErpModule('المبيعات', 'عروض الأسعار والطلبات والفواتير', Icons.point_of_sale_outlined, Color(0xFF2563EB)),
    _ErpModule('المشتريات', 'طلبات الشراء والموردون', Icons.shopping_cart_checkout_outlined, Color(0xFF0D9488)),
    _ErpModule('المخزون', 'الأصناف والمستودعات وحركة المخزون', Icons.inventory_2_outlined, Color(0xFF7C3AED)),
    _ErpModule('الحسابات والمالية', 'الخزينة والمصروفات والإيرادات', Icons.account_balance_wallet_outlined, Color(0xFFD97706)),
    _ErpModule('الموارد البشرية', 'الموظفون والحضور والإجازات', Icons.badge_outlined, Color(0xFFDB2777)),
    _ErpModule('الأصول', 'الأصول الثابتة والصيانة', Icons.precision_manufacturing_outlined, Color(0xFF0891B2)),
    _ErpModule('المشروعات', 'المراحل والتكاليف والتسليم', Icons.account_tree_outlined, Color(0xFF4F46E5)),
    _ErpModule('التقارير', 'تقارير تشغيلية ومالية موحدة', Icons.query_stats_outlined, Color(0xFF475569)),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('نظام ERP')),
        body: LayoutBuilder(builder: (context, constraints) {
          final columns = constraints.maxWidth >= 1150 ? 4 : constraints.maxWidth >= 700 ? 3 : 2;
          return ListView(padding: EdgeInsets.all(constraints.maxWidth >= 900 ? 26 : 16), children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF0B1730), Color(0xFF153E82), Color(0xFF0879C9)]), borderRadius: BorderRadius.circular(22)),
              child: Row(children: [
                Container(width: 54, height: 54, decoration: BoxDecoration(color: Colors.white.withOpacity(.13), borderRadius: BorderRadius.circular(16)), child: const Icon(Icons.account_tree_rounded, color: Colors.white, size: 29)),
                const SizedBox(width: 14),
                const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('إدارة موارد المؤسسة', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
                  SizedBox(height: 5),
                  Text('اربط العمليات المالية والتشغيلية في مساحة عمل واحدة.', style: TextStyle(color: Color(0xFFDCEBFF), fontSize: 12)),
                ])),
              ]),
            ),
            const SizedBox(height: 22),
            Text('وحدات النظام', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
            const SizedBox(height: 5),
            Text('اختَر الوحدة التي تريد العمل عليها', style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            const SizedBox(height: 14),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _modules.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: columns, crossAxisSpacing: 12, mainAxisSpacing: 12, mainAxisExtent: 156),
              itemBuilder: (context, index) {
                final module = _modules[index];
                return Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: theme.colorScheme.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: theme.dividerColor.withOpacity(.65))),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Container(width: 42, height: 42, decoration: BoxDecoration(color: module.color.withOpacity(.10), borderRadius: BorderRadius.circular(13)), child: Icon(module.icon, color: module.color)),
                    const Spacer(),
                    Text(module.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                    const SizedBox(height: 4),
                    Text(module.description, maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall?.copyWith(fontSize: 10, height: 1.4)),
                  ]),
                );
              },
            ),
            const SizedBox(height: 16),
            Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: theme.colorScheme.tertiaryContainer.withOpacity(.45), borderRadius: BorderRadius.circular(14)), child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.info_outline_rounded, size: 20), SizedBox(width: 10), Expanded(child: Text('هذه خريطة وحدات ERP كبداية للواجهة. لم يتم ربط وحدات المخزون والمبيعات والمالية والموارد البشرية بجداول تشغيلية بعد؛ لذلك لن تظهر بيانات تجريبية على أنها بيانات حقيقية.', style: TextStyle(fontSize: 12, height: 1.55))),
            ])),
          ]);
        }),
      ),
    );
  }
}

class _ErpModule {
  const _ErpModule(this.title, this.description, this.icon, this.color);
  final String title; final String description; final IconData icon; final Color color;
}
