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
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, required this.account});

  final AccountRow account;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _controller = TextEditingController();
  Timer? _debounce;
  String _query = '';

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 200), () {
      if (mounted) setState(() => _query = normalizeQuery(text));
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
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
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: l.close,
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _controller.clear();
                        _onChanged('');
                      },
                    ),
            ),
          ),
        ),
        Expanded(
          child: SearchResults(account: widget.account, query: _query),
        ),
      ],
    );
  }
}

final _searchProvider = FutureProvider.autoDispose.family<_Results, ({int accountId, String query, bool channelsOnly})>(
  (ref, arg) async {
    final db = ref.watch(databaseProvider);
    // PAR-03: locked and hidden categories are left out. While the parental
    // settings are still loading, nothing of that kind is returned.
    Set<String>? excluded(ContentKind k) => ref.watch(excludedCategoriesProvider((accountId: arg.accountId, kind: k)));
    final exLive = excluded(ContentKind.live);
    final exMovie = arg.channelsOnly ? null : excluded(ContentKind.movie);
    final exSeries = arg.channelsOnly ? null : excluded(ContentKind.series);
    final limit = arg.channelsOnly ? 200 : 40;
    return (
      channels: exLive == null
          ? <ChannelRow>[]
          : await db.searchChannels(arg.accountId, arg.query, exLive, limit: limit),
      movies: exMovie == null ? <MovieRow>[] : await db.searchMovies(arg.accountId, arg.query, exMovie),
      series: exSeries == null ? <SeriesRow>[] : await db.searchSeries(arg.accountId, arg.query, exSeries),
    );
  },
);

/// Everything matching [query], already normalised.
class SearchResults extends ConsumerWidget {
  const SearchResults({super.key, required this.account, required this.query, this.channelsOnly = false});

  final AccountRow account;
  final String query;
  final bool channelsOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    if (query.length < 2) return EmptyState(message: l.searchMinChars, icon: Icons.search);
    final found = ref.watch(_searchProvider((accountId: account.id, query: query, channelsOnly: channelsOnly)));
    final favKeys = ref.watch(favoriteKeysProvider(account.id));
    return found.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => EmptyState(message: failureMessage(l, e)),
      data: (r) {
        if (r.channels.isEmpty && r.movies.isEmpty && r.series.isEmpty) {
          return EmptyState(message: l.searchNoResult, icon: Icons.search_off);
        }
        return ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            // Channels as a list: a horizontal row would show
            // a single wide tile on a phone and hide the others.
            if (r.channels.isNotEmpty) ...[
              SectionTitle(l.channels),
              FocusTraversalGroup(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: pageGutter(context) - 4),
                  child: Column(
                    children: [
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
                    ],
                  ),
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
        );
      },
    );
  }
}
