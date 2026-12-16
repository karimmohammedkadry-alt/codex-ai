import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/codex_theme.dart';

/// Public entry screen for the CODEX workspace.
/// It introduces the product without exposing private workspace data.
class WelcomePage extends StatelessWidget {
  const WelcomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final english = Localizations.localeOf(context).languageCode == 'en';
    final direction = english ? TextDirection.ltr : TextDirection.rtl;
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 720;

    final features = <_WelcomeFeature>[
      _WelcomeFeature(Icons.people_alt_outlined,
        english ? 'Client management' : 'إدارة العملاء',
        english ? 'Keep client records and communication in one place.' : 'نظّم ملفات العملاء وبيانات التواصل في مكان واحد.'),
      _WelcomeFeature(Icons.work_outline_rounded,
        english ? 'Projects & tasks' : 'المشروعات والمهام',
        english ? 'Follow project progress, assignments and deadlines.' : 'تابع تقدم المشروعات والتكليفات ومواعيد التسليم.'),
      _WelcomeFeature(Icons.groups_2_outlined,
        english ? 'Team workspace' : 'مساحة عمل الفريق',
        english ? 'Give each team member access based on their role.' : 'نظّم وصول كل فرد حسب دوره والصلاحيات المحددة له.'),
      _WelcomeFeature(Icons.account_balance_wallet_outlined,
        english ? 'Operations & finance' : 'التشغيل والمالية',
        english ? 'Bring operational and financial workflows together.' : 'اجمع مسارات التشغيل والمتابعة المالية في واجهة واحدة.'),
    ];

