import 'package:flutter/material.dart';

import '../../../core/localization/codex_localization.dart';

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: Directionality.of(context),
      child: Scaffold(
        appBar: AppBar(title: Text(codexText(context, 'عن CODEX'))),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 36),
              children: [
                Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                      colors: [Color(0xFF2563EB), Color(0xFF173B86), Color(0xFF080A0F)],
                    ),
                    borderRadius: BorderRadius.circular(26),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 58,
                          height: 58,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: .13),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: Colors.white.withValues(alpha: .18)),
                          ),
                          child: const Text('C', style: TextStyle(color: Colors.white, fontSize: 38, fontWeight: FontWeight.w900)),
                        ),
                        const SizedBox(height: 18),
                        const Text('C O ᗪ Ξ X', style: TextStyle(color: Colors.white, fontSize: 27, fontWeight: FontWeight.w900, letterSpacing: 1.2)),
                        const SizedBox(height: 7),
                        Text(codexText(context, 'منصة إدارة الأعمال'), style: const TextStyle(color: Color(0xFFDCE8FF), fontSize: 15, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 8),
                        const Text('Software built to help your business grow.', style: TextStyle(color: Color(0xFFBFD4FF), fontSize: 12, height: 1.5)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(codexText(context, 'إدارة العمل في مساحة واحدة'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
                        const SizedBox(height: 8),
                        Text(codexText(context, 'CODEX يجمع إدارة العملاء والمبيعات والمشروعات والمهام والفواتير والفريق والتقارير ومساعد الذكاء الاصطناعي في مساحة عمل موحدة.')),
                      ],
                    ),
                  ),
                ),
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.info_outline_rounded),
                        title: Text(codexText(context, 'الإصدار')),
                        trailing: const Text('2.0.0'),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.language_rounded),
                        title: Text(codexText(context, 'اللغات')),
                        subtitle: Text(codexText(context, 'العربية والإنجليزية مع دعم اتجاه الكتابة من اليمين لليسار ومن اليسار لليمين.')),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.security_outlined),
                        title: Text(codexText(context, 'الخصوصية والصلاحيات')),
                        subtitle: Text(codexText(context, 'الوصول للبيانات والعمليات بيتحدد حسب دور المستخدم وصلاحياته، مع تطبيق سياسات الحماية في قاعدة البيانات.')),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
