import 'package:drift/drift.dart';

// ---------------------------------------------------------------------------
// Usage family: must never be lost (section 7). Survives every refresh.
// ---------------------------------------------------------------------------

@DataClassName('AccountRow')
class Accounts extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();

  /// 0 = Xtream Codes, 1 = M3U.
  IntColumn get kind => integer()();

  /// Xtream server address (no credentials). Null for M3U.
  TextColumn get server => text().nullable()();

  /// Key of the encrypted credentials in secure storage (SEC-01).
  TextColumn get credentialsRef => text()();
  TextColumn get userAgent => text().nullable()();
  TextColumn get epgUrl => text().nullable()();
  DateTimeColumn get expiresAt => dateTime().nullable()();
  IntColumn get maxConnections => integer().nullable()();
  IntColumn get activeConnections => integer().nullable()();
  TextColumn get status => text().nullable()();
  DateTimeColumn get lastSyncAt => dateTime().nullable()();
  TextColumn get lastSyncError => text().nullable()();
  IntColumn get lastSkipped => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

@DataClassName('ProfileRow')
class Profiles extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  IntColumn get avatar => integer().withDefault(const Constant(0))();
  BoolColumn get isKid => boolean().withDefault(const Constant(false))();
  TextColumn get audioLanguage => text().nullable()();
  TextColumn get subtitleLanguage => text().nullable()();
}

@DataClassName('FavoriteRow')
class Favorites extends Table {
  IntColumn get profileId => integer()();
  IntColumn get accountId => integer()();

  /// ContentKind index: 0 live, 1 movie, 2 series.
  IntColumn get kind => integer()();
  TextColumn get stableKey => text()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  DateTimeColumn get addedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {profileId, accountId, kind, stableKey};
}

/// Resume points, watched marks and recently watched channels.
@DataClassName('ProgressRow')
class WatchProgress extends Table {
  IntColumn get profileId => integer()();
  IntColumn get accountId => integer()();

  /// 0 live channel, 1 movie, 3 episode.
  IntColumn get kind => integer()();
  TextColumn get stableKey => text()();
  TextColumn get title => text()();
  TextColumn get image => text().nullable()();

  /// For episodes: the series they belong to, season and number.
  TextColumn get seriesKey => text().nullable()();
  IntColumn get season => integer().nullable()();
  IntColumn get episode => integer().nullable()();
  TextColumn get extension => text().nullable()();
  IntColumn get positionMs => integer().withDefault(const Constant(0))();
  IntColumn get durationMs => integer().withDefault(const Constant(0))();
  BoolColumn get watched => boolean().withDefault(const Constant(false))();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {profileId, accountId, kind, stableKey};
}

/// Hidden and locked categories, kept with usage data and reapplied after
/// every refresh (section 7).
@DataClassName('CategoryPrefRow')
class CategoryPrefs extends Table {
  IntColumn get profileId => integer()();
  IntColumn get accountId => integer()();
  IntColumn get kind => integer()();
  TextColumn get categoryKey => text()();
  BoolColumn get hidden => boolean().withDefault(const Constant(false))();
  BoolColumn get locked => boolean().nullable()();

  @override
  Set<Column> get primaryKey => {profileId, accountId, kind, categoryKey};
}

/// Channels hidden one by one (DIR-08), all qualities together.
@DataClassName('HiddenChannelRow')
class HiddenChannels extends Table {
  IntColumn get profileId => integer()();
  IntColumn get accountId => integer()();
  TextColumn get variantKey => text()();
  TextColumn get name => text()();

  @override
  Set<Column> get primaryKey => {profileId, accountId, variantKey};
}

/// Programmes to be reminded of (EPG-08).
@DataClassName('ReminderRow')
class Reminders extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get profileId => integer()();
  IntColumn get accountId => integer()();
  TextColumn get channelKey => text()();
  TextColumn get channelName => text()();
  TextColumn get title => text()();
  DateTimeColumn get startAt => dateTime()();
  DateTimeColumn get endAt => dateTime()();

  @override
  List<Set<Column>> get uniqueKeys => [
        {profileId, accountId, channelKey, startAt},
      ];
}

