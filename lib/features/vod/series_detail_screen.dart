import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../data/catalog/content_service.dart';
import '../../data/db/database.dart';
import '../../data/kinds.dart';
import '../../l10n/app_localizations.dart';
import '../../ui/focus.dart';
import '../../ui/layout.dart';
import '../../ui/widgets.dart';
import '../downloads/download_actions.dart';
import '../player/inline_player.dart';
import '../player/mobile_data.dart';
import '../player/play_request.dart';
import '../player/player_screen.dart';

final seriesDetailsProvider = FutureProvider.autoDispose
    .family<SeriesDetails, ({AccountRow account, SeriesRow series})>(
      (ref, arg) => ref.watch(contentServiceProvider).seriesDetails(arg.account, arg.series),
    );

/// Progress of every episode of the account, keyed by episode key.
final episodeProgressProvider = StreamProvider.autoDispose.family<Map<String, ProgressRow>, int>((ref, accountId) {
  final profile = ref.watch(activeProfileIdProvider);
  return ref
      .watch(databaseProvider)
      .watchProgressOf(profile, accountId, ContentKind.episode)
      .map((rows) => {for (final r in rows) r.stableKey: r});
});

/// SER-03: the episode in progress, else the one after the last watched.
({int index, Duration? start}) pickEpisode(List<EpisodeItem> episodes, Map<String, ProgressRow> progress) {
  ProgressRow? latest;
  var latestIndex = -1;
  for (final (i, e) in episodes.indexed) {
    final p = progress[e.key];
    if (p != null && (latest == null || p.updatedAt.isAfter(latest.updatedAt))) {
      latest = p;
      latestIndex = i;
    }
  }
  if (latest == null) return (index: 0, start: null);
  if (!latest.watched && latest.positionMs > 0) {
    return (index: latestIndex, start: Duration(milliseconds: latest.positionMs));
  }
  return (index: (latestIndex + 1).clamp(0, episodes.length - 1), start: null);
}

class SeriesDetailScreen extends ConsumerStatefulWidget {
  const SeriesDetailScreen({super.key, required this.account, required this.series});

  final AccountRow account;
  final SeriesRow series;

  @override
  ConsumerState<SeriesDetailScreen> createState() => _SeriesDetailScreenState();
}

class _SeriesDetailScreenState extends ConsumerState<SeriesDetailScreen> {
  int? _season;

