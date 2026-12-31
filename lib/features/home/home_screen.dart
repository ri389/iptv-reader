import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../data/db/database.dart';
import '../../data/downloads/download_service.dart';
import '../../data/kinds.dart';
import '../../ui/focus.dart';
import '../../ui/layout.dart';
import '../../ui/widgets.dart';
import '../common/catalog_empty.dart';
import '../downloads/download_actions.dart';
import '../live/live_screen.dart';
import '../player/play_request.dart';
import '../player/player_screen.dart';
import '../vod/series_detail_screen.dart';
import '../vod/vod_browser.dart';

final _startedProvider = StreamProvider.autoDispose.family<List<ProgressRow>, int>(
  (ref, accountId) => ref.watch(databaseProvider).watchContinueWatching(ref.watch(activeProfileIdProvider), accountId),
);

/// PAR-03: what is locked or hidden is not offered here.
final _continueProvider = FutureProvider.autoDispose.family<List<ProgressRow>, int>(
  (ref, accountId) async => visibleEntries(ref, accountId, await ref.watch(_startedProvider(accountId).future)),
);

/// The same for the home screen of a TV, which anyone sees.
final publicContinueProvider = FutureProvider.autoDispose.family<List<ProgressRow>, int>(
  (ref, accountId) async =>
      visibleEntries(ref, accountId, await ref.watch(_startedProvider(accountId).future), asLocked: true),
);

final _recentChannelsProvider = StreamProvider.autoDispose.family<List<ChannelRow>, int>((ref, accountId) async* {
  final db = ref.watch(databaseProvider);
  final excluded = ref.watch(excludedCategoriesProvider((accountId: accountId, kind: ContentKind.live)));
  final hidden = ref.watch(hiddenKeysProvider(accountId));
  await for (final rows in db.watchRecentChannels(ref.watch(activeProfileIdProvider), accountId)) {
    final out = <ChannelRow>[];
    for (final r in rows) {
      final ch = await db.channelByKey(accountId, r.stableKey);
      // PAR-03: locked content stays off the home screen.
      if (ch != null && excluded != null && !excluded.contains(ch.categoryId) && !hidden.contains(ch.variantKey)) {
        out.add(ch);
      }
    }
    yield out;
  }
});

final _recentVodProvider = FutureProvider.autoDispose.family<({List<MovieRow> movies, List<SeriesRow> series}), int>((
  ref,
  accountId,
) async {
  final db = ref.watch(databaseProvider);
  final exM = ref.watch(excludedCategoriesProvider((accountId: accountId, kind: ContentKind.movie))) ?? const {};
  final exS = ref.watch(excludedCategoriesProvider((accountId: accountId, kind: ContentKind.series))) ?? const {};
  // Refreshed when a sync finishes.
  ref.watch(syncProgressProvider(accountId).select((p) => p.value?.done));
  final movies = await db.recentMovies(accountId, limit: 40);
  final series = await db.recentSeries(accountId, limit: 40);
  return (
    movies: movies.where((m) => !exM.contains(m.categoryId)).take(20).toList(),
    series: series.where((s) => !exS.contains(s.categoryId)).take(20).toList(),
  );
});

