import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:codex_system/app/codex_app.dart';

void main() {
  testWidgets('unauthenticated visitors see the CODEX welcome page', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const ProviderScope(child: CodexApp()));
    await tester.pumpAndSettle();

    expect(find.text('CODEX BUSINESS WORKSPACE'), findsOneWidget);
    expect(find.text('WORKSPACE OVERVIEW'), findsOneWidget);
    expect(find.text('تسجيل الدخول إلى CODEX'), findsOneWidget);
    expect(find.text('مرحبًا بعودتك!'), findsNothing);
  });
}
