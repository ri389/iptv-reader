import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../data/catalog/search.dart';
import '../../data/db/database.dart';
import '../../data/kinds.dart';
import '../../ui/widgets.dart';
import '../live/live_screen.dart';
import '../player/play_request.dart';
import '../player/player_screen.dart';
import '../vod/vod_browser.dart';

typedef _Results = ({List<ChannelRow> channels, List<MovieRow> movies, List<SeriesRow> series});

/// Searches channels, films and series at once while typing (RCH-01, RCH-02).
class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key, required this.account});

  final AccountRow account;

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _controller = TextEditingController();
  Timer? _debounce;
  _Results? _results;
  int _generation = 0;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 200), () => _run(text));
  }

  Future<void> _run(String text) async {
    final query = normalizeQuery(text);
    final gen = ++_generation;
    if (query.length < 2) {
      setState(() => _results = null);
      return;
    }
    final db = ref.read(databaseProvider);
    final id = widget.account.id;
    // PAR-03: locked and hidden categories are left out. While the parental
    // settings are still loading, nothing of that kind is returned.
    Set<String>? excluded(ContentKind k) => ref.read(excludedCategoriesProvider((accountId: id, kind: k)));
    final exLive = excluded(ContentKind.live);
    final exMovie = excluded(ContentKind.movie);
    final exSeries = excluded(ContentKind.series);
    final channels = exLive == null ? <ChannelRow>[] : await db.searchChannels(id, query, exLive);
    final movies = exMovie == null ? <MovieRow>[] : await db.searchMovies(id, query, exMovie);
    final series = exSeries == null ? <SeriesRow>[] : await db.searchSeries(id, query, exSeries);
    if (!mounted || gen != _generation) return;
    setState(() => _results = (channels: channels, movies: movies, series: series));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    // Keep exclusion sets loaded while the screen is open.
    for (final k in [ContentKind.live, ContentKind.movie, ContentKind.series]) {
      ref.watch(excludedCategoriesProvider((accountId: widget.account.id, kind: k)));
    }
    final r = _results;
    final account = widget.account;
    final favKeys = ref.watch(favoriteKeysProvider(account.id));

    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(pageGutter(context), 16, pageGutter(context), 8),
          child: TextField(
            controller: _controller,
            onChanged: _onChanged,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: l.searchHint,
              suffixIcon: _controller.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: l.close,
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _controller.clear();
                        _run('');
                      },
                    ),
            ),
          ),
        ),
        Expanded(
          child: r == null
              ? EmptyState(message: l.searchMinChars, icon: Icons.search)
              : (r.channels.isEmpty && r.movies.isEmpty && r.series.isEmpty)
                  ? EmptyState(message: l.searchNoResult, icon: Icons.search_off)
                  : ListView(
                      padding: const EdgeInsets.only(bottom: 24),
                      children: [
                        // Channels as a list: a horizontal row would show
                        // a single wide tile on a phone and hide the others.
                        if (r.channels.isNotEmpty) ...[
                          SectionTitle(l.channels),
                          FocusTraversalGroup(
                            child: Padding(
                              padding: EdgeInsets.symmetric(horizontal: pageGutter(context) - 4),
                              child: Column(children: [
                                for (final (i, ch) in r.channels.indexed)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 4),
                                    child: SizedBox(
                                      height: 76,
                                      child: ChannelTile(
                                        account: account,
                                        channel: ch,
                                        favorite: favKeys.contains(favoriteKey(ContentKind.live, ch.externalId)),
                                        onPressed: () =>
                                            openPlayer(context, LivePlayRequest(account, channels: r.channels, index: i)),
                                        onLongPress: () => toggleFavorite(ref, account.id, ContentKind.live, ch.externalId),
                                      ),
                                    ),
                                  ),
                              ]),
                            ),
                          ),
                        ],
                        CardRow(
                          title: l.movies,
                          itemCount: r.movies.length,
                          itemBuilder: (c, i) {
                            final item = VodItem.movie(r.movies[i]);
                            return PosterTile(
                              title: item.title,
                              image: item.image,
                              onPressed: () => openVodItem(c, account, item),
                              onLongPress: () => toggleVodFavorite(c, ref, account, item),
                            );
                          },
                        ),
                        CardRow(
                          title: l.series,
                          itemCount: r.series.length,
                          itemBuilder: (c, i) {
                            final item = VodItem.series(r.series[i]);
                            return PosterTile(
                              title: item.title,
                              image: item.image,
                              onPressed: () => openVodItem(c, account, item),
                              onLongPress: () => toggleVodFavorite(c, ref, account, item),
                            );
                          },
                        ),
                      ],
                    ),
        ),
      ],
    );
  }
}