  EpisodePlayRequest? _playing;
  bool _grid = false;
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _play(SeriesDetails d, int index, {Duration? start}) async {
    final request = EpisodePlayRequest(
      widget.account,
      series: widget.series,
      episodes: d.episodes,
      index: index,
      start: start,
    );
    if (ref.read(isTvProvider)) {
      await openPlayer(context, request);
      return;
    }
    if (!await confirmMobileData(context, request: request) || !mounted) return;
    setState(() {
      _playing = request;
      _season = d.episodes[index].season;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  /// Long press on an episode: watched, download.
  Future<void> _episodeMenu(EpisodeItem e, ProgressRow? p) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 640),
    builder: (_) => Consumer(
      builder: (c, sheet, _) {
        final l = c.l10n;
        final d = sheet.watch(
          downloadOfProvider((accountId: widget.account.id, kind: ContentKind.episode, key: e.key)),
        );
        final watched = p?.watched ?? false;
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                autofocus: true,
                leading: Icon(watched ? Icons.visibility_off : Icons.visibility),
                title: Text(watched ? l.markUnwatched : l.markWatched),
                onTap: () {
                  Navigator.pop(c);
                  _toggleWatched(e, p);
                },
              ),
              if (d == null)
                ListTile(
                  leading: const Icon(Icons.download_rounded),
                  title: Text(l.download),
                  onTap: () {
                    Navigator.pop(c);
                    downloadEpisode(context, ref, widget.account, widget.series, e);
                  },
                )
              else
                ...downloadTiles(c, ref, d),
            ],
          ),
        );
      },
    ),
  );

  Future<void> _toggleWatched(EpisodeItem e, ProgressRow? p) {
    final watched = !(p?.watched ?? false);
    return ref
        .read(databaseProvider)
        .saveProgress(
          WatchProgressCompanion.insert(
            profileId: ref.read(activeProfileIdProvider),
            accountId: widget.account.id,
            kind: ContentKind.episode.index,
            stableKey: e.key,
            title: '${widget.series.title} · S${e.season}E${e.number}',
            image: Value(e.image ?? widget.series.poster),
            seriesKey: Value(widget.series.externalId),
            season: Value(e.season),
            episode: Value(e.number),
            positionMs: const Value(0),
            durationMs: Value(p?.durationMs ?? 0),
            watched: Value(watched),
            updatedAt: DateTime.now(),
          ),
        );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final s = widget.series;
    final details = ref.watch(seriesDetailsProvider((account: widget.account, series: s)));
    final progress = ref.watch(episodeProgressProvider(widget.account.id)).value ?? const {};
    final isFav = ref
        .watch(favoriteKeysProvider(widget.account.id))
        .contains(favoriteKey(ContentKind.series, s.externalId));

    final name = splitDisplayName(s.title);
    final wide = isWide(context);
    final playing = _playing;
    final player = playing == null
        ? null
        : InlinePlayer(
            card: wide,
            request: playing,
            onRequest: (r) => setState(() {
              _playing = r as EpisodePlayRequest;
              _season = r.episode.season;
            }),
            onClose: () => setState(() => _playing = null),
          );
    final gutter = wide ? 32.0 : 16.0;

    return Scaffold(
      // On wide screens the bar above everything already has one.
      appBar: wide
          ? null
          : AppBar(
              leading: ExcludeFocus(child: BackButton(onPressed: () => Navigator.of(context).maybePop())),
            ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            if (!wide) ?player,
            Expanded(
              child: details.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => EmptyState(
                  message: '${l.loadFailed}\n${failureMessage(l, e)}',
                  action: TvButton(
                    label: l.retry,
                    autofocus: true,
                    onPressed: () => ref.invalidate(seriesDetailsProvider((account: widget.account, series: s))),
                  ),
                ),
                data: (d) {
                  final seasons = d.seasons;
                  final season = _season ?? (seasons.isEmpty ? 1 : seasons.first);
                  final episodes = [
                    for (final (i, e) in d.episodes.indexed)
                      if (e.season == season) (i, e),
                  ];
                  final target = d.episodes.isEmpty ? null : pickEpisode(d.episodes, progress);
                  final targetEp = target == null ? null : d.episodes[target.index];

                  return CustomScrollView(
                    controller: _scroll,
                    slivers: [
                      if (wide && player != null)
                        SliverToBoxAdapter(
                          child: Padding(padding: const EdgeInsets.fromLTRB(24, 20, 24, 4), child: player),
                        )
                      else if (player == null)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(gutter, wide ? 24 : 8, gutter, 8),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(12),
                                      child: NetImage(
                                        s.poster,
                                        width: wide ? 160 : 112,
                                        height: wide ? 240 : 168,
                                        placeholderIcon: Icons.video_library,
                                      ),
                                    ),
                                    SizedBox(width: wide ? 24 : 16),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          if (name.tag != null) ...[
                                            TagBadge(name.tag!, onImage: false),
                                            const SizedBox(height: 8),
                                          ],
                                          Text(
                                            name.title,
                                            style: (wide ? theme.textTheme.headlineMedium : theme.textTheme.titleLarge)
                                                ?.copyWith(fontWeight: FontWeight.w700),
                                          ),
                                          const SizedBox(height: 8),
                                          Text(
                                            [
                                              if (s.year != null) '${s.year}',
                                              if (d.genre != null) d.genre!,
                                              if (seasons.isNotEmpty) l.seasonCount(seasons.length),
                                            ].join('  ·  '),
                                            style: theme.textTheme.titleSmall?.copyWith(
                                              color: theme.colorScheme.onSurfaceVariant,
                                            ),
                                          ),
                                          if (wide) ...[
                                            const SizedBox(height: 16),
                                            _actions(l, d, target, targetEp, isFav),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                if (!wide) ...[const SizedBox(height: 16), _actions(l, d, target, targetEp, isFav)],
                                if (d.plot != null) ...[
                                  const SizedBox(height: 16),
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(maxWidth: 720),
                                    child: Text(
                                      d.plot!,
                                      maxLines: 5,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(gutter, 20, gutter, 8),
                          child: _EpisodesHeader(
                            count: episodes.length,
                            grid: _grid,
                            onGrid: wide ? (g) => setState(() => _grid = g) : null,
                            seasons: [
                              for (final n in seasons)
                                _SeasonChip(
                                  label: l.season(n),
                                  selected: n == season,
                                  done: _seasonProgress(d, n, progress),
                                  onSelected: () => setState(() => _season = n),
                                ),
                            ],
                          ),
                        ),
                      ),
                      if (episodes.isEmpty)
                        SliverToBoxAdapter(child: EmptyState(message: l.noEpisodes))
                      else
                        SliverPadding(
                          padding: EdgeInsets.fromLTRB(gutter, 8, gutter, 32),
                          sliver: () {
                            Widget item(BuildContext context, int i) {
                              final (index, e) = episodes[i];
                              final p = progress[e.key];
                              final download = ref.watch(
                                downloadOfProvider((
                                  accountId: widget.account.id,
                                  kind: ContentKind.episode,
                                  key: e.key,
                                )),
                              );
                              return _EpisodeCard(
                                episode: e,
                                download: download,
                                onDownload: () => download == null
                                    ? downloadEpisode(context, ref, widget.account, s, e)
                                    : showDownloadSheet(context, download),
                                series: s,
                                progress: p,
                                grid: _grid && wide,
                                wide: wide,
                                playing: playing?.episode.key == e.key,
                                onPressed: () => _play(
                                  d,
                                  index,
                                  start: p != null && !p.watched && p.positionMs > 0
                                      ? Duration(milliseconds: p.positionMs)
                                      : null,
                                ),
                                onLongPress: () => _episodeMenu(e, p),
                              );
                            }

                            if (!_grid || !wide) {
                              return SliverList.separated(
                                itemCount: episodes.length,
                                separatorBuilder: (_, _) => const SizedBox(height: 10),
                                itemBuilder: item,
                              );
                            }
                            return SliverGrid.builder(
                              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                                maxCrossAxisExtent: 300,
                                mainAxisExtent: 250,
                                mainAxisSpacing: 14,
                                crossAxisSpacing: 14,
                              ),
                              itemCount: episodes.length,
                              itemBuilder: item,
                            );
                          }(),
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _actions(
    AppLocalizations l,
    SeriesDetails d,
    ({int index, Duration? start})? target,
    EpisodeItem? targetEp,
    bool isFav,
  ) => Wrap(
    spacing: 12,
    runSpacing: 12,
    children: [
      if (targetEp != null)
        TvButton(
          label: target!.start != null
              ? l.resumeEpisode(targetEp.season, targetEp.number)
              : l.playEpisode(targetEp.season, targetEp.number),
          icon: Icons.play_arrow,
          primary: true,
          autofocus: true,
          onPressed: () => _play(d, target.index, start: target.start),
        ),
      TvButton(
        label: isFav ? l.removeFavorite : l.addFavorite,
        icon: isFav ? Icons.favorite : Icons.favorite_border,
        onPressed: () => toggleFavorite(ref, widget.account.id, ContentKind.series, widget.series.externalId),
      ),
    ],
  );

  /// SER-05: watched share of a season.
  double _seasonProgress(SeriesDetails d, int season, Map<String, ProgressRow> progress) {
    final eps = d.episodes.where((e) => e.season == season).toList();
    if (eps.isEmpty) return 0;
    return eps.where((e) => progress[e.key]?.watched ?? false).length / eps.length;
  }
}

/// "Episodes", the seasons, how many there are, and list or grid.
class _EpisodesHeader extends StatelessWidget {
  const _EpisodesHeader({required this.count, required this.grid, required this.onGrid, required this.seasons});

  final int count;
  final bool grid;
  final ValueChanged<bool>? onGrid;
  final List<Widget> seasons;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final total = Text(
      l.episodeCount(count),
      style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
    );
    final tabs = seasons.length < 2
        ? null
        : Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(11),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: FocusTraversalGroup(
                  child: Row(mainAxisSize: MainAxisSize.min, children: seasons),
                ),
              ),
            ),
          );
    final title = Semantics(header: true, child: Text(l.episodes, style: theme.textTheme.titleLarge));
    if (onGrid == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [title, const Spacer(), total]),
          if (tabs != null) ...[const SizedBox(height: 12), tabs],
        ],
      );
    }
    return Row(
      children: [
        Expanded(
          child: Row(children: [
            title,
            const SizedBox(width: 16),
            if (tabs != null) ...[Flexible(child: tabs), const SizedBox(width: 16)],
            total,
          ]),
        ),
        const SizedBox(width: 16),
        SegmentedButton<bool>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(value: true, icon: const Icon(Icons.grid_view_rounded, size: 20), tooltip: l.gridView),
            ButtonSegment(value: false, icon: const Icon(Icons.view_list_rounded, size: 20), tooltip: l.listView),
          ],
          selected: {grid},
          onSelectionChanged: (v) => onGrid!(v.first),
        ),
      ],
    );
  }
}

