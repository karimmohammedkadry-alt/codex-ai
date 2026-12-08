import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:codex_system/features/settings/presentation/settings_page.dart';

void main() {
  testWidgets('settings controls remain disabled until durable storage exists', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: SettingsPage()),
      ),
    );
    await tester.pumpAndSettle();

    final dropdowns = tester.widgetList<DropdownButton<String>>(
      find.byType(DropdownButton<String>),
    );
    expect(dropdowns, hasLength(2));
    expect(dropdowns.every((dropdown) => dropdown.onChanged == null), isTrue);

    final notifications = tester.widget<SwitchListTile>(
      find.byType(SwitchListTile),
    );
    expect(notifications.onChanged, isNull);
    expect(find.textContaining('التخزين الدائم'), findsOneWidget);
  });
}
