import 'package:codex_system/features/ai/presentation/ai_workspace_page.dart';
import 'package:codex_system/features/chat/presentation/chat_workspace_page.dart';
import 'package:codex_system/features/chat/presentation/chat_providers.dart';
import 'package:codex_system/features/chat/data/chat_repository.dart';
import 'package:codex_system/features/projects/data/projects_repository.dart';
import 'package:codex_system/features/projects/presentation/projects_page.dart';
import 'package:codex_system/features/projects/presentation/projects_providers.dart';
import 'package:codex_system/core/providers/core_providers.dart';
import 'package:codex_system/core/security/access_policy.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:codex_system/features/finance/presentation/finance_workspace_page.dart';
import 'package:codex_system/features/hr/presentation/hr_workspace_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('chat workspace stays usable across phone, tablet and desktop widths', (tester) async {
    for (final size in <Size>[
      const Size(320, 720),
      const Size(390, 844),
      const Size(768, 1024),
      const Size(1366, 768),
    ]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            chatMessagesProvider.overrideWith((ref) async => <ChatMessage>[]),
            chatRecipientsProvider.overrideWith((ref) async => <ChatRecipient>[]),
            accessPolicyProvider.overrideWith((ref) async => AccessPolicy(CodexRole.owner)),
          ],
          child: const MaterialApp(home: ChatWorkspacePage()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('التواصل الداخلي'), findsOneWidget);
      expect(find.text('لا توجد رسائل حتى الآن'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  });

  testWidgets('projects workspace shows real empty state across viewport sizes', (tester) async {
    for (final size in <Size>[
      const Size(320, 720),
      const Size(390, 844),
      const Size(768, 1024),
      const Size(1366, 768),
    ]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            projectsProvider.overrideWith((ref) async => <CodexProject>[]),
            accessPolicyProvider.overrideWith((ref) async => AccessPolicy(CodexRole.admin)),
          ],
          child: const MaterialApp(home: ProjectsPage()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('لا توجد مشاريع مسجلة'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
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
