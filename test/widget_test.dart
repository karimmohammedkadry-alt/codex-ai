import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:codex_system/app/codex_app.dart';

void main() {
  testWidgets('CODEX app opens the login screen when Supabase is not configured', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: CodexApp()));
    await tester.pumpAndSettle();

    expect(find.text('C O ᗪ Ξ X'), findsOneWidget);
    expect(find.text('تسجيل الدخول'), findsOneWidget);
  });
}