    return Directionality(
      textDirection: direction,
      child: Scaffold(
        backgroundColor: CodexColors.navy,
        body: SafeArea(
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1240),
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: compact ? 18 : 32, vertical: 18),
                      child: Row(
                        children: [
                          Container(
                            width: 42, height: 42,
                            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(13)),
                            alignment: Alignment.center,
                            child: const Text('C', style: TextStyle(color: CodexColors.navy, fontSize: 27, fontWeight: FontWeight.w900)),
                          ),
                          const SizedBox(width: 11),
                          const Text('CODEX', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900, letterSpacing: 2.2)),
                          const Spacer(),
                          OutlinedButton.icon(
                            onPressed: () => context.go('/login'),
                            icon: const Icon(Icons.login_rounded, size: 18),
                            label: Text(english ? 'Employee sign in' : 'دخول الموظفين'),
                            style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Color(0xFF54708F))),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1240),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(compact ? 18 : 32, compact ? 22 : 54, compact ? 18 : 32, 48),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            padding: EdgeInsets.all(compact ? 24 : 54),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(30),
                              gradient: const LinearGradient(
                                begin: Alignment.topRight, end: Alignment.bottomLeft,
                                colors: [Color(0xFF123967), Color(0xFF0B2545), Color(0xFF091A30)],
                              ),
                              border: Border.all(color: Colors.white.withOpacity(.10)),
                            ),
                            child: compact
                                ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    _eyebrow(english),
                                    const SizedBox(height: 20),
                                    _headline(english, true),
                                    const SizedBox(height: 14),
                                    _description(english),
                                    const SizedBox(height: 25),
                                    _primaryAction(context, english),
                                    const SizedBox(height: 28),
                                    const _WelcomePreviewCard(),
                                  ])
                                : Row(children: [
                                    Expanded(flex: 11, child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        _eyebrow(english),
                                        const SizedBox(height: 25),
                                        _headline(english, false),
                                        const SizedBox(height: 17),
                                        _description(english),
                                        const SizedBox(height: 30),
                                        _primaryAction(context, english),
                                        const SizedBox(height: 22),
                                        Row(children: [
                                          const Icon(Icons.verified_user_outlined, color: Color(0xFF8FC7FF), size: 18),
                                          const SizedBox(width: 9),
                                          Flexible(child: Text(
                                            english ? 'Role-based access • Centralized workspace' : 'صلاحيات حسب الدور • مساحة عمل مركزية',
                                            style: const TextStyle(color: Color(0xFFB9CBE0), fontSize: 12),
                                          )),
                                        ]),
                                      ],
                                    )),
                                    const SizedBox(width: 38),
                                    const Expanded(flex: 9, child: _WelcomePreviewCard()),
                                  ]),
                          ),
                          const SizedBox(height: 48),
                          Text(
                            english ? 'One workspace. Connected workflows.' : 'مساحة واحدة. شغل مترابط.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.white, fontSize: compact ? 23 : 30, fontWeight: FontWeight.w900),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            english ? 'The tools your team uses to organize everyday operations.' : 'الأدوات الأساسية التي تساعد فريقك على تنظيم العمل اليومي.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Color(0xFFB9CBE0), fontSize: 13, height: 1.7),
                          ),
                          const SizedBox(height: 25),
                          LayoutBuilder(builder: (context, constraints) {
                            final columns = constraints.maxWidth >= 900 ? 4 : constraints.maxWidth >= 520 ? 2 : 1;
                            final cardWidth = (constraints.maxWidth - (columns - 1) * 14) / columns;
                            return Wrap(
                              spacing: 14, runSpacing: 14,
                              children: features.map((feature) => SizedBox(
                                width: cardWidth,
                                child: _FeatureCard(feature: feature),
                              )).toList(),
                            );
                          }),
                          const SizedBox(height: 40),
                          Center(child: TextButton.icon(
                            onPressed: () => context.go('/login'),
                            icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                            label: Text(english ? 'Continue to your workspace' : 'انتقل إلى مساحة العمل'),
                            style: TextButton.styleFrom(foregroundColor: const Color(0xFF9BCBFF)),
                          )),
                          const SizedBox(height: 14),
                          const Text('© 2026 CODEX SYSTEM', textAlign: TextAlign.center,
                            style: TextStyle(color: Color(0xFF7890AB), fontSize: 11)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Widget _eyebrow(bool english) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(color: const Color(0xFF1C4B7B), borderRadius: BorderRadius.circular(30),
      border: Border.all(color: const Color(0xFF3974AD))),
    child: Text(english ? 'CODEX BUSINESS WORKSPACE' : 'منظومة CODEX لإدارة الأعمال',
      style: const TextStyle(color: Color(0xFFD8EBFF), fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: .8)),
  );

  static Widget _headline(bool english, bool compact) => Text(
    english ? 'Run your work.\nWith a clearer view.' : 'إدارة أذكى.\nرؤية أوضح.',
    style: TextStyle(color: Colors.white, fontSize: compact ? 34 : 51, height: 1.18, fontWeight: FontWeight.w900),
  );

  static Widget _description(bool english) => Text(
    english
      ? 'A connected workspace for clients, projects, tasks, team operations and finance — with access shaped by each role.'
      : 'مساحة عمل مترابطة لإدارة العملاء والمشروعات والمهام والفريق والعمليات المالية، مع صلاحيات تناسب دور كل مستخدم.',
    style: const TextStyle(color: Color(0xFFB9CBE0), fontSize: 15, height: 1.9),
  );

  static Widget _primaryAction(BuildContext context, bool english) => FilledButton.icon(
    onPressed: () => context.go('/login'),
    icon: const Icon(Icons.login_rounded, size: 19),
    label: Text(english ? 'Sign in to CODEX' : 'تسجيل الدخول إلى CODEX'),
    style: FilledButton.styleFrom(
      backgroundColor: CodexColors.primary, foregroundColor: Colors.white,
      minimumSize: const Size(0, 54), padding: const EdgeInsets.symmetric(horizontal: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );
}

class _WelcomeFeature {
  const _WelcomeFeature(this.icon, this.title, this.description);
  final IconData icon;
  final String title;
  final String description;
}

class _FeatureCard extends StatelessWidget {
  const _FeatureCard({required this.feature});
  final _WelcomeFeature feature;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 164),
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(color: const Color(0xFF102744), borderRadius: BorderRadius.circular(18),
      border: Border.all(color: const Color(0xFF244363))),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(width: 42, height: 42,
        decoration: BoxDecoration(color: const Color(0xFF1C4B7B), borderRadius: BorderRadius.circular(13)),
        child: Icon(feature.icon, color: const Color(0xFF9BCBFF), size: 22)),
      const SizedBox(height: 15),
      Text(feature.title, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800)),
      const SizedBox(height: 7),
      Text(feature.description, style: const TextStyle(color: Color(0xFFB9CBE0), fontSize: 12, height: 1.65)),
    ]),
  );
}

