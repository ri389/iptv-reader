import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../data/db/database.dart';
import '../../data/kinds.dart';
import '../../ui/focus.dart';
import '../../ui/layout.dart';
import '../../ui/widgets.dart';
import '../downloads/downloads_tab.dart';
import '../home/home_screen.dart';
import '../live/channel_sheet.dart';
import '../live/live_screen.dart';
import '../player/play_request.dart';
import '../player/player_screen.dart';
import '../vod/vod_browser.dart';

final _allHistoryProvider = StreamProvider.autoDispose<List<ProgressRow>>(
  (ref) => ref.watch(databaseProvider).watchHistory(ref.watch(activeProfileIdProvider)),
);

final _historyProvider = FutureProvider.autoDispose.family<List<ProgressRow>, int>((ref, accountId) async {
  final rows = await ref.watch(_allHistoryProvider.future);
  return visibleEntries(ref, accountId, rows.where((r) => r.accountId == accountId).toList());
});

final _favoriteItemsProvider = FutureProvider.autoDispose.family<List<VodItem>, int>((ref, accountId) async {
  // PAR-03: locked films and series stay out until the PIN is entered.
  final movies = ref.watch(excludedCategoriesProvider((accountId: accountId, kind: ContentKind.movie)));
  final series = ref.watch(excludedCategoriesProvider((accountId: accountId, kind: ContentKind.series)));
  final favs = await ref.watch(favoritesProvider(accountId).future);
  if (movies == null || series == null) return const [];
  final db = ref.watch(databaseProvider);
  final out = <VodItem>[];
  for (final f in favs) {
    if (f.kind == ContentKind.movie.index) {
      final m = await db.movieByKey(accountId, f.stableKey);
      if (m != null && !movies.contains(m.categoryId)) out.add(VodItem.movie(m));
    } else if (f.kind == ContentKind.series.index) {
      final s = await db.seriesByKey(accountId, f.stableKey);
      if (s != null && !series.contains(s.categoryId)) out.add(VodItem.series(s));
    }
  }
  return out;
});

/// Favorites by type (FAV-02), history by date (HIS-01, HIS-02) and downloads.
class LibraryScreen extends ConsumerWidget {
  const LibraryScreen({super.key, required this.account});

  final AccountRow account;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final tabs = TabBar(tabs: [Tab(text: l.favorites), Tab(text: l.history), Tab(text: l.downloads)]);
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        // The menu already names the section on phones.
        appBar: isWide(context) ? AppBar(title: Text(l.favoritesAndHistory), bottom: tabs) : tabs,
        body: TabBarView(children: [
          _FavoritesTab(account: account),
          _HistoryTab(account: account),
          DownloadsTab(account: account),
        ]),
      ),
    );
  }
}

class _FavoritesTab extends ConsumerWidget {
  const _FavoritesTab({required this.account});

  final AccountRow account;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final channels = ref.watch(favoriteChannelsProvider(account.id)).value ?? const [];
    final items = ref.watch(_favoriteItemsProvider(account.id)).value ?? const [];
    final movies = items.where((i) => i.movie != null).toList();
    final series = items.where((i) => i.series != null).toList();
    if (channels.isEmpty && items.isEmpty) return EmptyState(message: l.emptyFavorites, icon: Icons.favorite_border);
    return ListView(children: [
      CardRow(
        title: l.channels,
        itemCount: channels.length,
        // On a phone the next tile peeks in, so the row reads as scrollable.
        itemWidth: MediaQuery.sizeOf(context).width < 600 ? MediaQuery.sizeOf(context).width * 0.8 : 300,
        height: 100,
        itemBuilder: (c, i) => ChannelTile(
          account: account,
          channel: channels[i],
          favorite: true,
          autofocus: i == 0,
          onPressed: () => openPlayer(c, LivePlayRequest(account, channels: channels, index: i)),
          onLongPress: () => showChannelSheet(c, channels[i]),
        ),
      ),
      for (final (title, list) in [(l.movies, movies), (l.series, series)])
        CardRow(
          title: title,
          itemCount: list.length,
          itemBuilder: (c, i) => PosterTile(
            title: list[i].title,
            image: list[i].image,
            autofocus: channels.isEmpty && i == 0 && list == movies,
            onPressed: () => openVodItem(c, account, list[i]),
            onLongPress: () => toggleVodFavorite(c, ref, account, list[i]),
          ),
        ),
    ]);
  }
}

class _HistoryTab extends ConsumerWidget {
  const _HistoryTab({required this.account});

  final AccountRow account;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final rows = ref.watch(_historyProvider(account.id)).value ?? const [];
    if (rows.isEmpty) return EmptyState(message: l.emptyHistory, icon: Icons.history);
    final date = DateFormat.yMMMd(Localizations.localeOf(context).toLanguageTag()).add_Hm();
    final db = ref.read(databaseProvider);
    final profile = ref.read(activeProfileIdProvider);

    return Column(children: [
      Align(
        alignment: Alignment.centerRight,
        child: Padding(
          padding: EdgeInsets.fromLTRB(pageGutter(context), 12, pageGutter(context), 4),
          child: TvButton(
            label: l.clearHistory,
            icon: Icons.delete_sweep_outlined,
            onPressed: () async {
              // HIS-02: confirmation before clearing everything.
              if (await confirmDialog(context, message: l.clearHistoryConfirm, confirmLabel: l.delete)) {
                await db.clearHistory(profile);
              }
            },
          ),
        ),
      ),
      Expanded(
        child: ListView.builder(
          itemCount: rows.length,
          itemBuilder: (c, i) {
            final r = rows[i];
            final fraction = r.watched ? 1.0 : (r.durationMs > 0 ? r.positionMs / r.durationMs : null);
            final icon = switch (ContentKind.values[r.kind]) {
              ContentKind.live => Icons.live_tv,
              ContentKind.movie => Icons.movie,
              _ => Icons.video_library,
            };
            return Padding(
              padding: EdgeInsets.symmetric(horizontal: pageGutter(context), vertical: 4),
              child: FocusCard(
                scale: 1.02,
                autofocus: i == 0,
                onPressed: () async {
                  if (r.kind == ContentKind.live.index) {
                    final ch = await db.channelByKey(account.id, r.stableKey);
                    if (ch != null && c.mounted) await openPlayer(c, LivePlayRequest(account, channels: [ch], index: 0));
                  } else {
                    if (c.mounted) await resumeEntry(c, ref, account, r);
                  }
                },
                onLongPress: () => db.deleteProgress(profile, r.accountId, r.kind, r.stableKey),
                semanticLabel: splitDisplayName(r.title).title,
                child: ListTile(
                  tileColor: Theme.of(c).colorScheme.surfaceContainer,
                  leading: Icon(icon),
                  title: Text(splitDisplayName(r.title).title, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(date.format(r.updatedAt)),
                      if (fraction != null) ...[
                        const SizedBox(height: 4),
                        LinearProgressIndicator(value: fraction),
                      ],
                    ],
                  ),
                  trailing: ExcludeFocus(
                    child: IconButton(
                      tooltip: l.removeEntry,
                      icon: const Icon(Icons.close),
                      onPressed: () => db.deleteProgress(profile, r.accountId, r.kind, r.stableKey),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ]);
  }
}
