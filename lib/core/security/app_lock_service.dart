import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

enum AppLockMethod { pin, pattern, password }

class AppLockConfig {
  const AppLockConfig({
    required this.method,
    required this.timeoutMinutes,
    required this.biometricEnabled,
  });

  final AppLockMethod method;
  final int timeoutMinutes;
  final bool biometricEnabled;

  Map<String, Object?> toJson() => {
        'method': method.name,
        'timeoutMinutes': timeoutMinutes,
        'biometricEnabled': biometricEnabled,
      };

  factory AppLockConfig.fromJson(Map<String, dynamic> json) {
    final methodName = json['method'] as String?;
    final method = AppLockMethod.values.where((value) => value.name == methodName);
    if (method.isEmpty) {
      throw const FormatException('Unknown App Lock method.');
    }
    final timeoutMinutes = (json['timeoutMinutes'] as num?)?.toInt() ?? 1;
    if (![0, 1, 5, 15].contains(timeoutMinutes)) {
      throw const FormatException('Invalid App Lock timeout.');
    }
    return AppLockConfig(
      method: method.first,
      timeoutMinutes: timeoutMinutes,
      biometricEnabled: json['biometricEnabled'] == true,
    );
  }
}

/// Stores per-account lock verifiers only in device secure storage.
/// Biometric matching is delegated to the operating system; no biometric data
/// or raw PIN/password/pattern is stored by CODEX.
class AppLockService {
  AppLockService({
    FlutterSecureStorage? storage,
    LocalAuthentication? authentication,
  })  : _storage = storage ?? const FlutterSecureStorage(),
        _authentication = authentication ?? LocalAuthentication();

  final FlutterSecureStorage _storage;
  final LocalAuthentication _authentication;
  static const _kdf = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: 120000,
    bits: 256,
  );

  String _key(String userId) => 'codex_app_lock_v1_$userId';
  String _attemptKey(String userId) => 'codex_app_lock_attempts_v1_$userId';

  Future<int> remainingLockoutSeconds(String userId) async {
    final raw = await _storage.read(key: _attemptKey(userId));
    if (raw == null) return 0;
    try {
      final state = jsonDecode(raw) as Map<String, dynamic>;
      final blockedUntil = (state['blockedUntil'] as num?)?.toInt() ?? 0;
      final remaining = ((blockedUntil - DateTime.now().millisecondsSinceEpoch) / 1000).ceil();
      return remaining > 0 ? remaining : 0;
    } catch (_) {
      // Invalid throttling metadata must not prevent the user from authenticating.
      await _storage.delete(key: _attemptKey(userId));
      return 0;
    }
  }

  Future<int> recordFailedAttempt(String userId) async {
    final key = _attemptKey(userId);
    var attempts = 0;
    final raw = await _storage.read(key: key);
    if (raw != null) {
      try {
        final state = jsonDecode(raw) as Map<String, dynamic>;
        attempts = (state['attempts'] as num?)?.toInt() ?? 0;
        final blockedUntil = (state['blockedUntil'] as num?)?.toInt() ?? 0;
        final remaining = ((blockedUntil - DateTime.now().millisecondsSinceEpoch) / 1000).ceil();
        if (remaining > 0) return remaining;
      } catch (_) {
        attempts = 0;
      }
    }
    attempts++;
    var cooldown = 0;
    if (attempts >= 5) {
      final escalation = ((attempts - 5) ~/ 5).clamp(0, 4);
      cooldown = 30 * (1 << escalation);
    }
    final blockedUntil = cooldown == 0
        ? 0
        : DateTime.now().add(Duration(seconds: cooldown)).millisecondsSinceEpoch;
    await _storage.write(
      key: key,
      value: jsonEncode({'attempts': attempts, 'blockedUntil': blockedUntil}),
    );
    return cooldown;
  }

  Future<void> clearFailedAttempts(String userId) =>
      _storage.delete(key: _attemptKey(userId));

  bool get _hasSecureWebContext {
    if (!kIsWeb) return true;
    final uri = Uri.base;
    return uri.scheme == 'https' ||
        uri.host == 'localhost' ||
        uri.host == '127.0.0.1';
  }

  Future<AppLockConfig?> readConfig(String userId) async {
    if (!_hasSecureWebContext) return null;
    final raw = await _storage.read(key: _key(userId));
    if (raw == null) return null;
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      if (data['enabled'] != true ||
          data['salt'] is! String ||
          data['verifier'] is! String) {
        throw StateError('App Lock secure configuration is incomplete.');
      }
      return AppLockConfig.fromJson(data);
    } catch (_) {
      throw StateError('App Lock secure configuration is unreadable.');
    }
  }

  Future<bool> isConfigured(String userId) async {
    final raw = await _storage.read(key: _key(userId));
    if (raw == null) return false;
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      return data['enabled'] == true &&
          data['salt'] is String &&
          data['verifier'] is String;
    } catch (_) {
      return false;
    }
  }

  Future<void> configure({
    required String userId,
    required AppLockMethod method,
    required String secret,
    required int timeoutMinutes,
    required bool biometricEnabled,
  }) async {
    final validPin = secret.length >= 4 &&
        secret.length <= 8 &&
        secret.codeUnits.every((unit) => unit >= 48 && unit <= 57);
    final validPattern = secret.split(',').length >= 4 &&
        secret.split(',').every((part) {
          final value = int.tryParse(part);
          return value != null && value >= 0 && value <= 8;
        }) &&
        secret.split(',').toSet().length == secret.split(',').length;
    if (userId.isEmpty ||
        ![0, 1, 5, 15].contains(timeoutMinutes) ||
        (method == AppLockMethod.pin && !validPin) ||
        (method == AppLockMethod.pattern && !validPattern) ||
        (method == AppLockMethod.password && secret.length < 8)) {
      throw ArgumentError('Invalid App Lock configuration.');
    }
    if (!_hasSecureWebContext) {
      throw StateError('Web App Lock requires HTTPS or localhost.');
    }
    final salt = List<int>.generate(16, (_) => Random.secure().nextInt(256));
    final verifier = await _derive(secret, salt);
    final data = <String, Object?>{
      'enabled': true,
      ...AppLockConfig(
        method: method,
        timeoutMinutes: timeoutMinutes,
        biometricEnabled: biometricEnabled,
      ).toJson(),
      'salt': base64Encode(salt),
      'verifier': base64Encode(verifier),
      'version': 1,
    };
    await _storage.write(key: _key(userId), value: jsonEncode(data));
    await clearFailedAttempts(userId);
  }

  Future<bool> verify(String userId, String secret) async {
    final raw = await _storage.read(key: _key(userId));
    if (raw == null) return false;
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      if (data['enabled'] != true) return false;
      final salt = base64Decode(data['salt'] as String);
      final expected = base64Decode(data['verifier'] as String);
      final actual = await _derive(secret, salt);
      if (actual.length != expected.length) return false;
      var difference = 0;
      for (var i = 0; i < actual.length; i++) {
        difference |= actual[i] ^ expected[i];
      }
      return difference == 0;
    } catch (_) {
      return false;
    }
  }

  Future<void> disable(String userId) async {
    await _storage.delete(key: _key(userId));
    await clearFailedAttempts(userId);
  }

  Future<List<BiometricType>> availableBiometrics() async {
    if (kIsWeb) return const [];
    try {
      final supported = await _authentication.isDeviceSupported();
      if (!supported) return const [];
      return await _authentication.getAvailableBiometrics();
    } catch (_) {
      return const [];
    }
  }

  Future<bool> authenticateBiometric() async {
    if (kIsWeb) return false;
    try {
      final available = await availableBiometrics();
      if (available.isEmpty) return false;
      final windows = defaultTargetPlatform == TargetPlatform.windows;
      return await _authentication.authenticate(
        localizedReason: 'تحقق من هويتك لفتح CODEX SYSTEM',
        biometricOnly: !windows,
        persistAcrossBackgrounding: true,
      );
    } catch (_) {
      return false;
    }
  }

  Future<List<int>> _derive(String secret, List<int> salt) async {
    final key = await _kdf.deriveKey(
      secretKey: SecretKey(utf8.encode(secret)),
      nonce: salt,
    );
    return key.extractBytes();
  }
}

