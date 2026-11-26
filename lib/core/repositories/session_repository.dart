import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/auth_service.dart';

abstract interface class SessionRepository {
  Stream<AuthState> watchAuth();
  User? get currentUser;
  Future<AuthResponse> signIn({required String username, required String password});
  Future<void> signOut();
}

class SupabaseSessionRepository implements SessionRepository {
  SupabaseSessionRepository(this._authService);
  final AuthService _authService;
  @override
  Stream<AuthState> watchAuth() => _authService.authChanges;
  @override
  User? get currentUser => _authService.currentUser;
  @override
  Future<AuthResponse> signIn({required String username, required String password}) =>
      _authService.signInWithUsername(username: username, password: password);
  @override
  Future<void> signOut() => _authService.signOut();
}
