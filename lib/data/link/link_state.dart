import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';

import '../accounts/account_service.dart';
import '../accounts/credentials_store.dart';
import '../db/database.dart';
import '../kinds.dart';
import '../profiles/profile_service.dart';
import 'link_merge.dart';

/// Reads and writes the part of the database shared between linked devices.
class LinkState {
  LinkState(this.db, this.accounts, {this.onAccountAdded});

  final AppDatabase db;
  final AccountService accounts;

  /// Called for each account received, to download its catalog.
  final void Function(int accountId)? onAccountAdded;

  /// Same account on two devices, same fingerprint. The password is left out
  /// so that changing it does not create a second account.
  static String? fingerprint(AccountRow a, AccountCredentials? c) {
    final id = a.kind == AccountKind.xtream.index
        ? (c?.username == null ? null : 'x|${a.server}|${c!.username}')
        : (c?.m3uUrl?.startsWith('http') ?? false ? 'm|${c!.m3uUrl}' : null);
    // A playlist read from a file has no address to share.
    return id == null ? null : sha256.convert(utf8.encode(id)).toString().substring(0, 32);
  }

  Future<Map<String, (AccountRow, AccountCredentials)>> _accounts() async {
    final out = <String, (AccountRow, AccountCredentials)>{};
    for (final a in await db.allAccounts()) {
      final c = await accounts.credentials(a);
      final f = fingerprint(a, c);
      if (f != null) out.putIfAbsent(f, () => (a, c!));
    }
    return out;
  }

  Future<LinkSnapshot> read() async {
    final byPrint = await _accounts();
    final printOf = {for (final MapEntry(:key, :value) in byPrint.entries) value.$1.id: key};
    String? key(int profile, int account, int kind, String stable) {
      final f = printOf[account];
      return f == null ? null : '$profile|$f|$kind|$stable';
    }

    final profiles = await (db.select(db.profiles)..orderBy([(p) => OrderingTerm.asc(p.id)])).get();
    final favorites = await (db.select(db.favorites)..orderBy([(f) => OrderingTerm.asc(f.sortOrder)])).get();
    final progress = await db.select(db.watchProgress).get();
    final hidden = await (db.select(db.categoryPrefs)..where((p) => p.hidden.equals(true))).get();
    return LinkSnapshot(
      profiles: [
        for (final p in profiles) {'id': p.id, 'name': p.name, 'avatar': p.avatar, 'isKid': p.isKid},
      ],
      accounts: {
        for (final MapEntry(key: f, value: (a, c)) in byPrint.entries)
          f: {
            'name': a.name,
            'kind': a.kind,
            'server': a.server,
            'userAgent': a.userAgent,
            'epgUrl': a.epgUrl,
            'credentials': c.toJson(),
          },
      },
      usage: {
        'favorites': {
          for (final f in favorites)
            ?key(f.profileId, f.accountId, f.kind, f.stableKey): {'t': f.addedAt.millisecondsSinceEpoch},
        },
        'progress': {
          for (final p in progress)
            ?key(p.profileId, p.accountId, p.kind, p.stableKey): {
              't': p.updatedAt.millisecondsSinceEpoch,
              'title': p.title,
              'image': p.image,
              'series': p.seriesKey,
              'season': p.season,
              'episode': p.episode,
              'extension': p.extension,
              'position': p.positionMs,
              'duration': p.durationMs,
              'watched': p.watched,
            },
        },
        'hidden': {
          for (final h in hidden) ?key(h.profileId, h.accountId, h.kind, h.categoryKey): <String, dynamic>{},
        },
      },
    );
  }

  /// Applies [changes] in one transaction and returns the ids given to the
  /// new profiles. Applying the same changes twice is harmless.
  Future<Map<String, int>> apply(LinkChanges changes) async {
    // Credentials go to the system keystore, outside the transaction.
    final known = await _accounts();
    final added = <int>[];
    for (final a in changes.addAccounts) {
      final credentials = AccountCredentials.fromJson(a['credentials'] as Json);
      final kind = AccountKind.values[a['kind'] as int];
      final id = await accounts.importAccount(
        name: a['name'] as String,
        kind: kind,
        credentials: credentials,
        server: a['server'] as String?,
        userAgent: a['userAgent'] as String?,
        epgUrl: a['epgUrl'] as String?,
      );
      final row = (await db.accountById(id))!;
      final f = fingerprint(row, credentials);
      if (f == null || known.containsKey(f)) {
        await accounts.delete(row);
        continue;
      }
      known[f] = (row, credentials);
      added.add(id);
    }

    final ids = <String, int>{};
    await db.transaction(() async {
      for (final p in changes.addProfiles) {
        ids[p['ref'] as String] = await db.into(db.profiles).insert(ProfilesCompanion.insert(
              name: p['name'] as String,
              avatar: Value((p['avatar'] as int) % ProfileService.avatarCount),
              isKid: Value(p['isKid'] as bool),
            ));
      }
      for (final p in changes.editProfiles) {
        await (db.update(db.profiles)..where((t) => t.id.equals(p['id'] as int))).write(ProfilesCompanion(
          name: Value(p['name'] as String),
          avatar: Value((p['avatar'] as int) % ProfileService.avatarCount),
        ));
      }
      for (final table in usageTables) {
        for (final MapEntry(:key, value: time) in changes.remove[table]!.entries) {
          final k = _resolve(key, ids, known);
          if (k != null) await _remove(table, k, time);
        }
        for (final MapEntry(:key, value: record) in changes.put[table]!.entries) {
          final k = _resolve(key, ids, known);
          if (k != null) await _put(table, k, record);
        }
      }
    });
    added.forEach(onAccountAdded ?? (_) {});
    return ids;
  }

