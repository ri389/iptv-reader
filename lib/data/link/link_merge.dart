import 'dart:convert';

import 'package:crypto/crypto.dart';

typedef Json = Map<String, dynamic>;

/// Usage tables that are synced: favorites, progress and hidden categories.
const usageTables = ['favorites', 'progress', 'hidden'];

/// Everything one device shares. Usage records are keyed by
/// `profile|account fingerprint|kind|content key`.
class LinkSnapshot {
  LinkSnapshot({required this.profiles, required this.accounts, required this.usage});

  /// `{id, name, avatar, isKid}`, ids being local to the device.
  final List<Json> profiles;

  /// By fingerprint, credentials included: only ever sent encrypted.
  final Map<String, Json> accounts;
  final Map<String, Map<String, Json>> usage;

  bool get hasUsage => usage.values.any((t) => t.isNotEmpty);

  Json toJson() => {'profiles': profiles, 'accounts': accounts, 'usage': usage};

  factory LinkSnapshot.fromJson(Json j) => LinkSnapshot(
        profiles: (j['profiles'] as List).cast<Json>(),
        accounts: (j['accounts'] as Json).cast<String, Json>(),
        usage: {for (final t in usageTables) t: ((j['usage'] as Json)[t] as Json? ?? {}).cast<String, Json>()},
      );
}

/// What one device must change to match the merged state.
class LinkChanges {
  LinkChanges();

  /// `{ref, name, avatar, isKid}`; [ref] stands for the id until it exists.
  List<Json> addProfiles = [];
  List<Json> editProfiles = [];
  List<Json> addAccounts = [];
  Map<String, Map<String, Json>> put = {for (final t in usageTables) t: {}};

  /// Keys to remove, with the timestamp of the version being removed.
  Map<String, Map<String, int>> remove = {for (final t in usageTables) t: {}};

  bool get isEmpty =>
      addProfiles.isEmpty &&
      editProfiles.isEmpty &&
      addAccounts.isEmpty &&
      put.values.every((t) => t.isEmpty) &&
      remove.values.every((t) => t.isEmpty);

  Json toJson() => {
        'addProfiles': addProfiles,
        'editProfiles': editProfiles,
        'addAccounts': addAccounts,
        'put': put,
        'remove': remove,
      };

  factory LinkChanges.fromJson(Json j) => LinkChanges()
    ..addProfiles = (j['addProfiles'] as List).cast<Json>()
    ..editProfiles = (j['editProfiles'] as List).cast<Json>()
    ..addAccounts = (j['addAccounts'] as List).cast<Json>()
    ..put = {for (final t in usageTables) t: ((j['put'] as Json)[t] as Json? ?? {}).cast<String, Json>()}
    ..remove = {for (final t in usageTables) t: ((j['remove'] as Json)[t] as Json? ?? {}).cast<String, int>()};
}

/// State both devices agreed on last time. Comparing against it tells a
/// deletion on one side from an addition on the other.
class LinkBase {
  LinkBase({this.pairs = const [], this.accounts = const {}, Map<String, Map<String, String>>? usage})
      : usage = usage ?? {for (final t in usageTables) t: {}};

  /// `{local, remote, look}`: which profiles are the same person.
  final List<Json> pairs;
  final Set<String> accounts;

  /// Record hashes, keyed like the local snapshot.
  final Map<String, Map<String, String>> usage;

  String encode() => jsonEncode({'pairs': pairs, 'accounts': accounts.toList(), 'usage': usage});

  factory LinkBase.decode(String? raw) {
    if (raw == null) return LinkBase();
    final j = jsonDecode(raw) as Json;
    return LinkBase(
      pairs: (j['pairs'] as List).cast<Json>(),
      accounts: (j['accounts'] as List).cast<String>().toSet(),
      usage: {for (final t in usageTables) t: ((j['usage'] as Json)[t] as Json? ?? {}).cast<String, String>()},
    );
  }
}

class LinkPlan {
  LinkPlan._(this.local, this.remote, this._pairs, this._accounts, this._usage);

  final LinkChanges local;
  final LinkChanges remote;
  final List<Json> _pairs;
  final Set<String> _accounts;
  final Map<String, Map<String, String>> _usage;

  /// The agreed state once both sides applied their changes and told which
  /// ids the new profiles received.
  LinkBase baseWith({required Map<String, int> localIds, required Map<String, int> remoteIds}) {
    int resolve(Object v, Map<String, int> ids) => v is int ? v : ids[v]!;
    return LinkBase(
      pairs: [
        for (final p in _pairs)
          {...p, 'local': resolve(p['local'] as Object, localIds), 'remote': resolve(p['remote'] as Object, remoteIds)},
      ],
      accounts: _accounts,
      usage: {
        for (final MapEntry(key: table, value: rows) in _usage.entries)
          table: {
            for (final MapEntry(:key, :value) in rows.entries)
              _withProfile(key, (p) => '${localIds[p] ?? p}'): value,
          },
      },
    );
  }
}

String _look(Json profile) => jsonEncode([profile['name'], profile['avatar']]);
String _hash(Json record) => sha256.convert(utf8.encode(jsonEncode(record))).toString().substring(0, 16);
String _profileOf(String key) => key.substring(0, key.indexOf('|'));
String _accountOf(String key) => key.split('|')[1];
String _withProfile(String key, String Function(String) map) {
  final i = key.indexOf('|');
  return '${map(key.substring(0, i))}${key.substring(i)}';
}

