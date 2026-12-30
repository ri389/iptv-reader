import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../data/catalog/search.dart';
import '../../data/db/database.dart';
import '../../data/kinds.dart';
import '../../ui/layout.dart';
import '../../ui/widgets.dart';
import '../common/category_browser.dart';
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
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => item.movie != null
          ? MovieDetailScreen(account: account, movie: item.movie!)
          : SeriesDetailScreen(account: account, series: item.series!),
    ),
  );
}

Future<void> toggleVodFavorite(BuildContext context, WidgetRef ref, AccountRow account, VodItem item) async {
  final l = context.l10n;
  final added = await toggleFavorite(ref, account.id, item.kind, item.key);
  if (context.mounted) showMessage(context, added ? l.favoriteAdded : l.favoriteRemoved);
}

final _favoriteVodProvider = FutureProvider.autoDispose.family<List<VodItem>, ({int accountId, ContentKind kind})>((
  ref,
  arg,
) async {
  final excluded = ref.watch(excludedCategoriesProvider(arg));
  final favs = await ref.watch(favoritesProvider(arg.accountId).future);
  if (excluded == null) return const [];
  final db = ref.watch(databaseProvider);
  final out = <VodItem>[];
  for (final f in favs.where((f) => f.kind == arg.kind.index)) {
    if (arg.kind == ContentKind.movie) {
      final m = await db.movieByKey(arg.accountId, f.stableKey);
      if (m != null && !excluded.contains(m.categoryId)) out.add(VodItem.movie(m));
    } else {
      final s = await db.seriesByKey(arg.accountId, f.stableKey);
      if (s != null && !excluded.contains(s.categoryId)) out.add(VodItem.series(s));
    }
  }
  return out;
});

/// Films or series matching a query, across every visible category.
final vodSearchProvider = FutureProvider.autoDispose
    .family<List<VodItem>, ({int accountId, ContentKind kind, String query})>((ref, arg) async {
      // PAR-03: hidden and locked categories stay out of the results.
      final excluded = ref.watch(excludedCategoriesProvider((accountId: arg.accountId, kind: arg.kind)));
      if (excluded == null || arg.query.length < 2) return const [];
      final db = ref.watch(databaseProvider);
      return arg.kind == ContentKind.movie
          ? (await db.searchMovies(arg.accountId, arg.query, excluded, limit: 300)).map(VodItem.movie).toList()
          : (await db.searchSeries(arg.accountId, arg.query, excluded, limit: 300)).map(VodItem.series).toList();
    });

class VodBrowser extends ConsumerStatefulWidget {
  const VodBrowser({super.key, required this.account, required this.kind});

  final AccountRow account;
  final ContentKind kind;

  @override
  ConsumerState<VodBrowser> createState() => _VodBrowserState();
}

