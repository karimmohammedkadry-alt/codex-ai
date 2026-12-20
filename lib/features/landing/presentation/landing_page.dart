import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class LandingPage extends StatelessWidget {
  const LandingPage({super.key});

  static const _navy = Color(0xFF07172D);
  static const _blue = Color(0xFF087BFF);
  static const _muted = Color(0xFF64748B);
  static final _featuresKey = GlobalKey();
  static final _workflowKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: Directionality.of(context),
      child: Scaffold(
        backgroundColor: const Color(0xFFF7F9FC),
        body: LayoutBuilder(builder: (context, constraints) {
          final compact = constraints.maxWidth < 760;
          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Container(
                  color: Colors.white,
                  padding: EdgeInsets.symmetric(horizontal: compact ? 18 : 42, vertical: 15),
                  child: Row(children: [
                    Container(
                      width: 42, height: 42,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [_blue, Color(0xFF1646C7)]),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: const Icon(Icons.code_rounded, color: Colors.white, size: 25),
                    ),
                    const SizedBox(width: 11),
                    const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('CODEX', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, letterSpacing: 1.4, color: _navy)),
                      Text('نظام إدارة الأعمال', style: TextStyle(fontSize: 10, color: _muted, fontWeight: FontWeight.w600)),
                    ]),
                    const Spacer(),
                    if (!compact) ...[
                      TextButton(onPressed: () => _scrollTo(context, 'features'), child: const Text('المميزات')),
                      TextButton(onPressed: () => _scrollTo(context, 'workflow'), child: const Text('طريقة العمل')),
                      const SizedBox(width: 12),
                    ],
                    OutlinedButton(
                      onPressed: () => context.go('/login'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _navy, side: const BorderSide(color: Color(0xFFDCE5F0)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                      ),
                      child: const Text('تسجيل الدخول', style: TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ]),
                ),
              ),
              SliverToBoxAdapter(
                child: Container(
                  padding: EdgeInsets.fromLTRB(compact ? 20 : 64, compact ? 42 : 74, compact ? 20 : 64, compact ? 44 : 78),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft,
                      colors: [Color(0xFF07172D), Color(0xFF0A2B55), Color(0xFF0A4386)]),
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1280),
                      child: compact
                        ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            _eyebrow(),
                            const SizedBox(height: 22),
                            _headline(compact),
                            const SizedBox(height: 17),
                            _description(),
                            const SizedBox(height: 27),
                            _actions(context),
                            const SizedBox(height: 34),
                            _productVisual(compact),
                          ])
                        : Row(children: [
                            Expanded(flex: 10, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              _eyebrow(),
                              const SizedBox(height: 25),
                              _headline(compact),
                              const SizedBox(height: 19),
                              _description(),
                              const SizedBox(height: 32),
                              _actions(context),
                              const SizedBox(height: 30),
                              const Row(children: [
                                Icon(Icons.verified_user_outlined, color: Color(0xFF8DC8FF), size: 17),
                                SizedBox(width: 8),
                                Text('مساحة عمل منظمة • صلاحيات واضحة • بيانات مركزية',
                                  style: TextStyle(color: Color(0xFFB9CBE0), fontSize: 12, fontWeight: FontWeight.w600)),
                              ]),
                            ])),
                            const SizedBox(width: 55),
                            Expanded(flex: 9, child: _productVisual(compact)),
                          ]),
                    ),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Container(
                  key: _featuresKey,
                  padding: EdgeInsets.fromLTRB(compact ? 18 : 48, 54, compact ? 18 : 48, 58),
                  child: Center(child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1180),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.center, children: [
                      const Text('كل تفاصيل الشغل في مكان واحد', textAlign: TextAlign.center,
                        style: TextStyle(color: _navy, fontSize: 25, fontWeight: FontWeight.w900)),
                      const SizedBox(height: 10),
                      const Text('من أول متابعة العميل لحد إدارة التنفيذ والتقارير، من غير تشتت بين أدوات مختلفة.',
                        textAlign: TextAlign.center, style: TextStyle(color: _muted, fontSize: 13, height: 1.8)),
                      const SizedBox(height: 28),
                      LayoutBuilder(builder: (context, c) {
                        final columns = c.maxWidth >= 850 ? 3 : c.maxWidth >= 540 ? 2 : 1;
                        final width = (c.maxWidth - (columns - 1) * 14) / columns;
                        return Wrap(spacing: 14, runSpacing: 14, children: [
                          _feature(width, Icons.people_alt_outlined, 'العملاء وCRM', 'ملفات العملاء، سجل التواصل، المتابعات والفرص.'),
                          _feature(width, Icons.task_alt_rounded, 'المهام والمشروعات', 'تنظيم المسؤوليات ومتابعة تقدم التنفيذ.'),
                          _feature(width, Icons.groups_2_outlined, 'الفريق والصلاحيات', 'إدارة المستخدمين والأدوار ومساحة العمل.'),
                          _feature(width, Icons.account_balance_wallet_outlined, 'المالية والتشغيل', 'الفواتير والمصروفات والاشتراكات في واجهة واحدة.'),
                          _feature(width, Icons.analytics_outlined, 'التقارير والتحليلات', 'متابعة المؤشرات وفهم حالة العمل.'),
                          _feature(width, Icons.hub_outlined, 'التواصل والتكامل', 'محادثات الفريق وأدوات الربط المتاحة.'),
                        ]);
                      }),
                    ]),
                  )),
                ),
              ),
              SliverToBoxAdapter(
                child: Container(
                  key: _workflowKey,
                  color: const Color(0xFFEFF5FC),
                  padding: EdgeInsets.symmetric(horizontal: compact ? 20 : 60, vertical: 48),
                  child: Center(child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1100),
                    child: compact
                      ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: _workflowItems())
                      : Row(children: _workflowItems().map((w) => Expanded(child: w)).toList()),
                  )),
                ),
              ),
              SliverToBoxAdapter(
                child: Container(
                  color: _navy,
                  padding: EdgeInsets.symmetric(horizontal: compact ? 20 : 52, vertical: 24),
                  child: compact
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'CODEX SYSTEM  •  Software built to help your business grow.',
                            style: TextStyle(color: Color(0xFFB9CBE0), fontSize: 11, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 8),
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: TextButton(
                              onPressed: () => context.go('/login'),
                              child: const Text('الدخول إلى مساحة العمل',
                                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                            ),
                          ),
                        ],
                      )
                    : Row(children: [
                        const Expanded(child: Text('CODEX SYSTEM  •  Software built to help your business grow.',
                          style: TextStyle(color: Color(0xFFB9CBE0), fontSize: 11, fontWeight: FontWeight.w600))),
                        TextButton(onPressed: () => context.go('/login'),
                          child: const Text('الدخول إلى مساحة العمل', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800))),
                      ]),
                ),
              ),
            ],
          );
        }),
      ),
    );
  }

  static Widget _eyebrow() => Container(
    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
    decoration: BoxDecoration(color: Colors.white.withOpacity(.09), borderRadius: BorderRadius.circular(30),
      border: Border.all(color: Colors.white.withOpacity(.16))),
    child: const Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(Icons.auto_awesome_rounded, color: Color(0xFF80C4FF), size: 15),
      SizedBox(width: 8),
      Text('إدارة أذكى. رؤية أوضح.', style: TextStyle(color: Color(0xFFD9EAFF), fontSize: 12, fontWeight: FontWeight.w800)),
    ]),
  );

  static Widget _headline(bool compact) => Text.rich(TextSpan(
    style: TextStyle(fontSize: compact ? 34 : 48, height: 1.3, fontWeight: FontWeight.w900, color: Colors.white),
    children: const [
      TextSpan(text: 'شغلك كله،\n'),
      TextSpan(text: 'في مساحة واحدة', style: TextStyle(color: Color(0xFF69B7FF))),
    ],
  ));

  static Widget _description() => const Text(
    'CODEX يجمع إدارة العملاء والمبيعات والمهام والفريق والعمليات في نظام واحد، بواجهة واضحة تساعدك تتابع شغلك وتاخد قراراتك بثقة.',
    style: TextStyle(color: Color(0xFFD0DDED), fontSize: 15, height: 1.9),
  );

  static Widget _actions(BuildContext context) => Wrap(spacing: 12, runSpacing: 12, children: [
    FilledButton.icon(
      onPressed: () => context.go('/login'),
      icon: const Icon(Icons.arrow_back_rounded, size: 18),
      label: const Text('دخول مساحة العمل'),
      style: FilledButton.styleFrom(backgroundColor: _blue, foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 17),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13))),
    ),
    OutlinedButton(
      onPressed: () => _scrollTo(context, 'features'),
      style: OutlinedButton.styleFrom(foregroundColor: Colors.white,
        side: BorderSide(color: Colors.white.withOpacity(.35)),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 17),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13))),
      child: const Text('اكتشف النظام'),
    ),
  ]);

  static Widget _productVisual(bool compact) => Container(
    constraints: BoxConstraints(maxWidth: compact ? 560 : 620),
    padding: EdgeInsets.all(compact ? 10 : 14),
    decoration: BoxDecoration(color: Colors.white.withOpacity(.08), borderRadius: BorderRadius.circular(22),
      border: Border.all(color: Colors.white.withOpacity(.16)),
      boxShadow: [BoxShadow(color: Colors.black.withOpacity(.18), blurRadius: 45, offset: const Offset(0, 22))]),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: AspectRatio(
        aspectRatio: 1.48,
        child: Image.asset('assets/images/codex-login-hero.jpg', fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => Container(color: const Color(0xFF0D2748),
            child: const Center(child: Icon(Icons.dashboard_customize_rounded, color: Color(0xFF69B7FF), size: 90))),
        ),
      ),
    ),
  );

  static Widget _feature(double width, IconData icon, String title, String description) => SizedBox(
    width: width,
    child: Container(
      padding: const EdgeInsets.all(21),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE1E9F4))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(width: 44, height: 44, decoration: BoxDecoration(color: const Color(0xFFEAF4FF), borderRadius: BorderRadius.circular(13)),
          child: Icon(icon, color: _blue, size: 22)),
        const SizedBox(height: 15),
        Text(title, style: const TextStyle(color: _navy, fontWeight: FontWeight.w900, fontSize: 15)),
        const SizedBox(height: 7),
        Text(description, style: const TextStyle(color: _muted, fontSize: 12, height: 1.7)),
      ]),
    ),
  );

  static List<Widget> _workflowItems() => const [
    _WorkflowStep(number: '01', title: 'نظّم بياناتك', subtitle: 'عملاء ومشروعات ومعلومات مركزية.'),
    _WorkflowStep(number: '02', title: 'وزّع المسؤوليات', subtitle: 'فريق وصلاحيات ومتابعات واضحة.'),
    _WorkflowStep(number: '03', title: 'تابع النتائج', subtitle: 'تقارير ومؤشرات تساعدك تقرر.'),
  ];

  static void _scrollTo(BuildContext context, String key) {
    final target = key == 'workflow' ? _workflowKey.currentContext : _featuresKey.currentContext;
    if (target == null) return;
    Scrollable.ensureVisible(target, duration: const Duration(milliseconds: 550),
      curve: Curves.easeInOutCubic, alignment: .08);
  }
}

class _WorkflowStep extends StatelessWidget {
  const _WorkflowStep({required this.number, required this.title, required this.subtitle});
  final String number, title, subtitle;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
    child: Row(children: [
      Text(number, style: const TextStyle(color: Color(0xFF087BFF), fontSize: 25, fontWeight: FontWeight.w900)),
      const SizedBox(width: 14),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(color: Color(0xFF07172D), fontWeight: FontWeight.w900, fontSize: 14)),
        const SizedBox(height: 4),
        Text(subtitle, style: const TextStyle(color: Color(0xFF64748B), fontSize: 11, height: 1.5)),
      ])),
    ]),
  );
}
