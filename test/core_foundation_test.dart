import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:codex_system/core/config/environment.dart';
import 'package:codex_system/core/errors/app_failure.dart';

void main() {
  group('Environment parsing', () {
    test('recognizes production', () {
      expect(parseEnvironment('production'), AppEnvironment.production);
    });
    test('recognizes staging', () {
      expect(parseEnvironment('Staging'), AppEnvironment.staging);
    });
    test('defaults unknown environment to development', () {
      expect(parseEnvironment('anything'), AppEnvironment.development);
    });
  });

  group('Backend error mapping', () {
    test('maps unexpected failures without exposing private details', () {
      final failure = AppErrorMapper.from(Exception('private database detail'));
      expect(failure.code, 'unexpected');
      expect(failure.message, 'حدث خطأ غير متوقع. حاول مرة أخرى.');
      expect(failure.message, isNot(contains('private database detail')));
      expect(failure.cause, isA<Exception>());
      expect(failure.retryable, isTrue);
    });

    test('maps authentication failures to a safe Arabic message', () {
      final failure = AppErrorMapper.from(const AuthException('invalid credentials'));
      expect(failure.code, 'authentication');
      expect(failure.message, contains('اسم المستخدم'));
    });

    test('maps RLS permission errors without exposing SQL details', () {
      final failure = AppErrorMapper.from(
        const PostgrestException(message: 'row level security policy denied', code: '42501'),
      );
      expect(failure.code, 'permission_denied');
      expect(failure.message, 'ليست لديك صلاحية لتنفيذ هذا الإجراء.');
    });

    test('maps duplicate database records', () {
      final failure = AppErrorMapper.from(
        const PostgrestException(message: 'duplicate key', code: '23505'),
      );
      expect(failure.code, 'duplicate');
      expect(failure.message, 'هذه البيانات مسجلة بالفعل.');
    });
  });
}
