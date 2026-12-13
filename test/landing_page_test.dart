import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:codex_system/features/landing/presentation/landing_page.dart';

void main() {
  testWidgets('landing page renders the main CODEX sections on mobile', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(home: LandingPage()));
    await tester.pumpAndSettle();

    expect(find.text('CODEX'), findsOneWidget);
    expect(find.text('كل تفاصيل الشغل في مكان واحد'), findsOneWidget);
    expect(find.text('دخول مساحة العمل'), findsOneWidget);
    expect(find.text('نظّم بياناتك'), findsOneWidget);
  });
}
