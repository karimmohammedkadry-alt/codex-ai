import 'package:flutter/material.dart';

/// Converts the user's appearance preference into Flutter's native theme mode.
/// Unknown or missing values safely fall back to the light theme.
ThemeMode themeModeFromPreference(String preference) {
  switch (preference.trim().toLowerCase()) {
    case 'dark':
      return ThemeMode.dark;
    case 'system':
      return ThemeMode.system;
    case 'light':
    default:
      return ThemeMode.light;
  }
}
