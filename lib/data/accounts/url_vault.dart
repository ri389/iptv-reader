import 'dart:convert';
import 'dart:isolate';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';

import '../db/database.dart';
import 'credentials_store.dart';

/// Encrypts the stream addresses of M3U accounts before they reach the
/// database: they usually hold the password (SEC-01). The key stays in the
/// system keystore with the other secrets.
class UrlVault {
  UrlVault(this.store);

  final CredentialsStore store;

  static const _ref = 'stream_urls';
  static const _prefix = 'v1:';

  late final Future<List<int>> _key = _loadKey();

  Future<List<int>> _loadKey() async {
    final saved = (await store.read(_ref))?.password;
    if (saved != null) return base64.decode(saved);
    final key = await (await _cipher.newSecretKey()).extractBytes();
    await store.save(AccountCredentials(password: base64.encode(key)), ref: _ref);
    return key;
  }

  static final _cipher = DartAesGcm.with256bits();

  static bool isSealed(String value) => value.startsWith(_prefix);

  /// Seals a whole catalog at once, in a background isolate. Nulls stay null.
  Future<List<String?>> sealAll(List<String?> urls) async {
    if (urls.every((u) => u == null)) return urls;
    return _sealInBackground(await _key, urls);
  }

  // Static, so that the isolate only receives what it needs.
  static Future<List<String?>> _sealInBackground(List<int> key, List<String?> urls) => Isolate.run(() async {
        final secret = SecretKey(key);
        return [
          for (final u in urls)
            u == null
                ? null
                : _prefix + base64.encode((await _cipher.encrypt(utf8.encode(u), secretKey: secret)).concatenation()),
        ];
      });

  /// The address to play, or null when the key was lost: the next refresh of
  /// the account writes readable addresses again.
  Future<String?> open(String value) async {
    if (!isSealed(value)) return value;
    try {
      final box = SecretBox.fromConcatenation(base64.decode(value.substring(_prefix.length)),
          nonceLength: 12, macLength: 16);
      return utf8.decode(await _cipher.decrypt(box, secretKey: SecretKey(await _key)));
    } on SecretBoxAuthenticationError {
      return null;
    }
  }

  /// Seals the addresses written in clear by the first versions, then
  /// rewrites the file so that nothing of them is left in it.
  Future<void> sealOldAddresses(AppDatabase db) async {
    var changed = false;
    for (final table in ['channels', 'movies', 'episodes']) {
      while (true) {
        final rows = await db.customSelect(
          "SELECT id, stream_url FROM $table WHERE stream_url IS NOT NULL AND stream_url NOT LIKE '$_prefix%' LIMIT 2000",
        ).get();
        if (rows.isEmpty) break;
        changed = true;
        final sealed = await sealAll([for (final r in rows) r.read<String>('stream_url')]);
        await db.batch((b) {
          for (final (i, r) in rows.indexed) {
            b.customStatement('UPDATE $table SET stream_url = ? WHERE id = ?', [sealed[i], r.read<int>('id')]);
          }
        });
      }
    }
    if (!changed) return;
    await db.customStatement('VACUUM');
    await db.customStatement('PRAGMA wal_checkpoint(TRUNCATE)');
  }
}