class _EpisodeCard extends StatelessWidget {
  const _EpisodeCard({
    required this.episode,
    required this.series,
    required this.progress,
    required this.grid,
    required this.wide,
    required this.playing,
    required this.onPressed,
    required this.onLongPress,
    required this.download,
    required this.onDownload,
  });

  final EpisodeItem episode;
  final DownloadRow? download;
  final VoidCallback onDownload;
  final SeriesRow series;
  final ProgressRow? progress;
  final bool grid;
  final bool wide;
  final bool playing;
  final VoidCallback onPressed;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final e = episode;
    final p = progress;
    final fraction = p == null ? null : (p.watched ? 1.0 : (p.durationMs > 0 ? p.positionMs / p.durationMs : null));

    Widget thumbnail(double width, double height) => Stack(
      children: [
        NetImage(e.image ?? series.poster, width: width, height: height),
        if (playing)
          Positioned.fill(
            child: ColoredBox(
              color: Colors.black54,
              child: Icon(Icons.graphic_eq_rounded, color: scheme.primary, size: 34),
            ),
          ),
        if (fraction != null)
          Positioned(left: 0, right: 0, bottom: 0, child: LinearProgressIndicator(value: fraction, minHeight: 4)),
      ],
    );

    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Text(l.episodeCode(e.season, e.number), style: theme.textTheme.labelLarge?.copyWith(color: scheme.primary)),
            if (p?.watched ?? false) ...[
              const SizedBox(width: 8),
              Icon(Icons.check_circle, size: 18, color: scheme.primary),
            ],
            const Spacer(),
            if (e.durationSeconds != null)
              Text(
                l.durationMinutes(e.durationSeconds! ~/ 60),
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          episodeTitle(e.title, series.title, l.episodeNumber(e.number)),
          maxLines: grid ? 1 : 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleSmall,
        ),
        if (e.plot != null && !grid) ...[
          const SizedBox(height: 2),
          Text(
            e.plot!,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ],
    );

