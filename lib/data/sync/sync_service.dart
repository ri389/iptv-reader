import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show debugPrint;

import '../accounts/account_service.dart';
import '../db/database.dart';
import '../errors.dart';
import '../sources/m3u_source.dart';
import '../sources/models.dart';
import 'catalog_writer.dart';

class SyncProgress {
  const SyncProgress({required this.accountId, required this.progress, this.done = false, this.failure});

  final int accountId;

  /// 0..1. Download is the first half, writing the second.
  final double progress;
  final bool done;
  final SourceFailure? failure;
}

/// Runs catalog refreshes in the background (SYN-01, SYN-04, SYN-05).
class SyncService {
  SyncService(this.db, this.accounts);

  final AppDatabase db;
  final AccountService accounts;

  final _controller = StreamController<SyncProgress>.broadcast();
  final _running = <int, Future<void>>{};
  final _last = <int, SyncProgress>{};
  Timer? _timer;
  int _playing = 0;

  static const intervalKey = 'sync.intervalHours';
  static const defaultIntervalHours = 24;

  Stream<SyncProgress> get progress => _controller.stream;
  SyncProgress? current(int accountId) => _last[accountId];
  bool isRunning(int accountId) => _running.containsKey(accountId);

  void _emit(SyncProgress p) {
    _last[p.accountId] = p;
    if (!_controller.isClosed) _controller.add(p);
  }

  /// Refreshes one account. A second call while running returns the same work.
  Future<void> sync(int accountId) => _running[accountId] ??= _run(accountId).whenComplete(() {
        _running.remove(accountId);
      });

  Future<void> _run(int accountId) async {
    final account = await db.accountById(accountId);
    if (account == null) return;
    _emit(SyncProgress(accountId: accountId, progress: 0));
    try {
      final catalog = await _fetch(account, (p) => _emit(SyncProgress(accountId: accountId, progress: p * 0.5)));
      await CatalogWriter(db, vault: accounts.vault).write(
        accountId,
        catalog,
        onProgress: (p) => _emit(SyncProgress(accountId: accountId, progress: 0.5 + p * 0.5)),
      );
      await db.updateAccount(
        accountId,
        AccountsCompanion(
          lastSyncAt: Value(DateTime.now()),
          lastSyncError: const Value(null),
          lastSkipped: Value(catalog.skippedEntries),
          epgUrl: catalog.epgUrl == null ? const Value.absent() : Value(catalog.epgUrl),
        ),
      );
      if (account.kind == AccountKind.xtream.index) {
        try {
          await accounts.refreshStatus(account);
        } on SourceFailure {
          // Status is informative only; the catalog refresh already succeeded.
        }
      }
      _emit(SyncProgress(accountId: accountId, progress: 1, done: true));
    } on SourceFailure catch (f) {
      // SYN-09: the previous catalog is left untouched.
      await db.updateAccount(accountId, AccountsCompanion(lastSyncError: Value(f.kind.name)));
      _emit(SyncProgress(accountId: accountId, progress: 1, done: true, failure: f));
    } catch (e, st) {
      debugPrint('Sync failed: ${describeError(e)}\n$st');
      final f = SourceFailure(SourceFailureKind.unknown, e.runtimeType.toString());
      await db.updateAccount(accountId, AccountsCompanion(lastSyncError: Value(f.kind.name)));
      _emit(SyncProgress(accountId: accountId, progress: 1, done: true, failure: f));
    }
  }

  Future<SourceCatalog> _fetch(AccountRow account, void Function(double) onProgress) async {
    if (account.kind == AccountKind.xtream.index) {
      final client = await accounts.xtreamClient(account);
      if (client == null) throw const SourceFailure(SourceFailureKind.invalidCredentials);
      return client.fetchCatalog(onProgress: onProgress);
    }
    final creds = await accounts.credentials(account);
    final url = creds?.m3uUrl;
    if (url == null) {
      // Nothing says where the list came from.
      throw const SourceFailure(SourceFailureKind.invalidList, 'local playlist');
    }
    return M3uSource(url, userAgent: account.userAgent).fetchCatalog(onProgress: onProgress);
  }

  /// While a video plays, the whole connection is left to it: automatic
  /// refreshes wait for the next check.
  void setPlaying(bool playing) => _playing += playing ? 1 : -1;

  /// Refreshes every account whose catalog is older than the chosen interval.
  Future<void> syncStale() async {
    if (_playing > 0) return;
    final hours = int.tryParse(await db.setting(intervalKey) ?? '') ?? defaultIntervalHours;
    if (hours <= 0) return;
    final now = DateTime.now();
    for (final a in await db.allAccounts()) {
      // A list opened from a file only changes when the user does so.
      if (await accounts.isLocalFile(a)) continue;
      final last = a.lastSyncAt;
      if (last == null || now.difference(last) >= Duration(hours: hours)) {
        unawaited(sync(a.id));
      }
    }
  }

  /// Checks hourly while the app runs; never blocks start-up (SYN-03).
  void startAutoSync() {
    _timer?.cancel();
    unawaited(syncStale());
    _timer = Timer.periodic(const Duration(hours: 1), (_) => unawaited(syncStale()));
  }

  void dispose() {
    _timer?.cancel();
    _controller.close();
  }
}
