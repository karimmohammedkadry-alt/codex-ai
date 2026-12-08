import 'package:codex_system/features/ai/presentation/ai_workspace_page.dart';
import 'package:codex_system/features/chat/presentation/chat_workspace_page.dart';
import 'package:codex_system/features/finance/presentation/finance_workspace_page.dart';
import 'package:codex_system/features/hr/presentation/hr_workspace_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('chat workspace shows an honest unavailable state', (tester) async {
    await tester.view.setPhysicalSize(const Size(1000, 900));
    await tester.pumpWidget(const MaterialApp(home: ChatWorkspacePage()));
    expect(find.text('المحادثات'), findsOneWidget);
    expect(find.text('لا توجد محادثات متاحة'), findsOneWidget);
    expect(find.textContaining('الإرسال والاستقبال متوقفان'), findsOneWidget);
    addTearDown(tester.view.resetPhysicalSize);
  });

  testWidgets('AI workspace does not pretend the assistant is connected', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AiWorkspacePage()));
    expect(find.text('مساعد العمل الذكي'), findsOneWidget);
    expect(find.text('تحليل الأداء'), findsOneWidget);
    expect(find.textContaining('لم يتم ربط مزود ذكاء اصطناعي'), findsOneWidget);
  });

  testWidgets('finance metrics remain unavailable without a ledger', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: FinanceWorkspacePage()));
    expect(find.text('نظرة عامة مالية'), findsOneWidget);
    expect(find.text('إجمالي الإيرادات'), findsOneWidget);
    expect(find.text('غير متاح'), findsNWidgets(4));
  });

  testWidgets('HR workspace explains missing HR data sources', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: HrWorkspacePage()));
    expect(find.text('إدارة فريق العمل'), findsOneWidget);
    expect(find.text('ملفات الموظفين'), findsOneWidget);
    expect(find.textContaining('لا توجد جداول مخصصة للحضور'), findsOneWidget);
  });
}
