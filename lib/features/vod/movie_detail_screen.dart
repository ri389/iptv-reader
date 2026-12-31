import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../data/catalog/content_service.dart';
import '../../data/db/database.dart';
import '../../data/kinds.dart';
import '../../ui/focus.dart';
import '../../ui/layout.dart';
import '../../ui/widgets.dart';
import '../downloads/download_actions.dart';
import '../player/inline_player.dart';
import '../player/mobile_data.dart';
import '../player/play_request.dart';
import '../player/player_screen.dart';

final movieDetailsProvider = FutureProvider.autoDispose.family<MovieDetails, ({AccountRow account, MovieRow movie})>(
  (ref, arg) => ref.watch(contentServiceProvider).movieDetails(arg.account, arg.movie),
);

final itemProgressProvider = StreamProvider.autoDispose
    .family<ProgressRow?, ({int accountId, ContentKind kind, String key})>((ref, arg) {
      final profile = ref.watch(activeProfileIdProvider);
      return ref
          .watch(databaseProvider)
          .watchProgressOf(profile, arg.accountId, arg.kind)
          .map((rows) => rows.where((r) => r.stableKey == arg.key).firstOrNull);
    });

class MovieDetailScreen extends ConsumerStatefulWidget {
  const MovieDetailScreen({super.key, required this.account, required this.movie});

  final AccountRow account;
  final MovieRow movie;

  @override
  ConsumerState<MovieDetailScreen> createState() => _MovieDetailScreenState();
}

