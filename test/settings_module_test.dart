import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:codex_system/features/settings/presentation/settings_providers.dart';

void main() {
  test('settings defaults are Arabic, light theme, notifications enabled', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(container.read(preferredLocaleProvider), 'ar');
    expect(container.read(preferredThemeProvider), 'light');
    expect(container.read(notificationsEnabledProvider), isTrue);
  });
}
