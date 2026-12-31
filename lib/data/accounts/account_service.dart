import 'package:dio/dio.dart';
import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;

import '../db/database.dart';
import '../errors.dart';
import '../sources/m3u_source.dart';
import '../sources/models.dart';
import '../sources/xtream_client.dart';
import '../sync/catalog_writer.dart';
import 'credentials_store.dart';
import 'url_vault.dart';

/// Adds, edits and removes accounts, and hands out authenticated clients.
class AccountService {
  AccountService(this.db, this.store, {this.dioFactory});

  final AppDatabase db;
  final CredentialsStore store;
  late final vault = UrlVault(store);

  /// Lets tests inject a fake HTTP layer.
  final Dio Function()? dioFactory;

  /// Checks the credentials, then saves the account (CPT-01, CPT-09).
  Future<int> addXtream({
    required String name,
    required String server,
    required String username,
    required String password,
    String? userAgent,
  }) async {
    final creds = XtreamCredentials(
      server: XtreamCredentials.normalizeServer(server),
      username: username.trim(),
      password: password.trim(),
    );
    final status = await XtreamClient(creds, dio: dioFactory?.call(), userAgent: userAgent).authenticate();
    final ref = await store.save(AccountCredentials(username: creds.username, password: creds.password));
    return db.insertAccount(AccountsCompanion.insert(
      name: name.trim().isEmpty ? Uri.parse(creds.server).host : name.trim(),
      kind: AccountKind.xtream.index,
      server: Value(creds.server),
      credentialsRef: ref,
      userAgent: Value(userAgent),
      expiresAt: Value(status.expiresAt),
      maxConnections: Value(status.maxConnections),
      activeConnections: Value(status.activeConnections),
      status: Value(status.status),
    ));
  }

