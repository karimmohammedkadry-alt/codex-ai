import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:codex_system/app/codex_app.dart';

void main() {
  testWidgets('application opens the CODEX sign-in screen', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: CodexApp()));
    await tester.pumpAndSettle();
    expect(find.text('Welcome Back!'), findsOneWidget);
    expect(find.text('Login'), findsOneWidget);
  });
}
