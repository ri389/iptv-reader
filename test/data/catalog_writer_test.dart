import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opliplayer/data/accounts/credentials_store.dart';
import 'package:opliplayer/data/accounts/url_vault.dart';
import 'package:opliplayer/data/db/database.dart';
import 'package:opliplayer/data/sources/models.dart';
import 'package:opliplayer/data/sync/catalog_writer.dart';

SourceCatalog _catalog(List<String> channelNames, {String category = 'News'}) => SourceCatalog(
      categories: [
        SourceCategory(externalId: '1', kind: ContentKind.live, name: category, sortOrder: 0),
        const SourceCategory(externalId: '9', kind: ContentKind.live, name: 'XXX Adults', sortOrder: 1),
      ],
      channels: [
        for (var i = 0; i < channelNames.length; i++)
          SourceChannel(externalId: 'id$i', name: channelNames[i], categoryId: '1', sortOrder: i),
      ],
      movies: const [
        SourceMovie(externalId: 'm1', title: 'Amélie', categoryId: '5', sortOrder: 0),
      ],
    );

void main() {
  late AppDatabase db;
  late int accountId;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    accountId = await db.insertAccount(
      AccountsCompanion.insert(name: 'Test', kind: AccountKind.xtream.index, credentialsRef: 'ref'),
    );
  });

  tearDown(() => db.close());

  test('a default profile exists', () async {
    final profiles = await db.select(db.profiles).get();
    expect(profiles.single.id, defaultProfileId);
  });

  test('first import writes channels, search names and adult flags', () async {
    await CatalogWriter(db, vault: UrlVault(MemoryCredentialsStore()), chunkSize: 2).write(accountId, _catalog(['TF1 HD', 'France 2', 'TF1 SD']));
    final channels = await db.channelsIn(accountId, '1');
    expect(channels.map((c) => c.name), ['TF1 HD', 'France 2', 'TF1 SD']);
    expect(channels.first.searchName, 'tf1 hd');
    final variants = await db.channelVariants(accountId, 'tf1');
    expect(variants.map((c) => c.name), ['TF1 HD', 'TF1 SD']);
    final cats = await db.categoriesFor(accountId, ContentKind.live);
    expect(cats.firstWhere((c) => c.externalId == '9').adult, isTrue);
  });

  test('refresh replaces the catalog and keeps favorites and progress (SYN-06)', () async {
    await CatalogWriter(db, vault: UrlVault(MemoryCredentialsStore())).write(accountId, _catalog(['A', 'B']));
    await db.toggleFavorite(defaultProfileId, accountId, ContentKind.live, 'id0');
    await db.saveProgress(WatchProgressCompanion.insert(
      profileId: defaultProfileId,
      accountId: accountId,
      kind: ContentKind.movie.index,
      stableKey: 'm1',
      title: 'Amélie',
      positionMs: const Value(60000),
      updatedAt: DateTime.now(),
    ));

    await CatalogWriter(db, vault: UrlVault(MemoryCredentialsStore())).write(accountId, _catalog(['A renamed', 'B', 'C'], category: 'Info'));

    final channels = await db.channelsIn(accountId, '1');
    expect(channels.map((c) => c.name), ['A renamed', 'B', 'C']);
    expect((await db.categoriesFor(accountId, ContentKind.live)).first.name, 'Info');
    final favs = await db.watchFavorites(defaultProfileId, accountId).first;
    expect(favs.single.stableKey, 'id0');
    final p = await db.progressFor(defaultProfileId, accountId, ContentKind.movie, 'm1');
    expect(p!.positionMs, 60000);
    // No staging rows left behind.
    expect(await db.catalogSize(-accountId), 0);
  });

  test('search ignores accents and excludes locked categories', () async {
    await CatalogWriter(db, vault: UrlVault(MemoryCredentialsStore())).write(accountId, _catalog(['Canal+']));
    expect((await db.searchMovies(accountId, 'amel', {})).single.title, 'Amélie');
    expect(await db.searchMovies(accountId, 'amel', {'5'}), isEmpty);
    expect(await db.searchChannels(accountId, '100%', {}), isEmpty);
  });

  test('toggleFavorite adds then removes', () async {
    expect(await db.toggleFavorite(defaultProfileId, accountId, ContentKind.movie, 'm1'), isTrue);
    expect(await db.toggleFavorite(defaultProfileId, accountId, ContentKind.movie, 'm1'), isFalse);
    expect(await db.watchFavorites(defaultProfileId, accountId).first, isEmpty);
  });

  test('deleting an account removes its catalog and usage (CPT-06)', () async {
    await CatalogWriter(db, vault: UrlVault(MemoryCredentialsStore())).write(accountId, _catalog(['A']));
    await db.toggleFavorite(defaultProfileId, accountId, ContentKind.live, 'id0');
    await db.deleteAccount(accountId);
    expect(await db.catalogSize(accountId), 0);
    expect(await db.allAccounts(), isEmpty);
    expect(await db.select(db.favorites).get(), isEmpty);
  });

  test('imports 50 000 entries (PER-05)', () async {
    final big = SourceCatalog(
      categories: const [SourceCategory(externalId: '1', kind: ContentKind.live, name: 'All', sortOrder: 0)],
      channels: [
        for (var i = 0; i < 50000; i++)
          SourceChannel(externalId: '$i', name: 'Channel $i HD', categoryId: '1', sortOrder: i),
      ],
    );
    final sw = Stopwatch()..start();
    await CatalogWriter(db, vault: UrlVault(MemoryCredentialsStore())).write(accountId, big);
    sw.stop();
    expect(await db.catalogSize(accountId), 50000);
    expect(sw.elapsed, lessThan(const Duration(seconds: 60)));
    final search = Stopwatch()..start();
    final hits = await db.searchChannels(accountId, 'channel 4999', {});
    search.stop();
    expect(hits, isNotEmpty);
    expect(search.elapsed, lessThan(const Duration(milliseconds: 500)));
  });
}
