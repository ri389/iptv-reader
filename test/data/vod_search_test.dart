import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opliplayer/data/accounts/credentials_store.dart';
import 'package:opliplayer/data/accounts/url_vault.dart';
import 'package:opliplayer/data/db/database.dart';
import 'package:opliplayer/data/sources/models.dart';
import 'package:opliplayer/data/sync/catalog_writer.dart';

void main() {
  late AppDatabase db;
  late int accountId;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    accountId = await db.insertAccount(
      AccountsCompanion.insert(name: 'Test', kind: AccountKind.xtream.index, credentialsRef: 'ref'),
    );
    await CatalogWriter(db, vault: UrlVault(MemoryCredentialsStore())).write(
      accountId,
      const SourceCatalog(
        categories: [
          SourceCategory(externalId: 'c1', kind: ContentKind.movie, name: 'Action', sortOrder: 0),
          SourceCategory(externalId: 'c2', kind: ContentKind.movie, name: 'Comédie', sortOrder: 1),
          SourceCategory(externalId: 's1', kind: ContentKind.series, name: 'Drame', sortOrder: 2),
        ],
        movies: [
          SourceMovie(externalId: 'm1', title: 'FR - Le Foot Ou Moi', categoryId: 'c1', sortOrder: 0),
          SourceMovie(externalId: 'm2', title: 'EN - Footloose (2011)', categoryId: 'c2', sortOrder: 1),
          SourceMovie(externalId: 'm3', title: 'Amélie', categoryId: 'c2', sortOrder: 2),
        ],
        series: [
          SourceSeries(externalId: 'x1', title: 'SEC Football', categoryId: 's1', sortOrder: 0),
        ],
      ),
    );
  });

  tearDown(() => db.close());

  test('film search spans every film category and only films', () async {
    final found = await db.searchMovies(accountId, 'foot', {});
    expect(found.map((m) => m.externalId).toSet(), {'m1', 'm2'});
  });

  test('series search only returns series', () async {
    final found = await db.searchSeries(accountId, 'foot', {});
    expect(found.single.externalId, 'x1');
  });

  test('hidden or locked categories are left out', () async {
    final found = await db.searchMovies(accountId, 'foot', {'c2'});
    expect(found.single.externalId, 'm1');
  });
}
