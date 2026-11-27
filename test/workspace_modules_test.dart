import 'package:codex_system/features/workspace/presentation/workspace_module_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(WorkspaceModule module, {String locale = 'en'}) => MaterialApp(
  locale: Locale(locale),
  supportedLocales: const [Locale('en'), Locale('ar')],
  localizationsDelegates: const [GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
  home: WorkspaceModulePage(module: module),
);

void main() {
  testWidgets('Finance exposes overview, transactions, and invoices', (tester) async {
    await tester.pumpWidget(_app(WorkspaceModule.finance));
    expect(find.text('Finance'), findsOneWidget);
    expect(find.text('Overview'), findsOneWidget);
    expect(find.text('Transactions'), findsOneWidget);
    expect(find.text('Invoices'), findsOneWidget);
    expect(find.textContaining('Frontend preview mode'), findsOneWidget);
    await tester.tap(find.text('Transactions'));
    await tester.pumpAndSettle();
    expect(find.text('Website design invoice'), findsOneWidget);
    await tester.tap(find.text('Invoices'));
    await tester.pumpAndSettle();
    expect(find.text('Store development invoice'), findsOneWidget);
    expect(find.textContaining('Overdue'), findsWidgets);
  });

  testWidgets('Finance rejects invalid draft amounts before adding a transaction', (tester) async {
    await tester.pumpWidget(_app(WorkspaceModule.finance));
    await tester.tap(find.text('Add transaction'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'New service');
    await tester.tap(find.text('Add').last);
    await tester.pump();
    expect(find.textContaining('valid amount greater than zero'), findsOneWidget);
    expect(find.text('Add transaction'), findsNWidgets(2));
    await tester.enterText(find.byType(TextField).at(2), '1250');
    await tester.tap(find.text('Add').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Transactions'));
    await tester.pumpAndSettle();
    expect(find.text('New service'), findsOneWidget);
    expect(find.text('1250 EGP'), findsOneWidget);
  });

  testWidgets('Finance invoice status chips filter the invoice list', (tester) async {
    await tester.pumpWidget(_app(WorkspaceModule.finance));
    await tester.tap(find.text('Invoices'));
    await tester.pumpAndSettle();
    expect(find.text('Website design invoice'), findsOneWidget);
    expect(find.text('Store development invoice'), findsOneWidget);
    expect(find.text('Monthly maintenance invoice'), findsOneWidget);
    await tester.tap(find.text('Paid').first);
    await tester.pumpAndSettle();
    expect(find.text('Store development invoice'), findsOneWidget);
    expect(find.text('Website design invoice'), findsNothing);
    expect(find.text('Monthly maintenance invoice'), findsNothing);
    await tester.tap(find.text('Overdue').first);
    await tester.pumpAndSettle();
    expect(find.text('Monthly maintenance invoice'), findsOneWidget);
    expect(find.text('Store development invoice'), findsNothing);
  });

  testWidgets('Human Resources exposes employee and people operations tabs', (tester) async {
    await tester.pumpWidget(_app(WorkspaceModule.people));
    expect(find.text('Human Resources'), findsOneWidget);
    expect(find.text('Employees'), findsWidgets);
    expect(find.text('Attendance'), findsOneWidget);
    expect(find.text('Leave'), findsOneWidget);
    expect(find.text('Payroll'), findsWidgets);
    await tester.tap(find.text('Attendance'));
    await tester.pumpAndSettle();
    expect(find.text('21 employees — attendance recorded'), findsOneWidget);
    await tester.tap(find.text('Employees').first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Ahmed Mohamed'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ahmed Mohamed'));
    await tester.pumpAndSettle();
    expect(find.text('Department'), findsOneWidget);
    expect(find.text('Software development'), findsOneWidget);
    expect(find.text('Employment contract • Employee record (preview)'), findsOneWidget);
  });

  testWidgets('HR attendance and leave filters narrow their sample records', (tester) async {
    await tester.pumpWidget(_app(WorkspaceModule.people));
    await tester.tap(find.text('Attendance'));
    await tester.pumpAndSettle();
    expect(find.text('21 employees — attendance recorded'), findsOneWidget);
    await tester.tap(find.text('Late').first);
    await tester.pumpAndSettle();
    expect(find.text('2 employees — late'), findsOneWidget);
    expect(find.text('1 employee — absent'), findsNothing);
    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.textContaining('Ahmed Mohamed'));
    await tester.pumpAndSettle();
    expect(find.text('Demo approve'), findsOneWidget);
    await tester.tap(find.text('Pending').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Ahmed Mohamed'), findsOneWidget);
    expect(find.textContaining('Sara Ali'), findsNothing);
  });

  testWidgets('Chat can compose a local-only preview message', (tester) async {
    await tester.pumpWidget(_app(WorkspaceModule.chat));
    expect(find.text('CODEX Chat'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'Review is ready');
    await tester.tap(find.byIcon(Icons.send));
    await tester.pumpAndSettle();
    expect(find.text('Review is ready'), findsOneWidget);
    expect(find.textContaining('Messages are not delivered'), findsOneWidget);
  });

  testWidgets('AI agent details explain tools, permissions, approvals, and audit preview', (tester) async {
    await tester.pumpWidget(_app(WorkspaceModule.agents));
    await tester.tap(find.text('Reports assistant'));
    await tester.pumpAndSettle();
    expect(find.text('Tools'), findsOneWidget);
    expect(find.text('Read KPIs • Prepare summaries'), findsOneWidget);
    expect(find.text('Permissions'), findsOneWidget);
    expect(find.text('Read-only in preview'), findsOneWidget);
    expect(find.text('Approval'), findsOneWidget);
    expect(find.text('Audit history'), findsOneWidget);
    expect(find.text('No live audit log — illustrative only'), findsOneWidget);
  });

  testWidgets('AI agents expose demo run history without claiming real execution', (tester) async {
    await tester.pumpWidget(_app(WorkspaceModule.agents));
    expect(find.text('CODEX AI Agents'), findsOneWidget);
    expect(find.text('Reports assistant'), findsOneWidget);
    await tester.tap(find.text('Test run').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('no AI task was executed'), findsOneWidget);
    await tester.tap(find.text('Run history'));
    await tester.pumpAndSettle();
    expect(find.text('Reports assistant'), findsWidgets);
    expect(find.text('Local demo run'), findsOneWidget);
  });

  testWidgets('AI agent creation adds a clearly local draft entry', (tester) async {
    await tester.pumpWidget(_app(WorkspaceModule.agents));
    await tester.tap(find.text('Create agent'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'Support assistant');
    await tester.enterText(find.byType(TextField).at(1), 'Answers support questions');
    await tester.tap(find.text('Add').last);
    await tester.pumpAndSettle();
    expect(find.text('Support assistant'), findsOneWidget);
    expect(find.text('Added temporarily for this session only'), findsOneWidget);
  });

  testWidgets('Chat preview messages stay within their selected conversation', (tester) async {
    await tester.pumpWidget(_app(WorkspaceModule.chat));
    await tester.enterText(find.byType(TextField).last, 'Private thread note');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();
    expect(find.text('Private thread note'), findsOneWidget);
    await tester.ensureVisible(find.text('Store project'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Store project'));
    await tester.pumpAndSettle();
    expect(find.text('Private thread note'), findsNothing);
    await tester.ensureVisible(find.text('CODEX Team'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CODEX Team'));
    await tester.pumpAndSettle();
    expect(find.text('Private thread note'), findsOneWidget);
  });

  testWidgets('Chat conversation selection updates the header and marks it read locally', (tester) async {
    await tester.pumpWidget(_app(WorkspaceModule.chat));
    expect(find.byIcon(Icons.mark_chat_unread_outlined), findsNWidgets(3));
    await tester.ensureVisible(find.text('Store project'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Store project'));
    await tester.pumpAndSettle();
    expect(find.text('Store project'), findsWidgets);
    expect(find.byIcon(Icons.drafts_outlined), findsOneWidget);
    expect(find.byIcon(Icons.mark_chat_unread_outlined), findsNWidgets(2));
  });

  testWidgets('HR leave approval is an explicit local preview action', (tester) async {
    await tester.pumpWidget(_app(WorkspaceModule.people));
    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();
    final approve = find.text('Demo approve').first;
    await tester.ensureVisible(approve);
    await tester.pumpAndSettle();
    await tester.tap(approve);
    await tester.pumpAndSettle();
    expect(find.text('Approved'), findsWidgets);
    expect(find.text('Approved locally in preview'), findsOneWidget);
  });

  testWidgets('AI agent requiring Owner approval cannot run directly', (tester) async {
    await tester.pumpWidget(_app(WorkspaceModule.agents));
    final requestApproval = find.text('Request approval');
    await tester.ensureVisible(requestApproval);
    await tester.pumpAndSettle();
    final approvalButton = find.ancestor(of: requestApproval, matching: find.byType(TextButton));
    await tester.tap(approvalButton);
    await tester.pumpAndSettle();
    expect(find.textContaining('Owner approval request recorded locally'), findsOneWidget);
    expect(find.text('Owner approval requests'), findsOneWidget);
    expect(find.textContaining('awaiting Owner review'), findsOneWidget);
    await tester.tap(find.text('Run history'));
    await tester.pumpAndSettle();
    expect(find.text('Local demo run'), findsNothing);
  });

  testWidgets('workspace modules keep Arabic labels and direction', (tester) async {
    await tester.pumpWidget(_app(WorkspaceModule.finance, locale: 'ar'));
    expect(find.text('الإدارة المالية'), findsOneWidget);
    expect(find.text('نظرة عامة'), findsOneWidget);
    expect(find.text('الحركات'), findsOneWidget);
    expect(find.text('الفواتير'), findsOneWidget);
    expect(find.byWidgetPredicate((widget) => widget is Directionality && widget.textDirection == TextDirection.rtl), findsWidgets);
  });
}