/// Plays a "continue watching" entry straight away (ACC-01).
Future<void> resumeEntry(BuildContext context, WidgetRef ref, AccountRow account, ProgressRow p) async {
  final db = ref.read(databaseProvider);
  Future<bool> playIfDownloaded() async {
    final kind = ContentKind.values[p.kind];
    final d = await db.downloadOf(account.id, kind, p.stableKey);
    if (d == null || statusOf(d) != DownloadStatus.done || !context.mounted) return false;
    await playDownload(context, ref, account, d);
    return true;
  }

  final start = p.positionMs > 0 ? Duration(milliseconds: p.positionMs) : null;
  if (p.kind == ContentKind.movie.index) {
    final movie = await db.movieByKey(account.id, p.stableKey);
    if (movie == null) {
      await playIfDownloaded();
      return;
    }
    if (context.mounted) {
      await openPlayer(context, MoviePlayRequest(account, movie: movie, start: start));
    }
    return;
  }
  if (p.kind == ContentKind.episode.index && p.seriesKey != null) {
    final series = await db.seriesByKey(account.id, p.seriesKey!);
    if (series == null) {
      await playIfDownloaded();
      return;
    }
    try {
      final details = await ref.read(contentServiceProvider).seriesDetails(account, series);
      final index = details.episodes.indexWhere((e) => e.key == p.stableKey);
      if (!context.mounted) return;
      if (index < 0) {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => SeriesDetailScreen(account: account, series: series),
          ),
        );
      } else {
        await openPlayer(
          context,
          EpisodePlayRequest(account, series: series, episodes: details.episodes, index: index, start: start),
        );
      }
    } catch (e) {
      // Without the network, the file on the device is enough.
      if (await playIfDownloaded()) return;
      if (context.mounted) showMessage(context, failureMessage(context.l10n, e));
    }
  }
}

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key, required this.account, required this.onOpenLive});

  final AccountRow account;
  final VoidCallback onOpenLive;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final cont = ref.watch(_continueProvider(account.id)).value ?? const [];
    final recent = ref.watch(_recentChannelsProvider(account.id)).value ?? const [];
    final favChannels = ref.watch(favoriteChannelsProvider(account.id)).value ?? const [];
    final vod = ref.watch(_recentVodProvider(account.id)).value;
    final wide = isWide(context);
    final empty = cont.isEmpty && recent.isEmpty && favChannels.isEmpty && (vod?.movies.isEmpty ?? true);

    return FocusTraversalGroup(
      child: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          _ExpiryBanner(account: account),
          Padding(
            padding: EdgeInsets.fromLTRB(pageGutter(context), 16, pageGutter(context), 0),
            child: Text(
              wide ? l.navHome : account.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          if (empty)
            SizedBox(
              height: 320,
              child: account.lastSyncAt == null
                  ? CatalogEmpty(account: account, icon: Icons.live_tv)
                  : EmptyState(
                      message: l.homeEmpty,
                      icon: Icons.live_tv,
                      action: TvButton(label: l.navLive, icon: Icons.live_tv, autofocus: true, onPressed: onOpenLive),
                    ),
            ),
          CardRow(
            title: l.continueWatching,
            itemCount: cont.length,
            itemWidth: 260,
            height: 170,
            itemBuilder: (c, i) {
              final p = cont[i];
              return PosterTile(
                title: p.title,
                image: p.image,
                autofocus: i == 0,
                progress: p.durationMs > 0 ? p.positionMs / p.durationMs : null,
                onPressed: () => resumeEntry(c, ref, account, p),
              );
            },
          ),
          CardRow(
            title: l.recentChannels,
            itemCount: recent.length,
            itemWidth: 180,
            height: 140,
            itemBuilder: (c, i) => _ChannelCard(
              channel: recent[i],
              autofocus: cont.isEmpty && i == 0,
              onPressed: () => openPlayer(c, LivePlayRequest(account, channels: recent, index: i)),
            ),
          ),
          // ACC-03: absent when empty.
          CardRow(
            title: l.favorites,
            itemCount: favChannels.length,
            itemWidth: 180,
            height: 140,
            itemBuilder: (c, i) => _ChannelCard(
              channel: favChannels[i],
              onPressed: () => openPlayer(c, LivePlayRequest(account, channels: favChannels, index: i)),
            ),
          ),
          if (vod != null) ...[
            CardRow(
              title: l.recentMovies,
              itemCount: vod.movies.length,
              itemBuilder: (c, i) {
                final item = VodItem.movie(vod.movies[i]);
                return PosterTile(
                  title: item.title,
                  image: item.image,
                  onPressed: () => openVodItem(c, account, item),
                  onLongPress: () => toggleVodFavorite(c, ref, account, item),
                );
              },
            ),
            CardRow(
              title: l.recentSeries,
              itemCount: vod.series.length,
              itemBuilder: (c, i) {
                final item = VodItem.series(vod.series[i]);
                return PosterTile(
                  title: item.title,
                  image: item.image,
                  onPressed: () => openVodItem(c, account, item),
                  onLongPress: () => toggleVodFavorite(c, ref, account, item),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _ChannelCard extends StatelessWidget {
  const _ChannelCard({required this.channel, required this.onPressed, this.autofocus = false});

  final ChannelRow channel;
  final VoidCallback onPressed;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final name = splitDisplayName(channel.name);
    final theme = Theme.of(context);
    return FocusCard(
      autofocus: autofocus,
      onPressed: onPressed,
      semanticLabel: name.title,
      child: Container(
        color: theme.colorScheme.surfaceContainerHigh,
        padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: NetImage(channel.logo, width: 150, fit: BoxFit.contain, placeholderIcon: Icons.live_tv),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                if (name.tag != null) ...[TagBadge(name.tag!, onImage: false), const SizedBox(width: 6)],
                Expanded(
                  child: Text(
                    name.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// CPT-08: warns 7 days, then 1 day, before the subscription ends.
class _ExpiryBanner extends StatelessWidget {
  const _ExpiryBanner({required this.account});

  final AccountRow account;

  @override
  Widget build(BuildContext context) {
    final exp = account.expiresAt;
    if (exp == null) return const SizedBox.shrink();
    final l = context.l10n;
    final now = DateTime.now();
    final days = exp.toLocal().difference(now).inHours ~/ 24;
    final String? text;
    if (exp.isBefore(now)) {
      text = l.accountExpired;
    } else if (days <= 7) {
      text = l.expiresInDays(days);
    } else {
      text = null;
    }
    if (text == null) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(24, 16, 24, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: days <= 1 ? scheme.errorContainer : scheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.event_busy),
          const SizedBox(width: 12),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}
