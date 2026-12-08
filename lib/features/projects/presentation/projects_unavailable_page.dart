import 'package:flutter/material.dart';
import '../../../core/layout/responsive.dart';

class ProjectsUnavailablePage extends StatelessWidget {
  const ProjectsUnavailablePage({super.key});

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: Directionality.of(context),
    child: Scaffold(
      appBar: AppBar(title: const Text('إدارة المشاريع')),
      body: ResponsiveContent(child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.lock_clock_outlined, size: 52, color: Theme.of(context).colorScheme.primary),
                    const SizedBox(height: 16),
                    const Text('إدارة المشاريع غير مفعّلة حاليًا', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800), textAlign: TextAlign.center),
                    const SizedBox(height: 10),
                    const Text(
                      'تم العثور على جدول المشاريع في قاعدة البيانات، لكن لم تظهر سياسة وصول RLS معتمدة له أثناء المراجعة. لذلك أوقفنا عرض البيانات وعمليات الإضافة والتعديل والحذف لحماية بيانات الشركة.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    const Text('سيتم تفعيل الشاشة بعد اعتماد سياسات الوصول واختبارها بحسابات فعلية.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12)),
                  ],
                ),
              ),
            ),
          ),
        ),
      )),
    ),
  );
}