  _Key? _resolve(String key, Map<String, int> ids, Map<String, (AccountRow, AccountCredentials)> known) {
    final parts = key.split('|');
    if (parts.length < 4) return null;
    final profile = ids[parts[0]] ?? int.tryParse(parts[0]);
    final account = known[parts[1]]?.$1.id;
    final kind = int.tryParse(parts[2]);
    if (profile == null || account == null || kind == null || kind < 0 || kind >= ContentKind.values.length) {
      return null;
    }
    return (profile: profile, account: account, kind: ContentKind.values[kind], key: parts.sublist(3).join('|'));
  }

  Future<void> _remove(String table, _Key k, int time) async {
    // A record touched again since the plan was made stays.
    final limit = DateTime.fromMillisecondsSinceEpoch(time);
    switch (table) {
      case 'favorites':
        await (db.delete(db.favorites)
              ..where((t) =>
                  t.profileId.equals(k.profile) &
                  t.accountId.equals(k.account) &
                  t.kind.equals(k.kind.index) &
                  t.stableKey.equals(k.key) &
                  t.addedAt.isSmallerOrEqualValue(limit)))
            .go();
      case 'progress':
        await (db.delete(db.watchProgress)
              ..where((t) =>
                  t.profileId.equals(k.profile) &
                  t.accountId.equals(k.account) &
                  t.kind.equals(k.kind.index) &
                  t.stableKey.equals(k.key) &
                  t.updatedAt.isSmallerOrEqualValue(limit)))
            .go();
      case 'hidden':
        await db.setCategoryPref(
            profileId: k.profile, accountId: k.account, kind: k.kind, categoryKey: k.key, hidden: false);
    }
  }

  Future<void> _put(String table, _Key k, Json r) async {
    switch (table) {
      case 'favorites':
        final max = db.favorites.sortOrder.max();
        final last = await (db.selectOnly(db.favorites)
              ..addColumns([max])
              ..where(db.favorites.profileId.equals(k.profile) & db.favorites.accountId.equals(k.account)))
            .map((row) => row.read(max))
            .getSingle();
        final addedAt = DateTime.fromMillisecondsSinceEpoch(r['t'] as int);
        await db.into(db.favorites).insert(
              FavoritesCompanion.insert(
                profileId: k.profile,
                accountId: k.account,
                kind: k.kind.index,
                stableKey: k.key,
                sortOrder: Value((last ?? -1) + 1),
                addedAt: Value(addedAt),
              ),
              // Already a favorite here: its place in the list does not move.
              onConflict: DoUpdate((_) => FavoritesCompanion(addedAt: Value(addedAt))),
            );
      case 'progress':
        final updatedAt = DateTime.fromMillisecondsSinceEpoch(r['t'] as int);
        final current = await db.progressFor(k.profile, k.account, k.kind, k.key);
        if (current != null && current.updatedAt.isAfter(updatedAt)) return;
        await db.saveProgress(WatchProgressCompanion.insert(
          profileId: k.profile,
          accountId: k.account,
          kind: k.kind.index,
          stableKey: k.key,
          title: r['title'] as String,
          image: Value(r['image'] as String?),
          seriesKey: Value(r['series'] as String?),
          season: Value(r['season'] as int?),
          episode: Value(r['episode'] as int?),
          extension: Value(r['extension'] as String?),
          positionMs: Value(r['position'] as int),
          durationMs: Value(r['duration'] as int),
          watched: Value(r['watched'] as bool),
          updatedAt: updatedAt,
        ));
      case 'hidden':
        await db.setCategoryPref(
            profileId: k.profile, accountId: k.account, kind: k.kind, categoryKey: k.key, hidden: true);
    }
  }
}

typedef _Key = ({int profile, int account, ContentKind kind, String key});
