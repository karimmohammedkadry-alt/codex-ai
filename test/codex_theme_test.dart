import 'package:codex_system/core/theme/codex_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('CODEX light and dark themes resolve the requested brightness', (tester) async {
    Widget themedApp(ThemeMode mode) => MaterialApp(
          theme: CodexTheme.light,
          darkTheme: CodexTheme.dark,
          themeMode: mode,
          home: Scaffold(
            body: Builder(
              builder: (context) => Text(Theme.of(context).brightness.name),
            ),
          ),
        );

    await tester.pumpWidget(themedApp(ThemeMode.light));
    await tester.pumpAndSettle();
    expect(find.text('light'), findsOneWidget);

    await tester.pumpWidget(themedApp(ThemeMode.dark));
    await tester.pumpAndSettle();
    expect(find.text('dark'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
