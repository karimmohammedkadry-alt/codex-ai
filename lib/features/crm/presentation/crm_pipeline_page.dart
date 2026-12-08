import 'package:flutter/material.dart';
import '../../../core/layout/responsive.dart';

/// Visual sales-pipeline board. No deal records or write actions are fabricated.
class CrmPipelinePage extends StatelessWidget {
  const CrmPipelinePage({super.key});

  static const _stages = <_PipelineStage>[
    _PipelineStage('جديد', 'تسجيل العميل المحتمل', Icons.fiber_new_outlined),
    _PipelineStage('مؤهل', 'تم التأكد من الاحتياج', Icons.fact_check_outlined),
    _PipelineStage('عرض سعر', 'تم تجهيز العرض المعتمد', Icons.request_quote_outlined),
    _PipelineStage('تفاوض', 'مناقشة العرض والشروط', Icons.handshake_outlined),
    _PipelineStage('مكتسب', 'تم إغلاق الصفقة', Icons.emoji_events_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('مسار المبيعات'),
        actions: [
          IconButton(
            tooltip: 'معلومات عن المسار',
            onPressed: () => showDialog<void>(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text('مسار المبيعات'),
                content: const Text('هذه واجهة عرض لمراحل البيع. لا توجد حاليًا سجلات صفقات أو مراحل مبيعات موثقة ومتصلة بقاعدة البيانات، لذلك لن يتم عرض بطاقات تجريبية أو تفعيل إنشاء الصفقات.'),
                actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('حسنًا'))],
              ),
            ),
            icon: const Icon(Icons.info_outline),
          ),
        ],
      ),
      body: SafeArea(
        child: ResponsiveContent(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Text('تابع انتقال الفرص بين مراحل البيع', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text('لوحة المراحل جاهزة؛ بيانات الصفقات ستظهر بعد تجهيز مصدر بيانات دائم وصلاحياته.', style: theme.textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant)),
            ),
            const SizedBox(height: 18),
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: colors.surfaceContainer, borderRadius: BorderRadius.circular(14), border: Border.all(color: colors.outlineVariant)),
              child: Row(
                children: [
                  Icon(Icons.lock_outline, color: colors.primary),
                  const SizedBox(width: 10),
                  const Expanded(child: Text('إدارة الصفقات غير متاحة حتى ربط جدول الصفقات وسياسات الوصول واختبارها.')),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                scrollDirection: Axis.horizontal,
                itemCount: _stages.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (context, index) => SizedBox(
                  width: MediaQuery.sizeOf(context).width < 380 ? 250 : 270,
                  child: _StageColumn(stage: _stages[index], index: index),
                ),
              ),
            ),
          ],
        )),
      ),
    );
  }
}

class _PipelineStage {
  const _PipelineStage(this.title, this.description, this.icon);
  final String title;
  final String description;
  final IconData icon;
}

class _StageColumn extends StatelessWidget {
  const _StageColumn({required this.stage, required this.index});
  final _PipelineStage stage;
  final int index;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 17,
                  backgroundColor: colors.primaryContainer,
                  child: Icon(stage.icon, size: 18, color: colors.onPrimaryContainer),
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(stage.title, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
                Text('—', style: theme.textTheme.titleMedium?.copyWith(color: colors.onSurfaceVariant)),
              ],
            ),
          ),
          Divider(height: 1, color: colors.outlineVariant),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.inbox_outlined, size: 34, color: colors.onSurfaceVariant),
                    const SizedBox(height: 10),
                    Text('لا توجد صفقات معروضة', textAlign: TextAlign.center, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 5),
                    Text(stage.description, textAlign: TextAlign.center, style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
                    const SizedBox(height: 12),
                    Text('بانتظار ربط البيانات', style: theme.textTheme.labelSmall?.copyWith(color: colors.primary)),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
