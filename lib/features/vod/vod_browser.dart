import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../data/db/database.dart';
import '../../data/kinds.dart';
import '../../ui/focus.dart';
import '../../ui/widgets.dart';
import 'movie_detail_screen.dart';
import 'series_detail_screen.dart';

const _favoritesKey = '__favorites__';

/// A film or a series, so one grid serves both browsers (SER-01).
class VodItem {
  const VodItem.movie(MovieRow this.movie) : series = null;
  const VodItem.series(SeriesRow this.series) : movie = null;

  final MovieRow? movie;
  final SeriesRow? series;

  String get key => movie?.externalId ?? series!.externalId;
  String get title => movie?.title ?? series!.title;
  String? get image => movie?.poster ?? series?.poster;
  ContentKind get kind => movie != null ? ContentKind.movie : ContentKind.series;
}

void openVodItem(BuildContext context, AccountRow account, VodItem item) {
  Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => item.movie != null
        ? MovieDetailScreen(account: account, movie: item.movie!)
        : SeriesDetailScreen(account: account, series: item.series!),
  ));
}

Future<void> toggleVodFavorite(BuildContext context, WidgetRef ref, AccountRow account, VodItem item) async {
  final l = context.l10n;
  final added = await toggleFavorite(ref, account.id, item.kind, item.key);
  if (context.mounted) showMessage(context, added ? l.favoriteAdded : l.favoriteRemoved);
}

final _favoriteVodProvider = FutureProvider.autoDispose.family<List<VodItem>, ({int accountId, ContentKind kind})>(
  (ref, arg) async {
    final favs = await ref.watch(favoritesProvider(arg.accountId).future);
    final db = ref.watch(databaseProvider);
    final out = <VodItem>[];
    for (final f in favs.where((f) => f.kind == arg.kind.index)) {
      if (arg.kind == ContentKind.movie) {
        final m = await db.movieByKey(arg.accountId, f.stableKey);
        if (m != null) out.add(VodItem.movie(m));
      } else {
        final s = await db.seriesByKey(arg.accountId, f.stableKey);
        if (s != null) out.add(VodItem.series(s));
      }
    }
    return out;
  },
);

class VodBrowser extends ConsumerStatefulWidget {
  const VodBrowser({super.key, required this.account, required this.kind});

  final AccountRow account;
  final ContentKind kind;

  @override
  ConsumerState<VodBrowser> createState() => _VodBrowserState();
}

class _VodBrowserState extends ConsumerState<VodBrowser> {
  String? _category;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final scope = (accountId: widget.account.id, kind: widget.kind);
    final cats = ref.watch(visibleCategoriesProvider(scope));
    final favs = ref.watch(_favoriteVodProvider(scope)).value ?? const [];

    return cats.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => EmptyState(message: failureMessage(l, e)),
      data: (categories) {
        final entries = <(String, String)>[
          if (favs.isNotEmpty) (_favoritesKey, l.favorites),
          for (final c in categories) (c.externalId, c.name),
        ];
        if (entries.isEmpty) return EmptyState(message: l.catalogLoading, icon: Icons.movie_outlined);
        final selected = entries.any((e) => e.$1 == _category) ? _category! : entries.first.$1;
        final wide = MediaQuery.sizeOf(context).width >= 720;
        final grid = selected == _favoritesKey
            ? _StaticGrid(account: widget.account, items: favs)
            : _PagedGrid(
                key: ValueKey('${widget.kind}-$selected'),
                account: widget.account,
                kind: widget.kind,
                categoryId: selected,
              );

        if (!wide) {
          return Column(children: [
            SizedBox(
              height: 64,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                itemCount: entries.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, i) => ChoiceChip(
                  label: Text(entries[i].$2),
                  selected: entries[i].$1 == selected,
                  onSelected: (_) => setState(() => _category = entries[i].$1),
                ),
              ),
            ),
            Expanded(child: grid),
          ]);
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 260,
              child: FocusTraversalGroup(
                child: ListView.builder(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  itemCount: entries.length,
                  itemBuilder: (_, i) {
                    final (key, name) = entries[i];
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                      child: FocusCard(
                        scale: 1.02,
                        autofocus: i == 0,
                        onFocus: () => setState(() => _category = key),
                        onPressed: () => setState(() => _category = key),
                        semanticLabel: name,
                        child: Container(
                          color: key == selected ? Theme.of(context).colorScheme.secondaryContainer : null,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            const VerticalDivider(width: 1),
            Expanded(child: FocusTraversalGroup(child: grid)),
          ],
        );
      },
    );
  }
}

