import 'package:flutter_riverpod/flutter_riverpod.dart';

/// In-memory preferences for this release. Durable device storage is planned separately.
final preferredLocaleProvider = StateProvider<String>((ref) => 'ar');
final preferredThemeProvider = StateProvider<String>((ref) => 'light');
final notificationsEnabledProvider = StateProvider<bool>((ref) => true);
