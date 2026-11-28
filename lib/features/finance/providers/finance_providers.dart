import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../data/finance_repository.dart';
import '../data/supabase_finance_repository.dart';

/// Null while Supabase is not initialized; the UI must show an unavailable
/// state rather than silently falling back to volatile demo records.
final financeRepositoryProvider = Provider<FinanceRepository?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) return null;
  return SupabaseFinanceRepository(client);
});
