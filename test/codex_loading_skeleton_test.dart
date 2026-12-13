import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:codex_system/core/widgets/codex_loading_skeleton.dart';

void main() {
  testWidgets('CODEX loading skeleton renders an accessible loading state', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CodexLoadingSkeleton(
            title: 'CODEX SYSTEM',
            subtitle: 'جارٍ تحميل البيانات…',
          ),
        ),
      ),
    );

    expect(find.text('CODEX SYSTEM'), findsOneWidget);
    expect(find.text('جارٍ تحميل البيانات…'), findsOneWidget);
    expect(find.byType(CodexLoadingSkeleton), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('CODEX loading skeleton adapts to a narrow screen', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: CodexLoadingSkeleton()),
      ),
    );

    expect(find.byType(CodexLoadingSkeleton), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.binding.setSurfaceSize(null);
  });
  testWidgets('CODEX loading skeleton lays out without overflow at common widths', (tester) async {
    for (final width in [640.0, 768.0, 1024.0, 1280.0]) {
      await tester.binding.setSurfaceSize(Size(width, 900));
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: CodexLoadingSkeleton()),
        ),
      );
      await tester.pump(const Duration(milliseconds: 120));
      expect(tester.takeException(), isNull, reason: 'Failed at width $width');
    }
    await tester.binding.setSurfaceSize(null);
  });

}
