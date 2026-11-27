import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:codex_system/core/theme/theme_mode.dart';

void main() {
  group('themeModeFromPreference', () {
    test('maps light preference', () {
      expect(themeModeFromPreference('light'), ThemeMode.light);
    });

    test('maps dark preference', () {
      expect(themeModeFromPreference('dark'), ThemeMode.dark);
    });

    test('maps system preference', () {
      expect(themeModeFromPreference('system'), ThemeMode.system);
    });

    test('normalizes input and safely defaults unknown values to light', () {
      expect(themeModeFromPreference(' SYSTEM '), ThemeMode.system);
      expect(themeModeFromPreference('unknown'), ThemeMode.light);
    });
  });
}
