import 'package:supabase_flutter/supabase_flutter.dart';

/// Company-only username/password authentication backed by Supabase Auth.
/// Usernames are mapped to a reserved, non-deliverable email namespace because
/// Supabase password auth accepts email or phone identifiers, not usernames.
class AuthService {
  AuthService(this._client);
  final SupabaseClient _client;

  Stream<AuthState> get authChanges => _client.auth.onAuthStateChange;
  User? get currentUser => _client.auth.currentUser;

  static String normalizeUsername(String value) => value.trim().toLowerCase();
  static String usernameIdentity(String username) =>
      '${normalizeUsername(username)}@codex.invalid';

  Future<AuthResponse> signInWithUsername({
    required String username,
    required String password,
  }) async {
    final normalized = normalizeUsername(username);
    if (!RegExp(r'^[a-z0-9._-]{3,40}$').hasMatch(normalized)) {
      throw const AuthException('اسم المستخدم غير صالح');
    }
    return _client.auth.signInWithPassword(
      email: usernameIdentity(normalized),
      password: password,
    );
  }

  Future<void> signOut() => _client.auth.signOut();
  Future<UserResponse> updatePassword(String password) =>
      _client.auth.updateUser(UserAttributes(password: password));
}
