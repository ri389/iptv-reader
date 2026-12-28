import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../data/catalog/content_service.dart';
import '../../data/db/database.dart';
import '../../data/kinds.dart';
import '../../ui/focus.dart';
import '../../ui/widgets.dart';
import '../player/play_request.dart';
import '../player/player_screen.dart';

final seriesDetailsProvider = FutureProvider.autoDispose.family<SeriesDetails, ({AccountRow account, SeriesRow series})>(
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

  void _play(SeriesDetails d, int index, {Duration? start}) => openPlayer(
        context,
        EpisodePlayRequest(widget.account, series: widget.series, episodes: d.episodes, index: index, start: start),
      );

  Future<void> _toggleWatched(EpisodeItem e, ProgressRow? p) {
    final watched = !(p?.watched ?? false);
    return ref.read(databaseProvider).saveProgress(WatchProgressCompanion.insert(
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
        ));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final s = widget.series;
    final details = ref.watch(seriesDetailsProvider((account: widget.account, series: s)));
    final progress = ref.watch(episodeProgressProvider(widget.account.id)).value ?? const {};
    final isFav = ref.watch(favoriteKeysProvider(widget.account.id)).contains(favoriteKey(ContentKind.series, s.externalId));

    return Scaffold(
      body: SafeArea(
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
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(32, 24, 32, 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: NetImage(s.poster, width: 160, height: 240, placeholderIcon: Icons.video_library),
                        ),
                        const SizedBox(width: 24),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(s.title, style: theme.textTheme.headlineMedium),
                              const SizedBox(height: 8),
                              Text(
                                [if (s.year != null) '${s.year}', if (d.genre != null) d.genre!].join('  ·  '),
                                style: theme.textTheme.titleSmall,
                              ),
                              const SizedBox(height: 16),
                              Wrap(spacing: 12, runSpacing: 12, children: [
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
                                  icon: isFav ? Icons.star : Icons.star_border,
                                  onPressed: () => toggleFavorite(ref, widget.account.id, ContentKind.series, s.externalId),
                                ),
                              ]),
                              if (d.plot != null) ...[
                                const SizedBox(height: 16),
                                Text(d.plot!, maxLines: 5, overflow: TextOverflow.ellipsis),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (seasons.length > 1)
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: 64,
                      child: FocusTraversalGroup(
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 12),
                          children: [
                            for (final n in seasons)
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: _SeasonChip(
                                  label: l.season(n),
                                  selected: n == season,
                                  done: _seasonProgress(d, n, progress),
                                  onSelected: () => setState(() => _season = n),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (episodes.isEmpty)
                  SliverToBoxAdapter(child: EmptyState(message: l.noEpisodes))
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(32, 8, 32, 32),
                    sliver: SliverList.builder(
                      itemCount: episodes.length,
                      itemBuilder: (context, i) {
                        final (index, e) = episodes[i];
                        final p = progress[e.key];
                        final fraction = p == null
                            ? null
                            : (p.watched ? 1.0 : (p.durationMs > 0 ? p.positionMs / p.durationMs : null));
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: FocusCard(
                            scale: 1.02,
                            onPressed: () => _play(d, index,
                                start: p != null && !p.watched && p.positionMs > 0
                                    ? Duration(milliseconds: p.positionMs)
                                    : null),
                            onLongPress: () => _toggleWatched(e, p),
                            semanticLabel: '${l.episodeCode(e.season, e.number)} ${e.title}',
                            child: Container(
                              color: theme.colorScheme.surfaceContainer,
                              padding: const EdgeInsets.all(10),
                              child: Row(children: [
                                Stack(children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: NetImage(e.image ?? s.poster, width: 160, height: 90),
                                  ),
                                  if (fraction != null)
                                    Positioned(
                                      left: 0,
                                      right: 0,
                                      bottom: 0,
                                      child: LinearProgressIndicator(value: fraction, minHeight: 4),
                                    ),
                                ]),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(children: [
                                        Text(l.episodeCode(e.season, e.number), style: theme.textTheme.labelLarge),
                                        if (p?.watched ?? false) ...[
                                          const SizedBox(width: 8),
                                          Icon(Icons.check_circle, size: 18, color: theme.colorScheme.primary),
                                        ],
                                        if (e.durationSeconds != null) ...[
                                          const Spacer(),
                                          Text(l.durationMinutes(e.durationSeconds! ~/ 60), style: theme.textTheme.bodySmall),
                                        ],
                                      ]),
                                      const SizedBox(height: 4),
                                      Text(e.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleMedium),
                                      if (e.plot != null)
                                        Text(e.plot!, maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall),
                                    ],
                                  ),
                                ),
                              ]),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// SER-05: watched share of a season.
  double _seasonProgress(SeriesDetails d, int season, Map<String, ProgressRow> progress) {
    final eps = d.episodes.where((e) => e.season == season).toList();
    if (eps.isEmpty) return 0;
    return eps.where((e) => progress[e.key]?.watched ?? false).length / eps.length;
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
        borderRadius: 20,
        onPressed: onSelected,
        onFocus: onSelected,
        semanticLabel: label,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          color: selected
              ? Theme.of(context).colorScheme.secondaryContainer
              : Theme.of(context).colorScheme.surfaceContainerHigh,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(label),
            if (done > 0) ...[
              const SizedBox(width: 8),
              SizedBox(width: 16, height: 16, child: CircularProgressIndicator(value: done, strokeWidth: 3)),
            ],
          ]),
        ),
      );
}
