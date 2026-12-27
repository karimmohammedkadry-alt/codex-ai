import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class InvoicePaymentAttempt {
  const InvoicePaymentAttempt({
    required this.fingerprint,
    required this.idempotencyKey,
  });

  final String fingerprint;
  final String idempotencyKey;

  Map<String, dynamic> toJson() => {
        'fingerprint': fingerprint,
        'idempotency_key': idempotencyKey,
      };

  factory InvoicePaymentAttempt.fromJson(Map<String, dynamic> json) {
    final fingerprint = json['fingerprint'];
    final idempotencyKey = json['idempotency_key'];
    if (fingerprint is! String ||
        fingerprint.isEmpty ||
        idempotencyKey is! String ||
        idempotencyKey.isEmpty) {
      throw const FormatException('Invalid invoice payment attempt record.');
    }
    return InvoicePaymentAttempt(
      fingerprint: fingerprint,
      idempotencyKey: idempotencyKey,
    );
  }
}

/// Persists uncertain payment idempotency keys across page disposal and app
/// restarts. Keys are scoped to the signed-in user and are removed only after
/// the server confirms the payment RPC succeeded.
class InvoicePaymentAttemptStore {
  InvoicePaymentAttemptStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  Future<void> _tail = Future<void>.value();

  String _storageKey(String uid) => 'codex.invoice.payment.attempts.v1.$uid';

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

  Future<Map<String, InvoicePaymentAttempt>> _read(String uid) async {
    final raw = await _storage.read(key: _storageKey(uid));
    if (raw == null || raw.isEmpty) return {};
    final decoded = jsonDecode(raw);
    if (decoded is! Map) {
      throw const FormatException('Invalid invoice payment attempt store.');
    }
    final attempts = <String, InvoicePaymentAttempt>{};
    for (final entry in decoded.entries) {
      if (entry.key is! String || entry.value is! Map) {
        throw const FormatException('Invalid invoice payment attempt entry.');
      }
      attempts[entry.key as String] = InvoicePaymentAttempt.fromJson(
        Map<String, dynamic>.from(entry.value as Map),
      );
    }
    return attempts;
  }

  Future<InvoicePaymentAttempt?> get(String uid, String invoiceId) =>
      _serialized(() async {
        if (uid.isEmpty || invoiceId.isEmpty) {
          throw ArgumentError('A user and invoice are required.');
        }
        final attempts = await _read(uid);
        return attempts[invoiceId];
      });

  Future<void> save(
    String uid,
    String invoiceId,
    InvoicePaymentAttempt attempt,
  ) =>
      _serialized(() async {
        if (uid.isEmpty || invoiceId.isEmpty) {
          throw ArgumentError('A user and invoice are required.');
        }
        final attempts = await _read(uid);
        attempts[invoiceId] = attempt;
        await _storage.write(
          key: _storageKey(uid),
          value: jsonEncode({
            for (final entry in attempts.entries)
              entry.key: entry.value.toJson(),
          }),
        );
      });

  Future<void> remove(String uid, String invoiceId) =>
      _serialized(() async {
        if (uid.isEmpty || invoiceId.isEmpty) {
          throw ArgumentError('A user and invoice are required.');
        }
        final attempts = await _read(uid);
        attempts.remove(invoiceId);
        if (attempts.isEmpty) {
          await _storage.delete(key: _storageKey(uid));
        } else {
          await _storage.write(
            key: _storageKey(uid),
            value: jsonEncode({
              for (final entry in attempts.entries)
                entry.key: entry.value.toJson(),
            }),
          );
        }
      });
}
