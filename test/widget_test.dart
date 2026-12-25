import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:codex_system/app/codex_app.dart';

void main() {
  testWidgets('unauthenticated users go directly to the CODEX sign-in page', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const ProviderScope(child: CodexApp()));
    await tester.pumpAndSettle();

    expect(find.text('C'), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(2));
    expect(find.text('اسم المستخدم'), findsNWidgets(2));
    expect(find.text('كلمة المرور'), findsNWidgets(2));
    expect(find.text('العودة إلى صفحة التعريف'), findsNothing);
    expect(find.text('Back to overview'), findsNothing);
    expect(find.text('مرحبًا بعودتك!'), findsNothing);
  });
}
