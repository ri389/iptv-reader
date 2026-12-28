import 'dart:convert';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Credentials of one account. An M3U link counts as a credential because
/// it usually embeds the password (SEC-01).
class AccountCredentials {
  const AccountCredentials({this.username, this.password, this.m3uUrl});

  final String? username;
  final String? password;
  final String? m3uUrl;

  Map<String, String?> toJson() => {'u': username, 'p': password, 'm': m3uUrl};

  factory AccountCredentials.fromJson(Map<String, dynamic> json) => AccountCredentials(
        username: json['u'] as String?,
        password: json['p'] as String?,
        m3uUrl: json['m'] as String?,
      );
}

/// Secrets live in the system keystore, never in the SQLite database.
abstract class CredentialsStore {
  Future<String> save(AccountCredentials credentials, {String? ref});
  Future<AccountCredentials?> read(String ref);
  Future<void> delete(String ref);
}

class SecureCredentialsStore implements CredentialsStore {
  SecureCredentialsStore([FlutterSecureStorage? storage]) : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  final _cache = <String, AccountCredentials>{};

  static String newRef() {
    final r = Random.secure();
    final bytes = List<int>.generate(12, (_) => r.nextInt(256));
    return 'acc_${base64Url.encode(bytes).replaceAll('=', '')}';
  }

  @override
  Future<String> save(AccountCredentials credentials, {String? ref}) async {
    final key = ref ?? newRef();
    await _storage.write(key: key, value: jsonEncode(credentials.toJson()));
    _cache[key] = credentials;
    return key;
  }

  @override
  Future<AccountCredentials?> read(String ref) async {
    final cached = _cache[ref];
    if (cached != null) return cached;
    final raw = await _storage.read(key: ref);
    if (raw == null) return null;
    final value = AccountCredentials.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    _cache[ref] = value;
    return value;
  }

  @override
  Future<void> delete(String ref) async {
    _cache.remove(ref);
    await _storage.delete(key: ref);
  }
}

/// In-memory store for tests.
class MemoryCredentialsStore implements CredentialsStore {
  final values = <String, AccountCredentials>{};
  var _next = 0;

  @override
  Future<String> save(AccountCredentials credentials, {String? ref}) async {
    final key = ref ?? 'mem_${_next++}';
    values[key] = credentials;
    return key;
  }

  @override
  Future<AccountCredentials?> read(String ref) async => values[ref];

  @override
  Future<void> delete(String ref) async => values.remove(ref);
}
