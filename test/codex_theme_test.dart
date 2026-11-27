import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:codex_system/core/theme/codex_theme.dart';

void main() {
  group('CodexTheme', () {
    test('light theme exposes light surfaces and readable text', () {
      final theme = CodexTheme.light;
      expect(theme.brightness, Brightness.light);
      expect(theme.scaffoldBackgroundColor, CodexColors.background);
      expect(theme.cardTheme.color, CodexColors.surface);
      expect(theme.textTheme.bodyMedium?.color, CodexColors.text);
    });

    test('dark theme exposes dark surfaces and readable text', () {
      final theme = CodexTheme.dark;
      expect(theme.brightness, Brightness.dark);
      expect(theme.scaffoldBackgroundColor, CodexColors.darkBackground);
      expect(theme.cardTheme.color, CodexColors.darkSurface);
      expect(theme.textTheme.bodyMedium?.color, CodexColors.darkText);
    });


    test('shared spacing, radii, and control tokens are consistent', () {
      expect(CodexSpacing.xxs, 4);
      expect(CodexSpacing.md, 16);
      expect(CodexRadii.card, 16);
      expect(CodexRadii.field, 14);
      expect(CodexControlSize.buttonHeight, 46);
      expect(CodexControlSize.navigationHeight, 76);
      expect(CodexTheme.light.cardTheme.shape, isNotNull);
      expect(CodexTheme.dark.cardTheme.shape, isNotNull);
    });

    test('both themes share consistent control sizing', () {
      expect(CodexTheme.light.filledButtonTheme.style?.minimumSize?.resolve({}), const Size(0, 46));
      expect(CodexTheme.dark.filledButtonTheme.style?.minimumSize?.resolve({}), const Size(0, 46));
    });
  });
}
