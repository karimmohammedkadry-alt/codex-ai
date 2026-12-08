import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/app_config.dart';
import '../repositories/session_repository.dart';
import '../repositories/user_preferences_repository.dart';
import '../services/auth_service.dart';
import '../security/access_control_service.dart';
import '../security/access_policy.dart';

final supabaseReadyProvider = Provider<bool>((ref) => ref.watch(supabaseClientProvider) != null);
final supabaseClientProvider = Provider<SupabaseClient?>((ref) {
  if (!AppConfig.hasSupabaseConfig) return null;
  try { return Supabase.instance.client; } catch (_) { return null; }
});
final authServiceProvider = Provider<AuthService>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) throw StateError('Supabase is not configured.');
  return AuthService(client);
});
final sessionRepositoryProvider = Provider<SessionRepository>((ref) =>
    SupabaseSessionRepository(ref.watch(authServiceProvider)));
final sessionUserProvider = StreamProvider<User?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) return const Stream<User?>.empty();
  return client.auth.onAuthStateChange.map((event) => event.session?.user);
});
final accessControlServiceProvider = Provider<AccessControlService>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) throw StateError('Supabase is not configured.');
  return AccessControlService(client);
});
final accessPolicyProvider = FutureProvider<AccessPolicy>((ref) async =>
    ref.watch(accessControlServiceProvider).currentPolicy());

final userPreferencesRepositoryProvider = Provider<UserPreferencesRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) throw StateError('Supabase is not configured.');
  return UserPreferencesRepository(client);
});

final userPreferencesProvider = FutureProvider<CodexUserPreferences>((ref) async {
  final user = await ref.watch(sessionUserProvider.future);
  if (user == null) return CodexUserPreferences.defaults;
  return ref.watch(userPreferencesRepositoryProvider).load(user.id);
});
