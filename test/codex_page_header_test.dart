import 'package:codex_system/core/widgets/codex_page_header.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('page header presents its title, description and icon', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: EdgeInsets.all(16),
            child: CodexPageHeader(
              icon: Icons.work_outline_rounded,
              title: 'إدارة المشروعات',
              subtitle: 'تابع تقدم العمل ومواعيد التسليم.',
            ),
          ),
        ),
      ),
    );

    expect(find.text('إدارة المشروعات'), findsOneWidget);
    expect(find.text('تابع تقدم العمل ومواعيد التسليم.'), findsOneWidget);
    expect(find.byIcon(Icons.work_outline_rounded), findsOneWidget);
  });

  testWidgets('page header remains readable in a narrow viewport', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: EdgeInsets.all(12),
            child: CodexPageHeader(
              icon: Icons.forum_outlined,
              title: 'مركز المحادثات',
              subtitle: 'تواصل مع أعضاء الفريق وتابع المحادثات والرسائل.',
            ),
          ),
        ),
      ),
    );

    expect(find.text('مركز المحادثات'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
