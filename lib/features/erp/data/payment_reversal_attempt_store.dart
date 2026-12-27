import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Persists reversal request keys until the server confirms the request.
/// The user-scoped fingerprint makes retries after a timeout/app restart
/// resolve to the same immutable reversal request.
class PaymentReversalAttemptStore {
  PaymentReversalAttemptStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  Future<void> _tail = Future<void>.value();

  String _storageKey(String uid) => 'codex.payment.reversal.attempts.v1.$uid';

  Future<T> _serialized<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _tail = _tail.then((_) async {
      try {
        completer.complete(await action());
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });
    return completer.future;
  }

  Future<Map<String, String>> _read(String uid) async {
    final raw = await _storage.read(key: _storageKey(uid));
    if (raw == null || raw.isEmpty) return {};
    final decoded = jsonDecode(raw);
    if (decoded is! Map) {
      throw const FormatException('Invalid payment reversal attempt store.');
    }
    final attempts = <String, String>{};
    for (final entry in decoded.entries) {
      if (entry.key is! String ||
          entry.key.isEmpty ||
          entry.value is! String ||
          (entry.value as String).isEmpty) {
        throw const FormatException('Invalid payment reversal attempt entry.');
      }
      attempts[entry.key as String] = entry.value as String;
    }
    return attempts;
  }

  Future<String> getOrCreate(
    String uid,
    String fingerprint, {
    required String Function() createKey,
  }) =>
      _serialized(() async {
        if (uid.isEmpty || fingerprint.isEmpty) {
          throw ArgumentError('A user and reversal fingerprint are required.');
        }
        final attempts = await _read(uid);
        final existing = attempts[fingerprint];
        if (existing != null) return existing;
        final key = createKey();
        if (key.isEmpty) throw StateError('A reversal idempotency key is required.');
        attempts[fingerprint] = key;
        await _storage.write(
          key: _storageKey(uid),
          value: jsonEncode(attempts),
        );
        return key;
      });

  Future<void> remove(String uid, String fingerprint) =>
      _serialized(() async {
        if (uid.isEmpty || fingerprint.isEmpty) {
          throw ArgumentError('A user and reversal fingerprint are required.');
        }
        final attempts = await _read(uid);
        attempts.remove(fingerprint);
        if (attempts.isEmpty) {
          await _storage.delete(key: _storageKey(uid));
        } else {
          await _storage.write(
            key: _storageKey(uid),
            value: jsonEncode(attempts),
          );
        }
      });
}
