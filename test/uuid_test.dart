import 'package:flutter_test/flutter_test.dart';
import 'package:codex_system/core/utils/uuid.dart';

void main() {
  test('generated IDs are RFC 4122 UUID v4 strings suitable for PostgreSQL uuid columns', () {
    final value = generateUuidV4();
    expect(value, matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));
  });
}