class _VodBrowserState extends ConsumerState<VodBrowser> {
  String? _category;
  bool _searching = false;
  String _query = '';
  final _search = TextEditingController();
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onQuery(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted) setState(() => _query = normalizeQuery(text));
    });
  }

  void _closeSearch() {
    _debounce?.cancel();
    _search.clear();
    setState(() {
      _searching = false;
      _query = '';
    });
  }

  Widget _header(BuildContext context) {
    final l = context.l10n;
    final movies = widget.kind == ContentKind.movie;
    if (!_searching) {
      return ScreenHeader(
        movies ? l.navMovies : l.navSeries,
        trailing: IconButton(
          tooltip: movies ? l.searchMovies : l.searchSeries,
          icon: const Icon(Icons.search),
          onPressed: () => setState(() => _searching = true),
        ),
      );
    }
    final gutter = pageGutter(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(gutter, 12, gutter, 4),
      child: TextField(
        controller: _search,
        autofocus: true,
        onChanged: _onQuery,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          prefixIcon: const Icon(Icons.search),
          hintText: movies ? l.searchMovies : l.searchSeries,
          helperText: l.searchAllCategories,
          suffixIcon: IconButton(tooltip: l.close, icon: const Icon(Icons.close), onPressed: _closeSearch),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      // On wide screens the search bar is above, always at hand.
      if (!isWide(context)) _header(context),
      Expanded(
        child: _searching && !isWide(context)
            ? VodSearchResults(account: widget.account, kind: widget.kind, query: _query)
            : _browser(context),
      ),
    ],
  );

  Widget _browser(BuildContext context) {
    final l = context.l10n;
    final scope = (accountId: widget.account.id, kind: widget.kind);
    final cats = ref.watch(visibleCategoriesProvider(scope));
    final favs = ref.watch(_favoriteVodProvider(scope)).value ?? const [];
    final counts = ref.watch(categoryCountsProvider(scope)).value ?? const {};
    final movies = widget.kind == ContentKind.movie;

    return cats.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => EmptyState(message: failureMessage(l, e)),
      data: (categories) {
        final entries = [
          if (favs.isNotEmpty) CategoryEntry(_favoritesKey, l.favorites, icon: Icons.favorite, count: favs.length),
          for (final c in categories)
            CategoryEntry(
              c.category.externalId,
              c.category.name,
              locked: c.locked,
              count: counts[c.category.externalId],
            ),
        ];
        if (entries.isEmpty) return EmptyState(message: l.catalogLoading, icon: Icons.movie_outlined);
        final selected = defaultCategory(entries, _category);
        final Widget grid;
        if (selected == null) {
          grid = EmptyState(message: l.lockedCategory, icon: Icons.lock);
        } else if (selected == _favoritesKey) {
          grid = _StaticGrid(account: widget.account, items: favs);
        } else {
          grid = _PagedGrid(
            key: ValueKey('${widget.kind}-$selected'),
            account: widget.account,
            kind: widget.kind,
            categoryId: selected,
          );
        }
        return CategoryBrowser(
          entries: entries,
          selected: selected,
          onSelect: (k) => setState(() => _category = k),
          sideTitle: movies ? l.movieCategories : l.seriesCategories,
          panelKey: ref.watch(
            panelKeyProvider((accountId: widget.account.id, tab: movies ? AppTab.movies : AppTab.series)),
          ),
          child: grid,
        );
      },
    );
  }
}

/// Films or series found in every visible category.
class VodSearchResults extends ConsumerWidget {
  const VodSearchResults({super.key, required this.account, required this.kind, required this.query});

  final AccountRow account;
  final ContentKind kind;

  /// Already normalised.
  final String query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    if (query.length < 2) return EmptyState(message: l.searchMinChars, icon: Icons.search);
    final found = ref.watch(vodSearchProvider((accountId: account.id, kind: kind, query: query)));
    return found.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => EmptyState(message: failureMessage(l, e)),
      data: (items) => items.isEmpty
          ? EmptyState(message: l.searchNoResult, icon: Icons.search_off)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(pageGutter(context), 4, pageGutter(context), 0),
                  child: Text(l.searchResultCount(items.length), style: Theme.of(context).textTheme.labelLarge),
                ),
                Expanded(
                  child: _StaticGrid(account: account, items: items, favoriteBadge: false),
                ),
              ],
            ),
    );
  }
}

const _gridDelegate = SliverGridDelegateWithMaxCrossAxisExtent(
  maxCrossAxisExtent: 170,
  childAspectRatio: 2 / 3,
  crossAxisSpacing: 12,
  mainAxisSpacing: 12,
);

EdgeInsets _gridPadding(BuildContext context) => EdgeInsets.fromLTRB(pageGutter(context), 8, pageGutter(context), 24);

class _StaticGrid extends ConsumerWidget {
  const _StaticGrid({required this.account, required this.items, this.favoriteBadge = true});

  final AccountRow account;
  final List<VodItem> items;
  final bool favoriteBadge;

  @override
  Widget build(BuildContext context, WidgetRef ref) => GridView.builder(
    padding: _gridPadding(context),
    gridDelegate: _gridDelegate,
    itemCount: items.length,
    itemBuilder: (_, i) => PosterTile(
      title: items[i].title,
      image: items[i].image,
      badge: favoriteBadge ? Icons.favorite : null,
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
      padding: _gridPadding(context),
      gridDelegate: _gridDelegate,
      itemCount: _items.length,
      itemBuilder: (_, i) {
        if (i >= _items.length - 12) _loadMore();
        final item = _items[i];
        final fav = favKeys.contains(favoriteKey(item.kind, item.key));
        return PosterTile(
          title: item.title,
          image: item.image,
          badge: fav ? Icons.favorite : null,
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
  return ref
      .watch(databaseProvider)
      .watchProgressOf(profile, arg.accountId, ContentKind.movie)
      .map(
        (rows) => {
          for (final r in rows) r.stableKey: r.watched ? 1.0 : (r.durationMs > 0 ? r.positionMs / r.durationMs : 0.0),
        },
      );
});
