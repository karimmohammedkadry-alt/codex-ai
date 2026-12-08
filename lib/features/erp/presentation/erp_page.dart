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
        appBar: AppBar(title: const Text('نظام ERP', style: TextStyle(fontWeight: FontWeight.w900))),
        body: LayoutBuilder(builder: (context, constraints) {
          final width = constraints.maxWidth;
          final columns = width >= 1250 ? 4 : width >= 850 ? 3 : width >= 520 ? 2 : 1;
          final padding = width >= 1000 ? 30.0 : width >= 560 ? 20.0 : 14.0;
          return ListView(
            padding: EdgeInsets.fromLTRB(padding, 18, padding, 32),
            children: [
              Container(
                padding: EdgeInsets.all(width >= 600 ? 26 : 20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF08172E), Color(0xFF123E7D), Color(0xFF087FC3)]),
                  borderRadius: BorderRadius.circular(26),
                  boxShadow: [BoxShadow(color: const Color(0xFF1646C7).withOpacity(.15), blurRadius: 24, offset: const Offset(0, 10))],
                ),
                child: Row(children: [
                  Container(width: 54, height: 54, decoration: BoxDecoration(color: Colors.white.withOpacity(.13), borderRadius: BorderRadius.circular(17)), child: const Icon(Icons.account_tree_rounded, color: Colors.white, size: 28)),
                  const SizedBox(width: 14),
                  const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('إدارة موارد المؤسسة', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
                    SizedBox(height: 6),
                    Text('منظومة واحدة تربط المال والموارد والعمليات اليومية.', style: TextStyle(color: Color(0xFFDCEBFF), fontSize: 12, height: 1.5)),
                  ])),
                ]),
              ),
              const SizedBox(height: 16),
              Row(children: [
                Expanded(child: _ErpSummary(value: '8', label: 'وحدات مخططة', icon: Icons.widgets_outlined)),
                const SizedBox(width: 10),
                const Expanded(child: _ErpSummary(value: '0', label: 'وحدات متصلة', icon: Icons.cloud_done_outlined)),
                const SizedBox(width: 10),
                const Expanded(child: _ErpSummary(value: '8', label: 'قيد التجهيز', icon: Icons.pending_outlined)),
              ]),
              const SizedBox(height: 24),
              Text('وحدات النظام', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
              const SizedBox(height: 5),
              Text('الهيكل المبدئي للوحدات التي ستتكامل داخل CODEX.', style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              const SizedBox(height: 14),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _modules.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: columns, crossAxisSpacing: 12, mainAxisSpacing: 12, mainAxisExtent: width < 520 ? 158 : 174),
                itemBuilder: (context, index) {
                  final module = _modules[index];
                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(color: theme.colorScheme.surface.withOpacity(.96), borderRadius: BorderRadius.circular(21), border: Border.all(color: theme.dividerColor.withOpacity(.65)), boxShadow: [BoxShadow(color: Colors.black.withOpacity(.025), blurRadius: 18, offset: const Offset(0, 7))]),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Container(width: 43, height: 43, decoration: BoxDecoration(color: module.color.withOpacity(.10), borderRadius: BorderRadius.circular(13)), child: Icon(module.icon, color: module.color)),
                        const Spacer(),
                        Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5), decoration: BoxDecoration(color: Colors.orange.withOpacity(.10), borderRadius: BorderRadius.circular(20)), child: const Text('قيد التجهيز', style: TextStyle(color: Color(0xFF9A6700), fontSize: 9, fontWeight: FontWeight.w800))),
                      ]),
                      const Spacer(),
                      Text(module.title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
                      const SizedBox(height: 5),
                      Text(module.description, maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall?.copyWith(fontSize: 10, height: 1.4)),
                    ]),
                  );
                },
              ),
              const SizedBox(height: 18),
              Container(padding: const EdgeInsets.all(15), decoration: BoxDecoration(color: theme.colorScheme.surface.withOpacity(.95), borderRadius: BorderRadius.circular(16), border: Border.all(color: theme.dividerColor.withOpacity(.6))), child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.info_outline_rounded, color: Color(0xFF2563EB), size: 20), SizedBox(width: 10),
                Expanded(child: Text('هذه خريطة وحدات ERP وليست وحدات تشغيلية مكتملة حتى الآن. سنفعّل كل وحدة بعد تجهيز جداولها وصلاحياتها وعملياتها، ولن نعرض بيانات تجريبية على أنها بيانات حقيقية.', style: TextStyle(fontSize: 12, height: 1.6))),
              ])),
            ],
          );
        }),
      ),
    );
  }
}

class _ErpSummary extends StatelessWidget {
  const _ErpSummary({required this.value, required this.label, required this.icon});
  final String value, label;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
    decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface.withOpacity(.94), borderRadius: BorderRadius.circular(15), border: Border.all(color: Theme.of(context).dividerColor.withOpacity(.55))),
    child: Column(children: [
      Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
      const SizedBox(height: 7),
      Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
      Text(label, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 9)),
    ]),
  );
}
class _ErpModule {
  const _ErpModule(this.title, this.description, this.icon, this.color);
  final String title; final String description; final IconData icon; final Color color;
}
