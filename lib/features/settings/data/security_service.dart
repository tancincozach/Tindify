import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/ids/id_generator.dart';
import '../../../core/time/clock.dart';

/// Small indirection so tests can run without platform secure storage.
abstract interface class SecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class FlutterSecureSecretStore implements SecretStore {
  const FlutterSecureSecretStore();
  static const _storage = FlutterSecureStorage();

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Optional 4-6 digit PIN hashed with PBKDF2-HMAC-SHA256.
/// INV-20: plain-text PINs are never stored or logged.
class SecurityService {
  SecurityService(
    this.db,
    this.ids,
    this.clock,
    this.store, {
    this.iterations = 100000,
  });

  final AppDatabase db;
  final IdGenerator ids;
  final Clock clock;
  final SecretStore store;
  final int iterations;

  static const _saltKey = 'pin.salt';
  static const _hashKey = 'pin.hash';
  static const _pinEnabledKey = 'security.pin_enabled';

  static bool isValidPin(String pin) => RegExp(r'^\d{4,6}$').hasMatch(pin);

  Future<bool> isPinEnabled() async {
    if (!await db.boolSetting(_pinEnabledKey)) return false;
    return (await store.read(_saltKey)) != null &&
        (await store.read(_hashKey)) != null;
  }

  Future<void> setPin(String pin) async {
    if (!isValidPin(pin)) {
      throw const ValidationException('PIN must be 4 to 6 digits.');
    }
    final random = Random.secure();
    final salt = Uint8List.fromList(
      List.generate(16, (_) => random.nextInt(256)),
    );
    final hash = await _derive(pin, salt);
    await store.write(_saltKey, base64Encode(salt));
    await store.write(_hashKey, base64Encode(hash));
    final now = clock.now().toUtc();
    await db.transaction(() async {
      await db.setSetting(_pinEnabledKey, 'true');
      await db
          .into(db.auditEvents)
          .insert(
            AuditEventsCompanion.insert(
              id: ids.next(),
              action: 'pin.changed',
              occurredAt: now,
              createdAt: now,
            ),
          );
    });
  }

  Future<bool> verifyPin(String pin) async {
    if (!isValidPin(pin)) return false;
    final saltText = await store.read(_saltKey);
    final hashText = await store.read(_hashKey);
    if (saltText == null || hashText == null) return false;
    final salt = base64Decode(saltText);
    final expected = base64Decode(hashText);
    final actual = await _derive(pin, salt);
    if (actual.length != expected.length) return false;
    var diff = 0;
    for (var i = 0; i < actual.length; i++) {
      diff |= actual[i] ^ expected[i];
    }
    return diff == 0;
  }

  Future<void> disablePin(String pin) async {
    if (!await verifyPin(pin)) {
      throw const ValidationException('Incorrect PIN.');
    }
    await store.delete(_saltKey);
    await store.delete(_hashKey);
    final now = clock.now().toUtc();
    await db.transaction(() async {
      await db.setSetting(_pinEnabledKey, 'false');
      await db
          .into(db.auditEvents)
          .insert(
            AuditEventsCompanion.insert(
              id: ids.next(),
              action: 'pin.changed',
              details: const Value('disabled'),
              occurredAt: now,
              createdAt: now,
            ),
          );
    });
  }

  Future<List<int>> _derive(String pin, List<int> salt) async {
    final pbkdf2 = Pbkdf2.hmacSha256(iterations: iterations, bits: 256);
    final key = await pbkdf2.deriveKeyFromPassword(password: pin, nonce: salt);
    return key.extractBytes();
  }
}