final appLockServiceProvider = Provider<AppLockService>((ref) => AppLockService());
final appLockConfigRevisionProvider = StateProvider<int>((ref) => 0);
).hasMatch(secret)) ||
        (method == AppLockMethod.pattern &&
            secret.split(',').length < 4) ||
        (method == AppLockMethod.password && secret.length < 8)) {
      throw ArgumentError('Invalid App Lock configuration.');
    }
    if (!_hasSecureWebContext) {
      throw StateError('Web App Lock requires HTTPS or localhost.');
    }
    final salt = List<int>.generate(16, (_) => Random.secure().nextInt(256));
    final verifier = await _derive(secret, salt);
    final data = <String, Object?>{
      'enabled': true,
      ...AppLockConfig(
        method: method,
        timeoutMinutes: timeoutMinutes,
        biometricEnabled: biometricEnabled,
      ).toJson(),
      'salt': base64Encode(salt),
      'verifier': base64Encode(verifier),
      'version': 1,
    };
    await _storage.write(key: _key(userId), value: jsonEncode(data));
  }

  Future<bool> verify(String userId, String secret) async {
    final raw = await _storage.read(key: _key(userId));
    if (raw == null) return false;
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      if (data['enabled'] != true) return false;
      final salt = base64Decode(data['salt'] as String);
      final expected = base64Decode(data['verifier'] as String);
      final actual = await _derive(secret, salt);
      if (actual.length != expected.length) return false;
      var difference = 0;
      for (var i = 0; i < actual.length; i++) {
        difference |= actual[i] ^ expected[i];
      }
      return difference == 0;
    } catch (_) {
      return false;
    }
  }

  Future<void> disable(String userId) => _storage.delete(key: _key(userId));

  Future<List<BiometricType>> availableBiometrics() async {
    if (kIsWeb) return const [];
    try {
      final supported = await _authentication.isDeviceSupported();
      if (!supported) return const [];
      return await _authentication.getAvailableBiometrics();
    } catch (_) {
      return const [];
    }
  }

  Future<bool> authenticateBiometric() async {
    if (kIsWeb) return false;
    try {
      final available = await availableBiometrics();
      if (available.isEmpty) return false;
      final windows = defaultTargetPlatform == TargetPlatform.windows;
      return await _authentication.authenticate(
        localizedReason: 'تحقق من هويتك لفتح CODEX SYSTEM',
        biometricOnly: !windows,
        persistAcrossBackgrounding: true,
      );
    } catch (_) {
      return false;
    }
  }

  Future<List<int>> _derive(String secret, List<int> salt) async {
    final key = await _kdf.deriveKey(
      secretKey: SecretKey(utf8.encode(secret)),
      nonce: salt,
    );
    return key.extractBytes();
  }
}

final appLockServiceProvider = Provider<AppLockService>((ref) => AppLockService());
final appLockConfigRevisionProvider = StateProvider<int>((ref) => 0);