    return FocusCard(
      scale: 1.02,
      borderRadius: 14,
      selected: playing,
      onPressed: onPressed,
      onLongPress: onLongPress,
      semanticLabel: '${l.episodeCode(e.season, e.number)} ${e.title}',
      child: Container(
        decoration: selectedDecoration(scheme, playing, 12) ?? BoxDecoration(color: scheme.surfaceContainer),
        padding: grid ? null : const EdgeInsets.all(10),
        child: grid
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: LayoutBuilder(builder: (_, c) => thumbnail(c.maxWidth, c.maxHeight))),
                  Padding(padding: const EdgeInsets.all(12), child: text),
                ],
              )
            : Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: wide ? thumbnail(160, 90) : thumbnail(120, 68),
                  ),
                  SizedBox(width: wide ? 16 : 12),
                  Expanded(child: text),
                  // The remote finds it with a long press on OK.
                  ExcludeFocus(
                    child: IconButton(
                      tooltip: download == null ? l.download : downloadLabel(l, download!, null),
                      icon: Icon(downloadIcon(download), color: download == null ? scheme.onSurfaceVariant : scheme.primary),
                      onPressed: onDownload,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _SeasonChip extends StatelessWidget {
  const _SeasonChip({required this.label, required this.selected, required this.done, required this.onSelected});

  final String label;
  final bool selected;
  final double done;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) => FocusCard(
    scale: 1.04,
    borderRadius: 11,
    selected: selected,
    onPressed: onSelected,
    onFocus: onSelected,
    semanticLabel: label,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: selected ? Theme.of(context).colorScheme.secondaryContainer : null,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label),
          if (done > 0) ...[
            const SizedBox(width: 8),
            SizedBox(width: 16, height: 16, child: CircularProgressIndicator(value: done, strokeWidth: 3)),
          ],
        ],
      ),
    ),
  );
}