const _gridDelegate = SliverGridDelegateWithMaxCrossAxisExtent(
  maxCrossAxisExtent: 180,
  childAspectRatio: 2 / 3,
  crossAxisSpacing: 16,
  mainAxisSpacing: 16,
);

class _StaticGrid extends ConsumerWidget {
  const _StaticGrid({required this.account, required this.items});

  final AccountRow account;
  final List<VodItem> items;

  @override
  Widget build(BuildContext context, WidgetRef ref) => GridView.builder(
        padding: const EdgeInsets.all(20),
        gridDelegate: _gridDelegate,
        itemCount: items.length,
        itemBuilder: (_, i) => PosterTile(
          title: items[i].title,
          image: items[i].image,
          badge: Icons.star,
          onPressed: () => openVodItem(context, account, items[i]),
          onLongPress: () => toggleVodFavorite(context, ref, account, items[i]),
        ),
      );
}

/// Loads 60 posters at a time while scrolling (FIL-01).
class _PagedGrid extends ConsumerStatefulWidget {
  const _PagedGrid({super.key, required this.account, required this.kind, required this.categoryId});

  final AccountRow account;
  final ContentKind kind;
  final String categoryId;

  @override
  ConsumerState<_PagedGrid> createState() => _PagedGridState();
}

class _PagedGridState extends ConsumerState<_PagedGrid> {
  static const _page = 60;
  final _items = <VodItem>[];
  bool _loading = false;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _loadMore();
  }

  Future<void> _loadMore() async {
    if (_loading || _done) return;
    _loading = true;
    final db = ref.read(databaseProvider);
    final id = widget.account.id;
    final List<VodItem> next = widget.kind == ContentKind.movie
        ? (await db.moviesIn(id, widget.categoryId, limit: _page, offset: _items.length)).map(VodItem.movie).toList()
        : (await db.seriesIn(id, widget.categoryId, limit: _page, offset: _items.length)).map(VodItem.series).toList();
    if (!mounted) return;
    setState(() {
      _items.addAll(next);
      _done = next.length < _page;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_items.isEmpty) {
      return _loading || !_done
          ? const Center(child: CircularProgressIndicator())
          : EmptyState(message: context.l10n.noContent);
    }
    final favKeys = ref.watch(favoriteKeysProvider(widget.account.id));
    final progress = ref.watch(_progressProvider((accountId: widget.account.id))).value ?? const {};
    return GridView.builder(
      key: PageStorageKey('grid-${widget.kind}-${widget.categoryId}'),
      padding: const EdgeInsets.all(20),
      gridDelegate: _gridDelegate,
      itemCount: _items.length,
      itemBuilder: (_, i) {
        if (i >= _items.length - 12) _loadMore();
        final item = _items[i];
        final fav = favKeys.contains(favoriteKey(item.kind, item.key));
        return PosterTile(
          title: item.title,
          image: item.image,
          badge: fav ? Icons.star : null,
          progress: item.movie == null ? null : progress[item.key],
          onPressed: () => openVodItem(context, widget.account, item),
          onLongPress: () => toggleVodFavorite(context, ref, widget.account, item),
        );
      },
    );
  }
}

/// Watched fraction of films, for the bar under each poster.
final _progressProvider = StreamProvider.autoDispose.family<Map<String, double>, ({int accountId})>((ref, arg) {
  final profile = ref.watch(activeProfileIdProvider);
  return ref.watch(databaseProvider).watchProgressOf(profile, arg.accountId, ContentKind.movie).map((rows) => {
        for (final r in rows)
          r.stableKey: r.watched ? 1.0 : (r.durationMs > 0 ? r.positionMs / r.durationMs : 0.0),
      });
});
