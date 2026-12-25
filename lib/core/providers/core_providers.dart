import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/app_config.dart';
import '../logging/app_logger.dart';
import '../repositories/session_repository.dart';
import '../services/auth_service.dart';
import '../security/access_control_service.dart';
import '../security/access_policy.dart';
import '../services/supabase_connection_monitor.dart';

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
  return client.auth.onAuthStateChange
      .map((event) => event.session?.user)
      .handleError((Object error, StackTrace stackTrace) {
        AppLogger.error('Authentication state stream failed', error, stackTrace);
      });
});
final accessControlServiceProvider = Provider<AccessControlService>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) throw StateError('Supabase is not configured.');
  return AccessControlService(client);
});
final accessPolicyProvider = FutureProvider<AccessPolicy>((ref) async {
  // Re-evaluate navigation permissions after sign-in, sign-out, or session refresh.
  ref.watch(sessionUserProvider);
  try {
    return await ref
        .watch(accessControlServiceProvider)
        .currentPolicy()
        .timeout(const Duration(seconds: 12));
  } catch (error, stackTrace) {
    AppLogger.error('Access policy loading failed', error, stackTrace);
    rethrow;
  }
});
final supabaseConnectionStatusProvider = StreamProvider.autoDispose<SupabaseConnectionStatus>((ref) async* {
  final monitor = SupabaseConnectionMonitor();
  ref.onDispose(monitor.dispose);
  yield SupabaseConnectionStatus.checking;
  while (true) {
    yield await monitor.check();
    await Future<void>.delayed(const Duration(seconds: 20));
  }
});