  /// Downloads and checks the playlist, saves the account and its catalog in
  /// one go so the list is not downloaded twice (CPT-02).
  Future<int> addM3u({
    required String name,
    required String url,
    String? userAgent,
    void Function(double)? onProgress,
  }) async {
    final trimmed = url.trim();
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !(uri.isScheme('http') || uri.isScheme('https'))) {
      throw const SourceFailure(SourceFailureKind.invalidList, 'not an http(s) url');
    }
    final catalog = await M3uSource(trimmed, dio: dioFactory?.call(), userAgent: userAgent)
        .fetchCatalog(onProgress: (p) => onProgress?.call(p * 0.5));
    return _saveM3u(name.trim().isEmpty ? uri.host : name.trim(), catalog,
        AccountCredentials(m3uUrl: trimmed), userAgent, onProgress);
  }

  /// Adds the playlist file [path] of this device, or reads it again when it
  /// was added before (PLT-08).
  Future<int> addM3uFile(String path, {void Function(double)? onProgress}) async {
    final url = Uri.file(path).toString();
    for (final a in await db.allAccounts()) {
      if ((await credentials(a))?.m3uUrl != url) continue;
      final catalog = await M3uSource(url).fetchCatalog();
      await _writeM3u(a.id, catalog, onProgress);
      return a.id;
    }
    final catalog = await M3uSource(url).fetchCatalog();
    return _saveM3u(p.basenameWithoutExtension(path), catalog, AccountCredentials(m3uUrl: url), null, onProgress);
  }

  /// The list is a file of this device: it means nothing to another one.
  Future<bool> isLocalFile(AccountRow a) async =>
      a.kind == AccountKind.m3u.index && ((await credentials(a))?.m3uUrl?.startsWith('file:') ?? true);

  Future<int> _saveM3u(String name, SourceCatalog catalog, AccountCredentials creds, String? userAgent,
      void Function(double)? onProgress) async {
    final ref = await store.save(creds);
    final id = await db.insertAccount(AccountsCompanion.insert(
      name: name,
      kind: AccountKind.m3u.index,
      credentialsRef: ref,
      userAgent: Value(userAgent),
      epgUrl: Value(catalog.epgUrl),
    ));
    await _writeM3u(id, catalog, onProgress);
    return id;
  }

  Future<void> _writeM3u(int id, SourceCatalog catalog, void Function(double)? onProgress) async {
    await CatalogWriter(db, vault: vault).write(id, catalog, onProgress: (p) => onProgress?.call(0.5 + p * 0.5));
    await db.updateAccount(
      id,
      AccountsCompanion(
        lastSyncAt: Value(DateTime.now()),
        lastSyncError: const Value(null),
        lastSkipped: Value(catalog.skippedEntries),
        epgUrl: Value(catalog.epgUrl),
      ),
    );
  }

  /// Saves an account received from a linked device. That device already
  /// checked it, so nothing is contacted here; the catalog syncs afterwards.
  Future<int> importAccount({
    required String name,
    required AccountKind kind,
    required AccountCredentials credentials,
    String? server,
    String? userAgent,
    String? epgUrl,
  }) async {
    final ref = await store.save(credentials);
    return db.insertAccount(AccountsCompanion.insert(
      name: name,
      kind: kind.index,
      server: Value(server),
      credentialsRef: ref,
      userAgent: Value(userAgent),
      epgUrl: Value(epgUrl),
    ));
  }

  Future<void> rename(int id, String name) => db.updateAccount(id, AccountsCompanion(name: Value(name.trim())));

  /// Changes Xtream credentials after checking them (CPT-06). Favorites and
  /// history stay: they belong to the account, not to its password.
  Future<void> updateXtream(AccountRow account,
      {required String name,
      required String server,
      required String username,
      required String password,
      String? userAgent}) async {
    final creds = XtreamCredentials(
        server: XtreamCredentials.normalizeServer(server), username: username.trim(), password: password.trim());
    final status = await XtreamClient(creds, dio: dioFactory?.call(), userAgent: userAgent).authenticate();
    await store.save(AccountCredentials(username: creds.username, password: creds.password), ref: account.credentialsRef);
    await db.updateAccount(
      account.id,
      AccountsCompanion(
        name: name.trim().isEmpty ? const Value.absent() : Value(name.trim()),
        server: Value(creds.server),
        userAgent: Value(userAgent),
        expiresAt: Value(status.expiresAt),
        maxConnections: Value(status.maxConnections),
        activeConnections: Value(status.activeConnections),
        status: Value(status.status),
      ),
    );
  }

  /// Changes the link of an M3U account once the new list was read.
  Future<void> updateM3u(AccountRow account,
      {required String name, required String url, String? userAgent, void Function(double)? onProgress}) async {
    final trimmed = url.trim();
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !(uri.isScheme('http') || uri.isScheme('https') || uri.isScheme('file'))) {
      throw const SourceFailure(SourceFailureKind.invalidList, 'not an http(s) url');
    }
    final catalog = await M3uSource(trimmed, dio: dioFactory?.call(), userAgent: userAgent)
        .fetchCatalog(onProgress: (p) => onProgress?.call(p * 0.5));
    await store.save(AccountCredentials(m3uUrl: trimmed), ref: account.credentialsRef);
    await db.updateAccount(
      account.id,
      AccountsCompanion(
        name: name.trim().isEmpty ? const Value.absent() : Value(name.trim()),
        userAgent: Value(userAgent),
      ),
    );
    await _writeM3u(account.id, catalog, onProgress);
  }

  /// Deletes the account, its catalog and its secrets (CPT-06).
  Future<void> delete(AccountRow account) async {
    await db.deleteAccount(account.id);
    await store.delete(account.credentialsRef);
  }

  Future<AccountCredentials?> credentials(AccountRow account) => store.read(account.credentialsRef);

  Future<XtreamClient?> xtreamClient(AccountRow account) async {
    if (account.kind != AccountKind.xtream.index || account.server == null) return null;
    final c = await credentials(account);
    if (c?.username == null || c?.password == null) return null;
    return XtreamClient(
      XtreamCredentials(server: account.server!, username: c!.username!, password: c.password!),
      dio: dioFactory?.call(),
      userAgent: account.userAgent,
    );
  }

  /// Updates status, expiry and connections (CPT-07).
  Future<void> refreshStatus(AccountRow account) async {
    final client = await xtreamClient(account);
    if (client == null) return;
    final s = await client.accountStatus();
    await db.updateAccount(
      account.id,
      AccountsCompanion(
        expiresAt: Value(s.expiresAt),
        maxConnections: Value(s.maxConnections),
        activeConnections: Value(s.activeConnections),
        status: Value(s.status),
      ),
    );
  }
}
