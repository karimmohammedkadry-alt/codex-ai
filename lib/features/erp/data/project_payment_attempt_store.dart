import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Keeps project-payment idempotency keys across page disposal and app restarts.
/// Keys are scoped to the signed-in user and removed only after the server
/// confirms the create RPC completed successfully.
class ProjectPaymentAttemptStore {
  ProjectPaymentAttemptStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  Future<void> _tail = Future<void>.value();

  String _storageKey(String uid) => 'codex.project.payment.attempts.v1.$uid';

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
      throw const FormatException('Invalid project payment attempt store.');
    }
    final attempts = <String, String>{};
    for (final entry in decoded.entries) {
      if (entry.key is! String ||
          entry.key.isEmpty ||
          entry.value is! String ||
          (entry.value as String).isEmpty) {
        throw const FormatException('Invalid project payment attempt entry.');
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
          throw ArgumentError('A user and payment fingerprint are required.');
        }
        final attempts = await _read(uid);
        final existing = attempts[fingerprint];
        if (existing != null) return existing;
        final key = createKey();
        if (key.isEmpty) throw StateError('An idempotency key is required.');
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
          throw ArgumentError('A user and payment fingerprint are required.');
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
