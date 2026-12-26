import 'package:codex_system/core/theme/codex_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('CODEX theme definitions expose the correct light and dark brightness', () {
    expect(CodexTheme.light.brightness, Brightness.light);
    expect(CodexTheme.dark.brightness, Brightness.dark);
    expect(CodexTheme.light.colorScheme.brightness, Brightness.light);
    expect(CodexTheme.dark.colorScheme.brightness, Brightness.dark);
  });
}
