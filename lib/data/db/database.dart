import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../kinds.dart';
import 'tables.dart';

export 'tables.dart';

part 'database.g.dart';

const defaultProfileId = 1;

@DriftDatabase(tables: [
  Accounts,
  Profiles,
  Favorites,
  WatchProgress,
  CategoryPrefs,
  Settings,
  HiddenChannels,
  Reminders,
  Downloads,
  Categories,
  Channels,
  Movies,
  SeriesItems,
  Episodes,
])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  /// The on-device database, opened in a background isolate.
  factory AppDatabase.open() => AppDatabase(driftDatabase(name: 'opliplayer'));

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await into(profiles).insert(ProfilesCompanion.insert(name: 'Profil 1'));
        },
        // FIA-06: future schema versions add steps here; usage tables are
        // never dropped, catalog tables may be rebuilt.
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await m.createTable(hiddenChannels);
            await m.createTable(reminders);
            await m.createTable(downloads);
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = OFF');
          await customStatement('PRAGMA journal_mode = WAL');
        },
      );

  // ---- accounts -------------------------------------------------------------

  Stream<List<AccountRow>> watchAccounts() =>
      (select(accounts)..orderBy([(a) => OrderingTerm.asc(a.createdAt)])).watch();

  Future<List<AccountRow>> allAccounts() => select(accounts).get();

  Future<AccountRow?> accountById(int id) => (select(accounts)..where((a) => a.id.equals(id))).getSingleOrNull();

  Future<int> insertAccount(AccountsCompanion row) => into(accounts).insert(row);

  Future<void> updateAccount(int id, AccountsCompanion row) =>
      (update(accounts)..where((a) => a.id.equals(id))).write(row);

  /// Deletes an account and its catalog (CPT-06). Usage rows go too, since
  /// they only make sense with the account's content.
  Future<void> deleteAccount(int id) => transaction(() async {
        await clearCatalog(id);
        await (delete(favorites)..where((t) => t.accountId.equals(id))).go();
        await (delete(watchProgress)..where((t) => t.accountId.equals(id))).go();
        await (delete(categoryPrefs)..where((t) => t.accountId.equals(id))).go();
        await (delete(hiddenChannels)..where((t) => t.accountId.equals(id))).go();
        await (delete(reminders)..where((t) => t.accountId.equals(id))).go();
        await (delete(downloads)..where((t) => t.accountId.equals(id))).go();
        await (delete(accounts)..where((a) => a.id.equals(id))).go();
      });

  Future<void> clearCatalog(int accountId) async {
    await (delete(categories)..where((t) => t.accountId.equals(accountId))).go();
    await (delete(channels)..where((t) => t.accountId.equals(accountId))).go();
    await (delete(movies)..where((t) => t.accountId.equals(accountId))).go();
    await (delete(seriesItems)..where((t) => t.accountId.equals(accountId))).go();
    await (delete(episodes)..where((t) => t.accountId.equals(accountId))).go();
  }

  Future<int> catalogSize(int accountId) async {
    Future<int> count(TableInfo table, Expression<int> accountCol) async {
      final c = countAll(filter: accountCol.equalsExp(Variable(accountId)));
      final q = selectOnly(table)..addColumns([c]);
      return (await q.getSingle()).read(c) ?? 0;
    }

    return await count(channels, channels.accountId) +
        await count(movies, movies.accountId) +
        await count(seriesItems, seriesItems.accountId);
  }

  // ---- settings ---------------------------------------------------------------

  Future<String?> setting(String key, {int profileId = 0}) async {
    final row = await (select(settings)..where((s) => s.profileId.equals(profileId) & s.key.equals(key)))
        .getSingleOrNull();
    return row?.value;
  }

  Stream<String?> watchSetting(String key, {int profileId = 0}) =>
      (select(settings)..where((s) => s.profileId.equals(profileId) & s.key.equals(key)))
          .watchSingleOrNull()
          .map((r) => r?.value);

  Future<void> setSetting(String key, String? value, {int profileId = 0}) async {
    if (value == null) {
      await (delete(settings)..where((s) => s.profileId.equals(profileId) & s.key.equals(key))).go();
    } else {
      await into(settings).insertOnConflictUpdate(
        SettingsCompanion.insert(profileId: profileId, key: key, value: value),
      );
    }
  }

  // ---- hidden channels (DIR-08) ---------------------------------------------------

  Stream<List<HiddenChannelRow>> watchHiddenChannels(int profileId) => (select(hiddenChannels)
        ..where((h) => h.profileId.equals(profileId))
        ..orderBy([(h) => OrderingTerm.asc(h.name)]))
      .watch();

  Future<void> hideChannel(int profileId, ChannelRow c) =>
      into(hiddenChannels).insertOnConflictUpdate(HiddenChannelsCompanion.insert(
        profileId: profileId,
        accountId: c.accountId,
        variantKey: c.variantKey,
        name: c.name,
      ));

  Future<void> showChannel(HiddenChannelRow h) => delete(hiddenChannels).delete(h);

  // ---- reminders (EPG-08) -----------------------------------------------------------

  Stream<List<ReminderRow>> watchReminders() =>
      (select(reminders)..orderBy([(r) => OrderingTerm.asc(r.startAt)])).watch();

  Future<ReminderRow> insertReminder(RemindersCompanion row) => into(reminders).insertReturning(row);

  Future<void> deleteReminder(int id) => (delete(reminders)..where((r) => r.id.equals(id))).go();

  // ---- downloads (TEL-01..03) ---------------------------------------------------------

  Stream<List<DownloadRow>> watchDownloads() =>
      (select(downloads)..orderBy([(d) => OrderingTerm.asc(d.addedAt), (d) => OrderingTerm.asc(d.id)])).watch();

  Future<List<DownloadRow>> allDownloads() =>
      (select(downloads)..orderBy([(d) => OrderingTerm.asc(d.addedAt), (d) => OrderingTerm.asc(d.id)])).get();

  Future<DownloadRow?> downloadOf(int accountId, ContentKind kind, String key) => (select(downloads)
        ..where((d) => d.accountId.equals(accountId) & d.kind.equals(kind.index) & d.stableKey.equals(key)))
      .getSingleOrNull();

  Future<void> updateDownload(int id, DownloadsCompanion row) =>
      (update(downloads)..where((d) => d.id.equals(id))).write(row);

  // ---- categories and parental prefs -------------------------------------------

  Stream<List<CategoryPrefRow>> watchCategoryPrefs(int profileId) =>
      (select(categoryPrefs)..where((p) => p.profileId.equals(profileId))).watch();

  Future<List<CategoryPrefRow>> categoryPrefsFor(int profileId) =>
      (select(categoryPrefs)..where((p) => p.profileId.equals(profileId))).get();

  Future<void> setCategoryPref({
    required int profileId,
    required int accountId,
    required ContentKind kind,
    required String categoryKey,
    bool? hidden,
    bool? locked,
  }) async {
    final existing = await (select(categoryPrefs)
          ..where((p) =>
              p.profileId.equals(profileId) &
              p.accountId.equals(accountId) &
              p.kind.equals(kind.index) &
              p.categoryKey.equals(categoryKey)))
        .getSingleOrNull();
    await into(categoryPrefs).insertOnConflictUpdate(CategoryPrefsCompanion.insert(
      profileId: profileId,
      accountId: accountId,
      kind: kind.index,
      categoryKey: categoryKey,
      hidden: Value(hidden ?? existing?.hidden ?? false),
      locked: Value(locked ?? existing?.locked),
    ));
  }

  Stream<List<CategoryRow>> watchCategories(int accountId, ContentKind kind) => (select(categories)
        ..where((c) => c.accountId.equals(accountId) & c.kind.equals(kind.index))
        ..orderBy([(c) => OrderingTerm.asc(c.sortOrder)]))
      .watch();

  Future<List<CategoryRow>> categoriesFor(int accountId, ContentKind kind) => (select(categories)
        ..where((c) => c.accountId.equals(accountId) & c.kind.equals(kind.index))
        ..orderBy([(c) => OrderingTerm.asc(c.sortOrder)]))
      .get();

  /// How many entries each category holds. Channel qualities folded into one
  /// entry on screen count once.
  Future<Map<String, int>> categoryCounts(int accountId, ContentKind kind, {Set<String> hidden = const {}}) async {
    final (TableInfo table, String what) = switch (kind) {
      ContentKind.live => (channels, 'COUNT(DISTINCT variant_key)'),
      ContentKind.movie => (movies, 'COUNT(*)'),
      _ => (seriesItems, 'COUNT(*)'),
    };
    final shown = hidden.isEmpty || kind != ContentKind.live
        ? ''
        : 'AND variant_key NOT IN (${List.filled(hidden.length, '?').join(',')})';
    final rows = await customSelect(
      'SELECT category_id AS c, $what AS n FROM ${table.actualTableName} WHERE account_id = ? $shown GROUP BY category_id',
      variables: [Variable(accountId), if (shown.isNotEmpty) for (final h in hidden) Variable(h)],
      readsFrom: {table},
    ).get();
    return {for (final r in rows) r.read<String>('c'): r.read<int>('n')};
  }

  /// Category of each entry of the catalog among [keys]; those the provider
  /// removed are absent.
  Future<Map<String, String>> categoriesOf(int accountId, ContentKind kind, Iterable<String> keys) async {
    if (keys.isEmpty) return const {};
    final TableInfo table = switch (kind) {
      ContentKind.live => channels,
      ContentKind.movie => movies,
      _ => seriesItems,
    };
    final wanted = keys.toSet();
    final rows = await customSelect(
      'SELECT external_id AS k, category_id AS c FROM ${table.actualTableName} '
      'WHERE account_id = ? AND external_id IN (${List.filled(wanted.length, '?').join(',')})',
      variables: [Variable(accountId), for (final k in wanted) Variable(k)],
      readsFrom: {table},
    ).get();
    return {for (final r in rows) r.read<String>('k'): r.read<String>('c')};
  }

  // ---- channels -------------------------------------------------------------------

  Future<List<ChannelRow>> channelsIn(int accountId, String categoryId) => (select(channels)
        ..where((c) => c.accountId.equals(accountId) & c.categoryId.equals(categoryId))
        ..orderBy([(c) => OrderingTerm.asc(c.sortOrder)]))
      .get();

  Stream<List<ChannelRow>> watchChannelsIn(int accountId, String categoryId) => (select(channels)
        ..where((c) => c.accountId.equals(accountId) & c.categoryId.equals(categoryId))
        ..orderBy([(c) => OrderingTerm.asc(c.sortOrder)]))
      .watch();

  Future<ChannelRow?> channelByKey(int accountId, String externalId) => (select(channels)
        ..where((c) => c.accountId.equals(accountId) & c.externalId.equals(externalId))
        ..limit(1))
      .getSingleOrNull();

  /// Every variant of a channel, best quality first (DIR-09, DIR-10).
  Future<List<ChannelRow>> channelVariants(int accountId, String variantKey) => (select(channels)
        ..where((c) => c.accountId.equals(accountId) & c.variantKey.equals(variantKey))
        ..orderBy([(c) => OrderingTerm.desc(c.qualityRank), (c) => OrderingTerm.asc(c.sortOrder)]))
      .get();

  // ---- movies and series ---------------------------------------------------------------

  Future<List<MovieRow>> moviesIn(int accountId, String categoryId, {int limit = 60, int offset = 0}) =>
      (select(movies)
            ..where((m) => m.accountId.equals(accountId) & m.categoryId.equals(categoryId))
            ..orderBy([(m) => OrderingTerm.asc(m.sortOrder)])
            ..limit(limit, offset: offset))
          .get();

  Future<MovieRow?> movieByKey(int accountId, String externalId) => (select(movies)
        ..where((m) => m.accountId.equals(accountId) & m.externalId.equals(externalId))
        ..limit(1))
      .getSingleOrNull();

  Future<List<SeriesRow>> seriesIn(int accountId, String categoryId, {int limit = 60, int offset = 0}) =>
      (select(seriesItems)
            ..where((s) => s.accountId.equals(accountId) & s.categoryId.equals(categoryId))
            ..orderBy([(s) => OrderingTerm.asc(s.sortOrder)])
            ..limit(limit, offset: offset))
          .get();

  Future<SeriesRow?> seriesByKey(int accountId, String externalId) => (select(seriesItems)
        ..where((s) => s.accountId.equals(accountId) & s.externalId.equals(externalId))
        ..limit(1))
      .getSingleOrNull();

  Future<List<EpisodeRow>> episodesOf(int accountId, String seriesId) => (select(episodes)
        ..where((e) => e.accountId.equals(accountId) & e.seriesId.equals(seriesId))
        ..orderBy([(e) => OrderingTerm.asc(e.season), (e) => OrderingTerm.asc(e.number)]))
      .get();

  Future<EpisodeRow?> episodeByKey(int accountId, String externalId) => (select(episodes)
        ..where((e) => e.accountId.equals(accountId) & e.externalId.equals(externalId))
        ..limit(1))
      .getSingleOrNull();

  /// Most recently added films (ACC-04).
  Future<List<MovieRow>> recentMovies(int accountId, {int limit = 20}) => (select(movies)
        ..where((m) => m.accountId.equals(accountId) & m.addedAt.isNotNull())
        ..orderBy([(m) => OrderingTerm.desc(m.addedAt)])
        ..limit(limit))
      .get();

  Future<List<SeriesRow>> recentSeries(int accountId, {int limit = 20}) => (select(seriesItems)
        ..where((s) => s.accountId.equals(accountId) & s.addedAt.isNotNull())
        ..orderBy([(s) => OrderingTerm.desc(s.addedAt)])
        ..limit(limit))
      .get();

  // ---- search (RCH-01, RCH-02) ---------------------------------------------------------

  static Expression<bool> _notIn(Expression<String> column, Set<String> values) =>
      values.isEmpty ? const Constant(true) : column.isNotIn(values);

  static String _likePattern(String normalized) =>
      '%${normalized.replaceAll(r'\', r'\\').replaceAll('%', r'\%').replaceAll('_', r'\_')}%';

  Future<List<ChannelRow>> searchChannels(int accountId, String normalized, Set<String> excludedCategories,
      {int limit = 40}) {
    final q = select(channels)
      ..where((c) =>
          c.accountId.equals(accountId) &
          c.searchName.like(_likePattern(normalized), escapeChar: r'\') &
          _notIn(c.categoryId, excludedCategories))
      ..orderBy([(c) => OrderingTerm.asc(c.sortOrder)])
      ..limit(limit);
    return q.get();
  }

  Future<List<MovieRow>> searchMovies(int accountId, String normalized, Set<String> excludedCategories,
      {int limit = 40}) {
    final q = select(movies)
      ..where((m) =>
          m.accountId.equals(accountId) &
          m.searchName.like(_likePattern(normalized), escapeChar: r'\') &
          _notIn(m.categoryId, excludedCategories))
      ..limit(limit);
    return q.get();
  }

  Future<List<SeriesRow>> searchSeries(int accountId, String normalized, Set<String> excludedCategories,
      {int limit = 40}) {
    final q = select(seriesItems)
      ..where((s) =>
          s.accountId.equals(accountId) &
          s.searchName.like(_likePattern(normalized), escapeChar: r'\') &
          _notIn(s.categoryId, excludedCategories))
      ..limit(limit);
    return q.get();
  }

  // ---- favorites (FAV-01, FAV-02) --------------------------------------------------------

  Stream<List<FavoriteRow>> watchFavorites(int profileId, int accountId) => (select(favorites)
        ..where((f) => f.profileId.equals(profileId) & f.accountId.equals(accountId))
        ..orderBy([(f) => OrderingTerm.asc(f.sortOrder), (f) => OrderingTerm.asc(f.addedAt)]))
      .watch();

  Future<bool> toggleFavorite(int profileId, int accountId, ContentKind kind, String key) async {
    final where = (select(favorites)
      ..where((f) =>
          f.profileId.equals(profileId) &
          f.accountId.equals(accountId) &
          f.kind.equals(kind.index) &
          f.stableKey.equals(key)));
    final existing = await where.getSingleOrNull();
    if (existing != null) {
      await (delete(favorites)
            ..where((f) =>
                f.profileId.equals(profileId) &
                f.accountId.equals(accountId) &
                f.kind.equals(kind.index) &
                f.stableKey.equals(key)))
          .go();
      return false;
    }
    final maxOrder = await (selectOnly(favorites)
          ..addColumns([favorites.sortOrder.max()])
          ..where(favorites.profileId.equals(profileId) & favorites.accountId.equals(accountId)))
        .map((r) => r.read(favorites.sortOrder.max()))
        .getSingle();
    await into(favorites).insert(FavoritesCompanion.insert(
      profileId: profileId,
      accountId: accountId,
      kind: kind.index,
      stableKey: key,
      sortOrder: Value((maxOrder ?? -1) + 1),
    ));
    return true;
  }

  // ---- progress and history (ACC-01, ACC-02, HIS-01, FIA-05) ---------------------------------

  Future<ProgressRow?> progressFor(int profileId, int accountId, ContentKind kind, String key) => (select(watchProgress)
        ..where((p) =>
            p.profileId.equals(profileId) &
            p.accountId.equals(accountId) &
            p.kind.equals(kind.index) &
            p.stableKey.equals(key)))
      .getSingleOrNull();

  Future<void> saveProgress(WatchProgressCompanion row) => into(watchProgress).insertOnConflictUpdate(row);

  Stream<List<ProgressRow>> watchProgressOf(int profileId, int accountId, ContentKind kind) =>
      (select(watchProgress)
            ..where((p) => p.profileId.equals(profileId) & p.accountId.equals(accountId) & p.kind.equals(kind.index)))
          .watch();

  /// Started and not finished films and episodes, most recent first.
  Stream<List<ProgressRow>> watchContinueWatching(int profileId, int accountId, {int limit = 20}) =>
      (select(watchProgress)
            ..where((p) =>
                p.profileId.equals(profileId) &
                p.accountId.equals(accountId) &
                p.kind.isIn([ContentKind.movie.index, ContentKind.episode.index]) &
                p.watched.equals(false) &
                p.positionMs.isBiggerThanValue(0))
            ..orderBy([(p) => OrderingTerm.desc(p.updatedAt)])
            ..limit(limit))
          .watch();

  Stream<List<ProgressRow>> watchRecentChannels(int profileId, int accountId, {int limit = 10}) =>
      (select(watchProgress)
            ..where((p) =>
                p.profileId.equals(profileId) & p.accountId.equals(accountId) & p.kind.equals(ContentKind.live.index))
            ..orderBy([(p) => OrderingTerm.desc(p.updatedAt)])
            ..limit(limit))
          .watch();

  Stream<List<ProgressRow>> watchHistory(int profileId, {int limit = 200}) => (select(watchProgress)
        ..where((p) => p.profileId.equals(profileId))
        ..orderBy([(p) => OrderingTerm.desc(p.updatedAt)])
        ..limit(limit))
      .watch();

  Future<void> deleteProgress(int profileId, int accountId, int kind, String key) => (delete(watchProgress)
        ..where((p) =>
            p.profileId.equals(profileId) &
            p.accountId.equals(accountId) &
            p.kind.equals(kind) &
            p.stableKey.equals(key)))
      .go();

  Future<void> clearHistory(int profileId) =>
      (delete(watchProgress)..where((p) => p.profileId.equals(profileId))).go();
}
