import 'package:flutter/material.dart';

import '../../../core/localization/codex_localization.dart';

class HelpCenterPage extends StatelessWidget {
  const HelpCenterPage({super.key});

  static const _topics = <_HelpTopic>[
    _HelpTopic(
      title: 'تسجيل الدخول والحساب',
      subtitle: 'مشاكل اسم المستخدم أو كلمة المرور أو حالة الحساب.',
      details: 'تأكد من كتابة اسم المستخدم بدون مسافات زائدة. لو الحساب متوقف أو كلمة المرور لا تعمل، اطلب من مالك النظام مراجعة حالة الحساب. لا تشارك كلمة المرور مع أي شخص.',
    ),
    _HelpTopic(
      title: 'العملاء وCRM',
      subtitle: 'إضافة العملاء وتحديث بياناتهم ومتابعة التواصل.',
      details: 'استخدم صفحة العملاء لإضافة سجل جديد، وصفحة تفاصيل العميل لمراجعة بياناته وسجل التواصل. بعض إجراءات التعديل والتصدير والتعيين تظهر فقط حسب صلاحيات حسابك.',
    ),
    _HelpTopic(
      title: 'المهام والمشروعات',
      subtitle: 'المواعيد والتكليفات وحالات التنفيذ.',
      details: 'راجع تاريخ الاستحقاق والمسؤول عن المهمة قبل تغيير حالتها. المهام المرتبطة بمشروع قد تخضع لقواعد الاعتماد والتبعيات، لذلك قد يمنع النظام بعض التغييرات لحماية تسلسل العمل.',
    ),
    _HelpTopic(
      title: 'الفواتير والتحصيل',
      subtitle: 'الفواتير والدفعات والإيصالات والعكوسات.',
      details: 'تسجيل الدفعة يحدث رصيد الفاتورة في عملية واحدة. لو انقطع الاتصال بعد إرسال الدفعة، راجع سجل التحصيل أو استخدم إعادة المحاولة الآمنة داخل نفس الطلب؛ لا تنشئ دفعة جديدة قبل التأكد.',
    ),
    _HelpTopic(
      title: 'التقارير والتحليلات',
      subtitle: 'فهم الأرقام وحدود البيانات الظاهرة.',
      details: 'المؤشرات المعروضة تتبع نطاق صلاحياتك. إذا ظهرت بيانات غير متاحة، فهذا لا يعني أن قيمتها صفر. القيم المالية بعملات مختلفة تظل منفصلة.',
    ),
    _HelpTopic(
      title: 'مساعد CODEX والذكاء الاصطناعي',
      subtitle: 'تشغيل التحليلات ومراجعة الإجراءات المقترحة.',
      details: 'المساعد يحلل البيانات المتاحة لصلاحياتك. أي إجراء مقترح يمر بمسار مراجعة وموافقة منفصل قبل التنفيذ؛ لا تعتبر الاقتراح تنفيذًا تلقائيًا.',
    ),
    _HelpTopic(
      title: 'التنبيهات والاتصال',
      subtitle: 'تحديث البيانات ومشاكل الاتصال المؤقتة.',
      details: 'جرّب التحديث مرة واحدة وانتظر اكتماله. لو استمرت المشكلة، احتفظ باسم الصفحة ورسالة الخطأ ووقت حدوثها وأرسلها لمسؤول النظام.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: Directionality.of(context),
      child: Scaffold(
        appBar: AppBar(title: Text(codexText(context, 'مركز المساعدة'))),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 36),
              children: [
                _HelpHero(),
                const SizedBox(height: 16),
                Text(
                  codexText(context, 'اختار الموضوع الأقرب للمشكلة عشان توصل للخطوات المناسبة.'),
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 10),
                for (final topic in _topics)
                  Card(
                    child: ExpansionTile(
                      leading: const Icon(Icons.help_outline_rounded),
                      title: Text(codexText(context, topic.title), style: const TextStyle(fontWeight: FontWeight.w800)),
                      subtitle: Text(codexText(context, topic.subtitle)),
                      children: [
                        Padding(
                          padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 16),
                          child: Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(codexText(context, topic.details)),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 8),
                Card(
                  child: ListTile(
                    leading: Icon(Icons.support_agent_rounded, color: Theme.of(context).colorScheme.primary),
                    title: Text(codexText(context, 'لسه محتاج مساعدة؟')),
                    subtitle: Text(codexText(context, 'تواصل مع مالك النظام أو مسؤول CODEX، وابعث اسم الصفحة ووصف المشكلة ووقت حدوثها.')),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  codexText(context, 'تنبيه أمان: لا ترسل كلمات المرور أو مفاتيح API أو رموز الجلسات في رسائل الدعم.'),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HelpTopic {
  const _HelpTopic({required this.title, required this.subtitle, required this.details});
  final String title;
  final String subtitle;
  final String details;
}

class _HelpHero extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [Color(0xFF2563EB), Color(0xFF173B86), Color(0xFF080A0F)],
          ),
          borderRadius: BorderRadius.circular(24),
        ),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .13),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.white.withValues(alpha: .14)),
                ),
                child: const Icon(Icons.support_agent_rounded, color: Colors.white, size: 27),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('CODEX SUPPORT CENTER', style: TextStyle(color: Color(0xFFBFD4FF), fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: 1.0)),
                    const SizedBox(height: 7),
                    Text(codexText(context, 'إرشادات استخدام CODEX'), style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 5),
                    Text(codexText(context, 'إجابات واضحة لأهم أجزاء النظام وطريقة التعامل مع المشكلات.'), style: const TextStyle(color: Color(0xFFDCE8FF), fontSize: 11, height: 1.6)),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}
