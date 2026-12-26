import 'dart:async';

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
      throw const AuthException(
        'اسم المستخدم أو كلمة المرور غير صحيحة، أو الحساب موقوف.',
      );
    }

    try {
      final response = await _client.functions
          .invoke(
            'codex-username-login',
            body: {
              'username': normalized,
              'password': password,
            },
          )
          .timeout(const Duration(seconds: 25));

      if (response.status == 401) {
        throw const AuthException(
          'اسم المستخدم أو كلمة المرور غير صحيحة، أو الحساب موقوف.',
        );
      }
      if (response.status == 403) {
        throw const AuthException(
          'تم رفض طلب تسجيل الدخول من التطبيق. تواصل مع مسؤول النظام.',
        );
      }
      if (response.status >= 500) {
        throw const AuthException(
          'خدمة تسجيل الدخول غير متاحة مؤقتًا. حاول مرة أخرى بعد قليل.',
        );
      }
      if (response.status != 200 || response.data is! Map) {
        throw const AuthException(
          'تعذر إتمام تسجيل الدخول. حاول مرة أخرى.',
        );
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

      return await _client.auth.setSession(refreshToken);
    } on AuthException {
      rethrow;
    } on TimeoutException {
      throw const AuthException(
        'الاتصال بالإنترنت بطيء ولم يكتمل تسجيل الدخول. تحقق من الشبكة وحاول مرة أخرى.',
      );
    } catch (error) {
      final details = error.toString().toLowerCase();
      // supabase_flutter throws FunctionException for non-2xx Edge Function
      // responses; those are server responses, not connectivity failures.
      final dynamic functionError = error;
      int? functionStatus;
      try {
        functionStatus = functionError.status as int?;
      } catch (_) {
        try {
          functionStatus = functionError.statusCode as int?;
        } catch (_) {}
      }

      if (functionStatus == 400 || functionStatus == 401 ||
          details.contains('401') || details.contains('invalid username or password') ||
          details.contains('invalid_credentials')) {
        throw const AuthException(
          'اسم المستخدم أو كلمة المرور غير صحيحة، أو الحساب موقوف.',
        );
      }
      if (functionStatus == 403 || details.contains('403') || details.contains('origin not allowed')) {
        throw const AuthException(
          'تم رفض طلب تسجيل الدخول من التطبيق. تواصل مع مسؤول النظام.',
        );
      }
      if ((functionStatus != null && functionStatus >= 500) ||
          details.contains('500') ||
          details.contains('502') ||
          details.contains('503') ||
          details.contains('504')) {
        throw const AuthException(
          'خدمة تسجيل الدخول غير متاحة مؤقتًا. حاول مرة أخرى بعد قليل.',
        );
      }
      if (details.contains('timeout') ||
          details.contains('socket') ||
          details.contains('network') ||
          details.contains('failed host lookup') ||
          details.contains('connection') ||
          details.contains('xmlhttprequest') ||
          details.contains('clientexception')) {
        throw const AuthException(
          'الاتصال بالإنترنت ضعيف أو انقطع أثناء تسجيل الدخول. تحقق من الشبكة وحاول مرة أخرى.',
        );
      }
      throw const AuthException(
        'تعذر الاتصال بخدمة تسجيل الدخول. تحقق من الإنترنت وحاول مرة أخرى.',
      );
    }
  }

  Future<void> signOut() => _client.auth.signOut();

  Future<UserResponse> updatePassword(String password) =>
      _client.auth.updateUser(UserAttributes(password: password));
}
