import 'package:drift/drift.dart';

import '../accounts/url_vault.dart';
import '../db/database.dart';
import '../sources/content_rules.dart';
import '../sources/models.dart';

/// Writes a parsed catalog into the database.
///
/// The first import writes straight into the account so the first channels
/// show up before the end (SYN-02). A refresh writes into a staging area
/// (negative account id) and swaps it in one short transaction, so the old
/// catalog stays until the new one is complete (SYN-09) and usage data is
/// never touched (SYN-06).
class CatalogWriter {
  CatalogWriter(this.db, {required this.vault, this.chunkSize = 2000});

  final AppDatabase db;
  final UrlVault vault;
  final int chunkSize;

  Future<void> write(int accountId, SourceCatalog catalog, {void Function(double)? onProgress}) async {
    final hasCatalog = await db.catalogSize(accountId) > 0;
    final target = hasCatalog ? -accountId : accountId;

    await db.clearCatalog(target); // leftovers of an interrupted refresh
    try {
      await _insertAll(target, catalog, onProgress);
      if (hasCatalog) {
        await db.transaction(() async {
          await db.clearCatalog(accountId);
          for (final table in ['categories', 'channels', 'movies', 'series_items', 'episodes']) {
            await db.customUpdate(
              'UPDATE $table SET account_id = ? WHERE account_id = ?',
              variables: [Variable.withInt(accountId), Variable.withInt(target)],
              updates: {db.categories, db.channels, db.movies, db.seriesItems, db.episodes},
            );
          }
        });
      }
    } catch (_) {
      if (hasCatalog) await db.clearCatalog(target);
      rethrow;
    }
  }

  Future<void> _insertAll(int accountId, SourceCatalog c, void Function(double)? onProgress) async {
    final total = c.categories.length + c.totalEntries + c.episodes.length;
    var done = 0;
    void report(int n) {
      done += n;
      if (total > 0) onProgress?.call(done / total);
    }

    await _chunked(c.categories, (chunk) async {
      await db.batch((b) => b.insertAll(
            db.categories,
            [
              for (final cat in chunk)
                CategoriesCompanion.insert(
                  accountId: accountId,
                  kind: cat.kind.index,
                  externalId: cat.externalId,
                  name: cat.name,
                  sortOrder: cat.sortOrder,
                  adult: Value(looksAdult(cat.name)),
                ),
            ],
            mode: InsertMode.insertOrIgnore,
          ));
      report(chunk.length);
    });

    await _chunked(c.channels, (chunk) async {
      final urls = await vault.sealAll([for (final ch in chunk) ch.streamUrl]);
      await db.batch((b) => b.insertAll(db.channels, [
            for (final (i, ch) in chunk.indexed)
              ChannelsCompanion.insert(
                accountId: accountId,
                externalId: ch.externalId,
                name: ch.name,
                searchName: normalizeForSearch(ch.name),
                variantKey: channelVariantKey(ch.name),
                qualityRank: Value(channelQualityRank(ch.name)),
                number: Value(ch.number),
                logo: Value(ch.logo),
                categoryId: ch.categoryId,
                epgId: Value(ch.epgId),
                archiveDays: Value(ch.archiveDays),
                sortOrder: ch.sortOrder,
                streamUrl: Value(urls[i]),
              ),
          ]));
      report(chunk.length);
    });

    await _chunked(c.movies, (chunk) async {
      final urls = await vault.sealAll([for (final m in chunk) m.streamUrl]);
      await db.batch((b) => b.insertAll(db.movies, [
            for (final (i, m) in chunk.indexed)
              MoviesCompanion.insert(
                accountId: accountId,
                externalId: m.externalId,
                title: m.title,
                searchName: normalizeForSearch(m.title),
                categoryId: m.categoryId,
                poster: Value(m.poster),
                year: Value(m.year),
                rating: Value(m.rating),
                durationSeconds: Value(m.durationSeconds),
                plot: Value(m.plot),
                extension: Value(m.extension),
                addedAt: Value(m.addedAt),
                sortOrder: m.sortOrder,
                streamUrl: Value(urls[i]),
              ),
          ]));
      report(chunk.length);
    });

    await _chunked(c.series, (chunk) async {
      await db.batch((b) => b.insertAll(db.seriesItems, [
            for (final s in chunk)
              SeriesItemsCompanion.insert(
                accountId: accountId,
                externalId: s.externalId,
                title: s.title,
                searchName: normalizeForSearch(s.title),
                categoryId: s.categoryId,
                poster: Value(s.poster),
                plot: Value(s.plot),
                genre: Value(s.genre),
                year: Value(s.year),
                rating: Value(s.rating),
                addedAt: Value(s.addedAt),
                sortOrder: s.sortOrder,
              ),
          ]));
      report(chunk.length);
    });

    await _chunked(c.episodes, (chunk) async {
      final urls = await vault.sealAll([for (final e in chunk) e.streamUrl]);
      await db.batch((b) => b.insertAll(db.episodes, [
            for (final (i, e) in chunk.indexed)
              EpisodesCompanion.insert(
                accountId: accountId,
                seriesId: e.seriesId ?? '',
                externalId: e.externalId,
                season: e.season,
                number: e.number,
                title: e.title,
                extension: Value(e.extension),
                image: Value(e.image),
                streamUrl: Value(urls[i]),
              ),
          ]));
      report(chunk.length);
    });
  }

  Future<void> _chunked<T>(List<T> items, Future<void> Function(List<T>) write) async {
    for (var i = 0; i < items.length; i += chunkSize) {
      await write(items.sublist(i, i + chunkSize > items.length ? items.length : i + chunkSize));
    }
  }
}