class _WelcomePreviewCard extends StatelessWidget {
  const _WelcomePreviewCard();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(22),
    decoration: BoxDecoration(
      color: const Color(0xFF0A1B30).withOpacity(.82),
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: Colors.white.withOpacity(.13)),
      boxShadow: [BoxShadow(color: Colors.black.withOpacity(.20), blurRadius: 36, offset: const Offset(0, 18))],
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        const Icon(Icons.dashboard_customize_rounded, color: Color(0xFF8FC7FF), size: 19),
        const SizedBox(width: 9),
        const Expanded(child: Text('WORKSPACE OVERVIEW', style: TextStyle(
          color: Color(0xFFEAF4FF), fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1))),
        Container(width: 7, height: 7, decoration: const BoxDecoration(color: Color(0xFF34D399), shape: BoxShape.circle)),
      ]),
      const SizedBox(height: 20),
      const Row(children: [
        Expanded(child: _PreviewMetric('CRM', Icons.hub_outlined)),
        SizedBox(width: 10),
        Expanded(child: _PreviewMetric('TASKS', Icons.task_alt_rounded)),
        SizedBox(width: 10),
        Expanded(child: _PreviewMetric('TEAM', Icons.groups_2_outlined)),
      ]),
      const SizedBox(height: 18),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Colors.white.withOpacity(.045), borderRadius: BorderRadius.circular(14)),
        child: Column(children: [
          for (final item in const [('CLIENTS', .82), ('PROJECTS', .64), ('OPERATIONS', .48)]) ...[
            Row(children: [
              Expanded(child: Text(item.$1, style: const TextStyle(color: Color(0xFFB9CBE0), fontSize: 9, fontWeight: FontWeight.w700))),
              Text('\${(item.$2 * 100).round()}%', style: const TextStyle(color: Color(0xFFEAF4FF), fontSize: 9, fontWeight: FontWeight.w700)),
            ]),
            const SizedBox(height: 8),
            ClipRRect(borderRadius: BorderRadius.circular(10), child: LinearProgressIndicator(
              value: item.$2, minHeight: 6, backgroundColor: const Color(0xFF29415F),
              valueColor: const AlwaysStoppedAnimation(Color(0xFF58A9FF)))),
            if (item.$1 != 'OPERATIONS') const SizedBox(height: 15),
          ],
        ]),
      ),
      const SizedBox(height: 18),
      const Row(children: [
        Icon(Icons.lock_outline_rounded, color: Color(0xFF8FC7FF), size: 16),
        SizedBox(width: 8),
        Expanded(child: Text('ROLE-BASED ACCESS CONTROL', style: TextStyle(
          color: Color(0xFFB9CBE0), fontSize: 9, fontWeight: FontWeight.w700))),
      ]),
    ]),
  );
}

class _PreviewMetric extends StatelessWidget {
  const _PreviewMetric(this.label, this.icon);
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 8),
    decoration: BoxDecoration(color: const Color(0xFF173653), borderRadius: BorderRadius.circular(12)),
    child: Column(children: [
      Icon(icon, color: const Color(0xFF8FC7FF), size: 18),
      const SizedBox(height: 7),
      Text(label, style: const TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.w800)),
    ]),
  );
}