/// Films and episodes kept on the device (TEL-01..03). Enough is copied here
/// to play them even once the provider has removed them.
@DataClassName('DownloadRow')
class Downloads extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get accountId => integer()();

  /// ContentKind index: 1 movie, 3 episode.
  IntColumn get kind => integer()();
  TextColumn get stableKey => text()();
  TextColumn get title => text()();
  TextColumn get image => text().nullable()();

  /// Category of the film or of the series, for parental control (PAR-03).
  TextColumn get categoryId => text()();
  TextColumn get seriesKey => text().nullable()();
  TextColumn get seriesTitle => text().nullable()();
  IntColumn get season => integer().nullable()();
  IntColumn get episode => integer().nullable()();
  TextColumn get extension => text().nullable()();

  /// DownloadStatus index.
  IntColumn get status => integer().withDefault(const Constant(0))();

  /// DownloadError name, when it failed.
  TextColumn get error => text().nullable()();
  TextColumn get fileName => text()();
  IntColumn get receivedBytes => integer().withDefault(const Constant(0))();
  IntColumn get totalBytes => integer().nullable()();
  DateTimeColumn get addedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  List<Set<Column>> get uniqueKeys => [
        {accountId, kind, stableKey},
      ];
}

@DataClassName('SettingRow')
class Settings extends Table {
  /// 0 for settings shared by every profile.
  IntColumn get profileId => integer()();
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {profileId, key};
}

// ---------------------------------------------------------------------------
// Catalog family: can be wiped and rebuilt from the source at any time.
// ---------------------------------------------------------------------------

@DataClassName('CategoryRow')
@TableIndex(name: 'idx_categories_account', columns: {#accountId, #kind})
class Categories extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get accountId => integer()();
  IntColumn get kind => integer()();
  TextColumn get externalId => text()();
  TextColumn get name => text()();
  IntColumn get sortOrder => integer()();
  BoolColumn get adult => boolean().withDefault(const Constant(false))();

  @override
  List<Set<Column>> get uniqueKeys => [
        {accountId, kind, externalId},
      ];
}

@DataClassName('ChannelRow')
@TableIndex(name: 'idx_channels_category', columns: {#accountId, #categoryId})
@TableIndex(name: 'idx_channels_variant', columns: {#accountId, #variantKey})
class Channels extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get accountId => integer()();
  TextColumn get externalId => text()();
  TextColumn get name => text()();
  TextColumn get searchName => text()();
  TextColumn get variantKey => text()();
  IntColumn get qualityRank => integer().withDefault(const Constant(0))();
  IntColumn get number => integer().nullable()();
  TextColumn get logo => text().nullable()();
  TextColumn get categoryId => text()();
  TextColumn get epgId => text().nullable()();
  IntColumn get archiveDays => integer().withDefault(const Constant(0))();
  IntColumn get sortOrder => integer()();
  TextColumn get streamUrl => text().nullable()();
}

@DataClassName('MovieRow')
@TableIndex(name: 'idx_movies_category', columns: {#accountId, #categoryId})
@TableIndex(name: 'idx_movies_added', columns: {#accountId, #addedAt})
class Movies extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get accountId => integer()();
  TextColumn get externalId => text()();
  TextColumn get title => text()();
  TextColumn get searchName => text()();
  TextColumn get categoryId => text()();
  TextColumn get poster => text().nullable()();
  IntColumn get year => integer().nullable()();
  RealColumn get rating => real().nullable()();
  IntColumn get durationSeconds => integer().nullable()();
  TextColumn get plot => text().nullable()();
  TextColumn get extension => text().nullable()();
  DateTimeColumn get addedAt => dateTime().nullable()();
  IntColumn get sortOrder => integer()();
  TextColumn get streamUrl => text().nullable()();
}

@DataClassName('SeriesRow')
@TableIndex(name: 'idx_series_category', columns: {#accountId, #categoryId})
class SeriesItems extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get accountId => integer()();
  TextColumn get externalId => text()();
  TextColumn get title => text()();
  TextColumn get searchName => text()();
  TextColumn get categoryId => text()();
  TextColumn get poster => text().nullable()();
  TextColumn get plot => text().nullable()();
  TextColumn get genre => text().nullable()();
  IntColumn get year => integer().nullable()();
  RealColumn get rating => real().nullable()();
  DateTimeColumn get addedAt => dateTime().nullable()();
  IntColumn get sortOrder => integer()();
}

/// Episodes of M3U series only; Xtream episodes are fetched on demand.
@DataClassName('EpisodeRow')
@TableIndex(name: 'idx_episodes_series', columns: {#accountId, #seriesId})
class Episodes extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get accountId => integer()();
  TextColumn get seriesId => text()();
  TextColumn get externalId => text()();
  IntColumn get season => integer()();
  IntColumn get number => integer()();
  TextColumn get title => text()();
  TextColumn get extension => text().nullable()();
  TextColumn get image => text().nullable()();
  TextColumn get streamUrl => text().nullable()();
}
