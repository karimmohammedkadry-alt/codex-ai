import 'package:supabase_flutter/supabase_flutter.dart';

/// Company-only username/password authentication backed by Supabase Auth.
/// Username resolution happens inside the trusted Edge Function so the client
/// never needs to know or construct the account's Auth email address.
class AuthService {
  AuthService(this._client);
  final SupabaseClient _client;

  Stream<AuthState> get authChanges => _client.auth.onAuthStateChange;
  User? get currentUser => _client.auth.currentUser;

  static String normalizeUsername(String value) => value.trim().toLowerCase();

  Future<AuthResponse> signInWithUsername({
    required String username,
    required String password,
  }) async {
    final normalized = normalizeUsername(username);
    if (!RegExp(r'^[a-z0-9._-]{3,40}$').hasMatch(normalized) ||
        password.isEmpty) {
      throw const AuthException('اسم المستخدم أو كلمة المرور غير صحيحة.');
    }

    try {
      final response = await _client.functions.invoke(
        'codex-username-login',
        body: {
          'username': normalized,
          'password': password,
        },
      );

      if (response.status != 200 || response.data is! Map) {
        throw const AuthException('اسم المستخدم أو كلمة المرور غير صحيحة، أو الحساب موقوف.');
      }

      final payload = Map<String, dynamic>.from(response.data as Map);
      final sessionData = payload['session'];
      if (sessionData is! Map) {
        throw const AuthException('تعذر إنشاء جلسة تسجيل الدخول.');
      }

      final refreshToken = sessionData['refresh_token'];
      if (refreshToken is! String || refreshToken.isEmpty) {
        throw const AuthException('تعذر إنشاء جلسة تسجيل الدخول.');
      }

      // Persist the Supabase session in the normal Flutter auth client.
      return await _client.auth.setSession(refreshToken);
    } on AuthException {
      rethrow;
    } catch (_) {
      throw const AuthException('اسم المستخدم أو كلمة المرور غير صحيحة، أو الحساب موقوف.');
    }
  }

  Future<void> signOut() => _client.auth.signOut();

  Future<UserResponse> updatePassword(String password) =>
      _client.auth.updateUser(UserAttributes(password: password));
}
