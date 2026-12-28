import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import '../accounts/credentials_store.dart';
import '../db/database.dart';

enum PinCheck { ok, wrong, blocked }

class PinResult {
  const PinResult(this.check, {this.attemptsLeft = 0, this.blockedFor = Duration.zero});

  final PinCheck check;
  final int attemptsLeft;
  final Duration blockedFor;
}

/// Parental PIN (PAR-01, PAR-04, PAR-05). Only a salted, stretched hash is
/// stored (SEC-05).
class PinService {
  PinService(this.db, this.store, {DateTime Function()? clock}) : _now = clock ?? DateTime.now;

  final AppDatabase db;
  final CredentialsStore store;
  final DateTime Function() _now;

  static const maxAttempts = 5;
  static const blockDuration = Duration(minutes: 5);
  static const _iterations = 20000;

  static const _hashKey = 'pin.hash';
  static const _saltKey = 'pin.salt';
  static const _failKey = 'pin.failures';
  static const _blockKey = 'pin.blockedUntil';

  static String hash(String pin, String salt) {
    var digest = sha256.convert(utf8.encode('$salt:$pin')).bytes;
    for (var i = 0; i < _iterations; i++) {
      digest = sha256.convert([...digest, ...utf8.encode(salt)]).bytes;
    }
    return base64.encode(digest);
  }

  static bool isValidPin(String pin) => RegExp(r'^\d{4}$').hasMatch(pin);

  Future<bool> hasPin() async => await db.setting(_hashKey) != null;

  Stream<bool> watchHasPin() => db.watchSetting(_hashKey).map((v) => v != null);

  Future<void> setPin(String pin) async {
    if (!isValidPin(pin)) throw ArgumentError('PIN must be 4 digits');
    final r = Random.secure();
    final salt = base64.encode(List<int>.generate(16, (_) => r.nextInt(256)));
    await db.setSetting(_saltKey, salt);
    await db.setSetting(_hashKey, hash(pin, salt));
    await _resetFailures();
  }

  Future<void> removePin() async {
    await db.setSetting(_hashKey, null);
    await db.setSetting(_saltKey, null);
    await _resetFailures();
  }

  Future<PinResult> verify(String pin) async {
    final blockedUntil = DateTime.tryParse(await db.setting(_blockKey) ?? '');
    final now = _now();
    if (blockedUntil != null && blockedUntil.isAfter(now)) {
      return PinResult(PinCheck.blocked, blockedFor: blockedUntil.difference(now));
    }
    final stored = await db.setting(_hashKey);
    final salt = await db.setting(_saltKey);
    if (stored == null || salt == null) return const PinResult(PinCheck.ok);
    if (hash(pin, salt) == stored) {
      await _resetFailures();
      return const PinResult(PinCheck.ok);
    }
    final failures = (int.tryParse(await db.setting(_failKey) ?? '') ?? 0) + 1;
    if (failures >= maxAttempts) {
      await db.setSetting(_failKey, '0');
      await db.setSetting(_blockKey, now.add(blockDuration).toIso8601String());
      return const PinResult(PinCheck.blocked, blockedFor: blockDuration);
    }
    await db.setSetting(_failKey, '$failures');
    return PinResult(PinCheck.wrong, attemptsLeft: maxAttempts - failures);
  }

  /// PAR-05: a forgotten PIN is removed by typing the password or the M3U
  /// link of one of the accounts.
  Future<bool> resetWithAccountSecret(String secret) async {
    final typed = secret.trim();
    if (typed.isEmpty) return false;
    for (final a in await db.allAccounts()) {
      final c = await store.read(a.credentialsRef);
      if (c == null) continue;
      if (c.password == typed || c.m3uUrl == typed) {
        await removePin();
        return true;
      }
    }
    return false;
  }

  Future<void> _resetFailures() async {
    await db.setSetting(_failKey, null);
    await db.setSetting(_blockKey, null);
  }
}
