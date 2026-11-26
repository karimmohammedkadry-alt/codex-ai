import 'package:flutter_test/flutter_test.dart';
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
  test('maps unexpected failures to a safe message', () {
    final failure = AppErrorMapper.from(Exception('private detail'));
    expect(failure.code, 'unexpected');
    expect(failure.message, 'حدث خطأ غير متوقع. حاول مرة أخرى.');
    expect(failure.cause, isA<Exception>());
  });
}
