import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';

/// The server is the source of truth for CODEX work dates (Africa/Cairo).
/// Do not derive attendance work dates from the device timezone.
final attendanceCairoBusinessDateProvider = FutureProvider.autoDispose<DateTime>((ref) async {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) throw StateError('Supabase is not configured.');
  final value = await client.rpc('codex_cairo_business_date');
  final parsed = DateTime.tryParse(value.toString());
  if (parsed == null) throw StateError('The server returned an invalid Cairo business date.');
  return DateTime(parsed.year, parsed.month, parsed.day);
});
