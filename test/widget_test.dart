import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:codex_system/core/theme/codex_theme.dart';

void main() {
  group('CODEX theme', () {
    test('dark theme uses dark brightness and the intended background', () {
      final theme = CodexTheme.dark;

      expect(theme.brightness, Brightness.dark);
      expect(theme.scaffoldBackgroundColor, CodexColors.darkBackground);
      expect(theme.colorScheme.surface, CodexColors.darkSurface);
      expect(theme.colorScheme.onSurface, CodexColors.darkText);
    });

    test('light theme remains light', () {
      final theme = CodexTheme.light;

      expect(theme.brightness, Brightness.light);
      expect(theme.scaffoldBackgroundColor, CodexColors.background);
      expect(theme.colorScheme.surface, CodexColors.surface);
      expect(theme.colorScheme.onSurface, CodexColors.text);
    });
  });
}