/// Three-way merge of two devices. Nothing is lost when both sides added
/// things; on a true conflict the most recent record wins.
LinkPlan planLink(LinkSnapshot local, LinkSnapshot remote, LinkBase base) {
  final toLocal = LinkChanges();
  final toRemote = LinkChanges();

  // ---- profiles ----
  final localById = {for (final p in local.profiles) p['id'] as int: p};
  final remoteById = {for (final p in remote.profiles) p['id'] as int: p};
  final pairs = <Json>[];
  // Local profile (id, or reference of one about to exist) to remote one.
  final alive = <String, String>{};

  void pair(Object l, Object r, String look) {
    pairs.add({'local': l, 'remote': r, 'look': look});
    alive['$l'] = '$r';
  }

  for (final p in base.pairs) {
    final l = localById.remove(p['local']);
    final r = remoteById.remove(p['remote']);
    if (l == null || r == null) {
      // Deleted on one side: kept on the other, no longer synced.
      pairs.add(p);
      continue;
    }
    var look = _look(l);
    if (look != _look(r)) {
      if (look == p['look']) {
        look = _look(r);
        toLocal.editProfiles.add({'id': l['id'], 'name': r['name'], 'avatar': r['avatar']});
      } else {
        toRemote.editProfiles.add({'id': r['id'], 'name': l['name'], 'avatar': l['avatar']});
      }
    }
    pair(l['id'] as int, r['id'] as int, look);
  }

  void adopt(Json l, Json r, {required bool keepLocal}) {
    final from = keepLocal ? l : r;
    final into = keepLocal ? r : l;
    if (_look(from) != _look(into)) {
      (keepLocal ? toRemote : toLocal)
          .editProfiles
          .add({'id': into['id'], 'name': from['name'], 'avatar': from['avatar']});
    }
    localById.remove(l['id']);
    remoteById.remove(r['id']);
    pair(l['id'] as int, r['id'] as int, _look(from));
  }

  if (base.pairs.isEmpty) {
    // A brand new device only has the default profile: it takes the other's.
    if (remote.profiles.length == 1 && !remote.hasUsage) {
      adopt(local.profiles.first, remote.profiles.first, keepLocal: true);
    } else if (local.profiles.length == 1 && !local.hasUsage) {
      adopt(local.profiles.first, remote.profiles.first, keepLocal: false);
    }
  }
  String nameOf(Json p) => (p['name'] as String).trim().toLowerCase();
  for (final l in localById.values.toList()) {
    final r = remoteById.values.where((r) => nameOf(r) == nameOf(l)).firstOrNull;
    if (r != null) adopt(l, r, keepLocal: true);
  }
  Json added(Json p, String ref) => {'ref': ref, 'name': p['name'], 'avatar': p['avatar'], 'isKid': p['isKid']};
  for (final l in localById.values) {
    toRemote.addProfiles.add(added(l, 'new${l['id']}'));
    pair(l['id'] as int, 'new${l['id']}', _look(l));
  }
  for (final r in remoteById.values) {
    toLocal.addProfiles.add(added(r, 'new${r['id']}'));
    pair('new${r['id']}', r['id'] as int, _look(r));
  }

  // ---- accounts ----
  final shared = <String>{};
  for (final f in {...local.accounts.keys, ...remote.accounts.keys}) {
    final l = local.accounts[f];
    final r = remote.accounts[f];
    if (l == null || r == null) {
      // Known to both before, so it was removed on purpose here or there.
      if (base.accounts.contains(f)) continue;
      if (l == null) {
        toLocal.addAccounts.add(r!);
      } else {
        toRemote.addAccounts.add(l);
      }
    }
    shared.add(f);
  }

  // ---- usage ----
  final toLocalProfile = {for (final MapEntry(:key, :value) in alive.entries) value: key};
  final usage = <String, Map<String, String>>{};
  for (final table in usageTables) {
    bool synced(String key) => alive.containsKey(_profileOf(key)) && shared.contains(_accountOf(key));
    final a = {
      for (final e in local.usage[table]!.entries)
        if (synced(e.key)) e.key: e.value,
    };
    final b = <String, Json>{};
    for (final e in remote.usage[table]!.entries) {
      final p = toLocalProfile[_profileOf(e.key)];
      if (p == null) continue;
      final key = _withProfile(e.key, (_) => p);
      if (synced(key)) b[key] = e.value;
    }
    String remoteKey(String key) => _withProfile(key, (p) => alive[p]!);

    final agreed = usage[table] = {};
    for (final key in {...a.keys, ...b.keys}) {
      final ra = a[key];
      final rb = b[key];
      final ha = ra == null ? null : _hash(ra);
      final hb = rb == null ? null : _hash(rb);
      final before = base.usage[table]![key];
      final bool localWins;
      if (ha == hb) {
        agreed[key] = ha!;
        continue;
      } else if (ha == before) {
        localWins = false;
      } else if (hb == before) {
        localWins = true;
      } else if (ra == null || rb == null) {
        localWins = ra != null; // Removed here, updated there: keep the update.
      } else {
        localWins = _time(ra) >= _time(rb);
      }
      final winner = localWins ? ra : rb;
      final changes = localWins ? toRemote : toLocal;
      final target = localWins ? remoteKey(key) : key;
      if (winner == null) {
        changes.remove[table]![target] = _time((localWins ? rb : ra)!);
      } else {
        changes.put[table]![target] = winner;
        agreed[key] = _hash(winner);
      }
    }
  }

  // An account gone from both sides is forgotten, so adding it again syncs.
  final known = base.accounts.where((f) => local.accounts.containsKey(f) || remote.accounts.containsKey(f));
  return LinkPlan._(toLocal, toRemote, pairs, {...known, ...shared}, usage);
}

int _time(Json record) => record['t'] as int? ?? 0;
