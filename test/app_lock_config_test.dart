import 'package:flutter_test/flutter_test.dart';
import 'package:codex_system/core/security/app_lock_service.dart';

void main() {
  group('AppLockConfig', () {
    test('parses a valid PIN configuration', () {
      final config = AppLockConfig.fromJson({
        'method': 'pin',
        'timeoutMinutes': 5,
        'biometricEnabled': true,
      });

      expect(config.method, AppLockMethod.pin);
      expect(config.timeoutMinutes, 5);
      expect(config.biometricEnabled, isTrue);
    });

    test('parses all supported lock methods', () {
      for (final method in AppLockMethod.values) {
        final config = AppLockConfig.fromJson({
          'method': method.name,
          'timeoutMinutes': 1,
          'biometricEnabled': false,
        });
        expect(config.method, method);
      }
    });

    test('rejects unknown lock methods', () {
      expect(
        () => AppLockConfig.fromJson({
          'method': 'face_image',
          'timeoutMinutes': 1,
        }),
        throwsFormatException,
      );
    });

    test('rejects unsupported auto-lock durations', () {
      for (final timeout in [-1, 2, 10, 60]) {
        expect(
          () => AppLockConfig.fromJson({
            'method': 'password',
            'timeoutMinutes': timeout,
          }),
          throwsFormatException,
        );
      }
    });

    test('validates PIN, pattern, and password secrets', () {
      expect(AppLockService.isValidSecret(AppLockMethod.pin, '1234'), isTrue);
      expect(AppLockService.isValidSecret(AppLockMethod.pin, '١٢٣٤'), isFalse);
      expect(AppLockService.isValidSecret(AppLockMethod.pin, '123'), isFalse);
      expect(AppLockService.isValidSecret(AppLockMethod.pin, '123456789'), isFalse);
      expect(AppLockService.isValidSecret(AppLockMethod.pattern, '0,1,2,5'), isTrue);
      expect(AppLockService.isValidSecret(AppLockMethod.pattern, '0,1,1,5'), isFalse);
      expect(AppLockService.isValidSecret(AppLockMethod.pattern, '0,1,9,5'), isFalse);
      expect(AppLockService.isValidSecret(AppLockMethod.password, 'securepass'), isTrue);
      expect(AppLockService.isValidSecret(AppLockMethod.password, 'short'), isFalse);
    });

    test('applies persistent progressive cooldowns after failed attempts', () {
      expect(AppLockService.cooldownForAttempt(0), 0);
      expect(AppLockService.cooldownForAttempt(4), 0);
      expect(AppLockService.cooldownForAttempt(5), 30);
      expect(AppLockService.cooldownForAttempt(9), 30);
      expect(AppLockService.cooldownForAttempt(10), 60);
      expect(AppLockService.cooldownForAttempt(15), 120);
      expect(AppLockService.cooldownForAttempt(20), 240);
      expect(AppLockService.cooldownForAttempt(25), 480);
      expect(AppLockService.cooldownForAttempt(100), 480);
    });

    test('round-trips the lock configuration', () {
      const original = AppLockConfig(
        method: AppLockMethod.pattern,
        timeoutMinutes: 15,
        biometricEnabled: false,
      );

      final restored = AppLockConfig.fromJson(original.toJson());

      expect(restored.method, original.method);
      expect(restored.timeoutMinutes, original.timeoutMinutes);
      expect(restored.biometricEnabled, original.biometricEnabled);
    });
  });
}