class _MovieDetailScreenState extends ConsumerState<MovieDetailScreen> {
  AccountRow get account => widget.account;
  MovieRow get movie => widget.movie;
  PlayRequest? _playing;
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _play({Duration? start}) async {
    final request = MoviePlayRequest(account, movie: movie, start: start);
    if (ref.read(isTvProvider)) {
      await openPlayer(context, request);
      return;
    }
    if (!await confirmMobileData(context, request: request) || !mounted) return;
    setState(() => _playing = request);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<void> _setWatched(ProgressRow? progress, bool watched) => ref
      .read(databaseProvider)
      .saveProgress(
        WatchProgressCompanion.insert(
          profileId: ref.read(activeProfileIdProvider),
          accountId: account.id,
          kind: ContentKind.movie.index,
          stableKey: movie.externalId,
          title: movie.title,
          image: Value(movie.poster),
          positionMs: const Value(0),
          durationMs: Value(progress?.durationMs ?? 0),
          watched: Value(watched),
          updatedAt: DateTime.now(),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final details = ref.watch(movieDetailsProvider((account: account, movie: movie)));
    final progress = ref
        .watch(itemProgressProvider((accountId: account.id, kind: ContentKind.movie, key: movie.externalId)))
        .value;
    final isFav = ref
        .watch(favoriteKeysProvider(account.id))
        .contains(favoriteKey(ContentKind.movie, movie.externalId));
    final d = details.value;
    final resume = progress != null && !progress.watched && progress.positionMs > 0
        ? Duration(milliseconds: progress.positionMs)
        : null;
    final minutes = (d?.durationSeconds ?? movie.durationSeconds ?? 0) ~/ 60;

    final meta = [
      if (movie.year != null) '${movie.year}',
      if (minutes > 0) l.durationMinutes(minutes),
      if (d?.genre != null) d!.genre!,
      if ((d?.rating ?? movie.rating) != null) '★ ${(d?.rating ?? movie.rating)!.toStringAsFixed(1)}',
    ].join('  ·  ');
    final name = splitDisplayName(movie.title);
    final wide = isWide(context);
    final playing = _playing;
    final player = playing == null
        ? null
        : InlinePlayer(
            card: wide,
            request: playing,
            onRequest: (r) => setState(() => _playing = r),
            onClose: () => setState(() => _playing = null),
          );
    final gutter = wide ? 32.0 : 16.0;

    return Scaffold(
      // A fixed bar: the back arrow never lies over the scrolled content.
      // On wide screens the bar above everything already has one.
      appBar: wide
          ? null
          : AppBar(
              leading: ExcludeFocus(child: BackButton(onPressed: () => Navigator.of(context).maybePop())),
            ),
      body: Column(
        children: [
          if (!wide) ?player,
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (d?.backdrop != null) Opacity(opacity: 0.2, child: NetImage(d!.backdrop, fit: BoxFit.cover)),
                SafeArea(
                  top: false,
                  child: SingleChildScrollView(
                    controller: _scroll,
                    padding: EdgeInsets.fromLTRB(gutter, wide ? 24 : 8, gutter, 32),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (wide && player != null) ...[player, const SizedBox(height: 28)],
                        FocusTraversalGroup(
                          child: Flex(
                            direction: wide ? Axis.horizontal : Axis.vertical,
                            crossAxisAlignment: wide ? CrossAxisAlignment.start : CrossAxisAlignment.stretch,
                            children: [
                              Center(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: NetImage(
                                    movie.poster,
                                    width: wide ? 220 : 180,
                                    height: wide ? 330 : 270,
                                    placeholderIcon: Icons.movie_outlined,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 32, height: 20),
                              Flexible(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (name.tag != null) ...[
                                      TagBadge(name.tag!, onImage: false),
                                      const SizedBox(height: 8),
                                    ],
                                    Text(
                                      name.title,
                                      style: (wide ? theme.textTheme.headlineMedium : theme.textTheme.headlineSmall)
                                          ?.copyWith(fontWeight: FontWeight.w700),
                                    ),
                                    const SizedBox(height: 8),
                                    if (meta.isNotEmpty)
                                      Text(
                                        meta,
                                        style: theme.textTheme.titleSmall?.copyWith(
                                          color: theme.colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    const SizedBox(height: 24),
                                    Wrap(
                                      spacing: 12,
                                      runSpacing: 12,
                                      children: [
                                        if (resume != null) ...[
                                          TvButton(
                                            label: l.resumeAt(formatClock(resume)),
                                            icon: Icons.play_arrow,
                                            primary: true,
                                            autofocus: true,
                                            onPressed: () => _play(start: resume),
                                          ),
                                          TvButton(label: l.restart, icon: Icons.replay, onPressed: _play),
                                        ] else
                                          TvButton(
                                            label: l.play,
                                            icon: Icons.play_arrow,
                                            primary: true,
                                            autofocus: true,
                                            onPressed: _play,
                                          ),
                                        TvButton(
                                          label: isFav ? l.removeFavorite : l.addFavorite,
                                          icon: isFav ? Icons.favorite : Icons.favorite_border,
                                          onPressed: () =>
                                              toggleFavorite(ref, account.id, ContentKind.movie, movie.externalId),
                                        ),
                                        MovieDownloadButton(account: account, movie: movie),
                                        TvButton(
                                          label: progress?.watched ?? false ? l.markUnwatched : l.markWatched,
                                          icon: progress?.watched ?? false ? Icons.visibility_off : Icons.visibility,
                                          onPressed: () => _setWatched(progress, !(progress?.watched ?? false)),
                                        ),
                                      ],
                                    ),
                                    if (progress != null && resume != null && progress.durationMs > 0) ...[
                                      const SizedBox(height: 16),
                                      SizedBox(
                                        width: 320,
                                        child: LinearProgressIndicator(
                                          value: progress.positionMs / progress.durationMs,
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 24),
                                    if (details.isLoading) const LinearProgressIndicator(),
                                    if (d?.plot != null)
                                      ConstrainedBox(
                                        constraints: const BoxConstraints(maxWidth: 720),
                                        child: Text(d!.plot!, style: theme.textTheme.bodyLarge?.copyWith(height: 1.5)),
                                      ),
                                    if (d?.cast != null) ...[
                                      const SizedBox(height: 16),
                                      Text(l.cast, style: theme.textTheme.titleSmall),
                                      Text(d!.cast!),
                                    ],
                                    if (d?.director != null) ...[
                                      const SizedBox(height: 12),
                                      Text(l.director, style: theme.textTheme.titleSmall),
                                      Text(d!.director!),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
