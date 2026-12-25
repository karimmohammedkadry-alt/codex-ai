import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:http/http.dart' as http;

/// App-level fallback for compromised-password screening on plans where
/// Supabase Auth's native leaked-password protection is unavailable.
///
/// Only the first five characters of the local SHA-1 digest are sent to HIBP.
/// The full password and full digest are never sent to HIBP or logged here.
class PasswordSecurityException implements Exception {
  const PasswordSecurityException(this.message);
  final String message;

  @override
  String toString() => message;
}

class PasswordSecurityService {
  PasswordSecurityService({http.Client? client}) : _client = client;

  final http.Client? _client;
  static const int minimumLength = 12;
  static const Duration _requestTimeout = Duration(seconds: 6);

  static bool meetsMinimumStrength(String password) =>
      password.length >= minimumLength;

  Future<void> validate(String password) async {
    if (!meetsMinimumStrength(password)) {
      throw const PasswordSecurityException(
        'كلمة المرور لازم تكون 12 حرف على الأقل.',
      );
    }

    final digest = await Sha1().hash(utf8.encode(password));
    final fullHash = digest.bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join()
        .toUpperCase();
    final prefix = fullHash.substring(0, 5);
    final suffix = fullHash.substring(5);

    final client = _client ?? http.Client();
    try {
      final response = await client
          .get(
            Uri.https('api.pwnedpasswords.com', '/range/$prefix'),
            headers: const {'Add-Padding': 'true'},
          )
          .timeout(_requestTimeout);

      if (response.statusCode != 200) {
        throw const PasswordSecurityException(
          'خدمة فحص أمان كلمة المرور مش متاحة دلوقتي. حاول بعد شوية.',
        );
      }

      final compromised = response.body.split(RegExp(r'\r?\n')).any((line) {
        final parts = line.split(':');
        if (parts.length != 2) return false;
        final candidate = parts.first.trim().toUpperCase();
        final count = int.tryParse(parts.last.trim()) ?? 0;
        return candidate == suffix && count > 0;
      });

      if (compromised) {
        throw const PasswordSecurityException(
          'كلمة المرور دي ظهرت في تسريبات سابقة. اختار كلمة مختلفة.',
        );
      }
    } on PasswordSecurityException {
      rethrow;
    } catch (_) {
      throw const PasswordSecurityException(
        'تعذر التحقق من أمان كلمة المرور بسبب الاتصال. حاول تاني بعد ما الشبكة تستقر.',
      );
    } finally {
      if (_client == null) client.close();
    }
  }
}
