import '../accounts/account_service.dart';
import '../db/database.dart';
import '../errors.dart';
import '../sources/models.dart';
import '../sources/xtream_client.dart';

/// Interface-facing models, so screens never import the source layer (MAI-01).
class Programme {
  const Programme({required this.title, required this.start, required this.end, this.description});

  final String title;
  final DateTime start;
  final DateTime end;
  final String? description;

  bool isOnAt(DateTime t) => !t.isBefore(start) && t.isBefore(end);

  double progressAt(DateTime t) {
    final total = end.difference(start).inSeconds;
    if (total <= 0) return 0;
    return (t.difference(start).inSeconds / total).clamp(0.0, 1.0);
  }
}

class EpisodeItem {
  const EpisodeItem({
    required this.key,
    required this.season,
    required this.number,
    required this.title,
    this.durationSeconds,
    this.extension,
    this.plot,
    this.image,
    this.streamUrl,
  });

  final String key;
  final int season;
  final int number;
  final String title;
  final int? durationSeconds;
  final String? extension;
  final String? plot;
  final String? image;
  final String? streamUrl;
}

class SeriesDetails {
  const SeriesDetails({required this.episodes, this.plot, this.cast, this.genre, this.backdrop});

  final List<EpisodeItem> episodes;
  final String? plot;
  final String? cast;
  final String? genre;
  final String? backdrop;

  List<int> get seasons => episodes.map((e) => e.season).toSet().toList()..sort();
}

class MovieDetails {
  const MovieDetails({this.plot, this.cast, this.director, this.genre, this.durationSeconds, this.releaseDate, this.rating, this.backdrop});

  final String? plot;
  final String? cast;
  final String? director;
  final String? genre;
  final int? durationSeconds;
  final String? releaseDate;
  final double? rating;
  final String? backdrop;
}

/// A resolved stream: the URL plus the HTTP headers some servers require (CPT-11).
class PlayableStream {
  const PlayableStream(this.url, {this.headers = const {}});

  final String url;
  final Map<String, String> headers;
}

class ContentService {
  ContentService(this.db, this.accounts);

  final AppDatabase db;
  final AccountService accounts;

  final _epgCache = <String, ({DateTime fetchedAt, List<Programme> items})>{};
  final _seriesCache = <String, SeriesDetails>{};

  Map<String, String> _headers(AccountRow a) => {
        if (a.userAgent != null)
          'User-Agent': a.userAgent!
        else if (a.kind == AccountKind.xtream.index)
          'User-Agent': XtreamClient.defaultUserAgent,
      };

  Future<PlayableStream> channelStream(AccountRow account, ChannelRow channel) async {
    if (channel.streamUrl != null) return PlayableStream(channel.streamUrl!, headers: _headers(account));
    final client = await accounts.xtreamClient(account);
    if (client == null) throw const SourceFailure(SourceFailureKind.invalidCredentials);
    return PlayableStream(client.urls.live(channel.externalId), headers: _headers(account));
  }

  Future<PlayableStream> movieStream(AccountRow account, MovieRow movie) async {
    if (movie.streamUrl != null) return PlayableStream(movie.streamUrl!, headers: _headers(account));
    final client = await accounts.xtreamClient(account);
    if (client == null) throw const SourceFailure(SourceFailureKind.invalidCredentials);
    return PlayableStream(client.urls.movie(movie.externalId, movie.extension), headers: _headers(account));
  }

  Future<PlayableStream> episodeStream(AccountRow account, EpisodeItem episode) async {
    if (episode.streamUrl != null) return PlayableStream(episode.streamUrl!, headers: _headers(account));
    final client = await accounts.xtreamClient(account);
    if (client == null) throw const SourceFailure(SourceFailureKind.invalidCredentials);
    return PlayableStream(client.urls.episode(episode.key, episode.extension), headers: _headers(account));
  }

  /// Seasons and episodes, loaded when the page opens (SER-02).
  Future<SeriesDetails> seriesDetails(AccountRow account, SeriesRow series) async {
    final cacheKey = '${account.id}|${series.externalId}';
    final cached = _seriesCache[cacheKey];
    if (cached != null) return cached;

    SeriesDetails details;
    if (account.kind == AccountKind.m3u.index) {
      final rows = await db.episodesOf(account.id, series.externalId);
      details = SeriesDetails(
        plot: series.plot,
        genre: series.genre,
        episodes: [
          for (final e in rows)
            EpisodeItem(
              key: e.externalId,
              season: e.season,
              number: e.number,
              title: e.title,
              extension: e.extension,
              image: e.image,
              streamUrl: e.streamUrl,
            ),
        ],
      );
    } else {
      final client = await accounts.xtreamClient(account);
      if (client == null) throw const SourceFailure(SourceFailureKind.invalidCredentials);
      final d = await client.seriesInfo(series.externalId);
      details = SeriesDetails(
        plot: d.plot ?? series.plot,
        cast: d.cast,
        genre: d.genre ?? series.genre,
        backdrop: d.backdrop,
        episodes: [for (final e in d.episodes) _episode(e)],
      );
    }
    _seriesCache[cacheKey] = details;
    return details;
  }

  EpisodeItem _episode(SourceEpisode e) => EpisodeItem(
        key: e.externalId,
        season: e.season,
        number: e.number,
        title: e.title,
        durationSeconds: e.durationSeconds,
        extension: e.extension,
        plot: e.plot,
        image: e.image,
        streamUrl: e.streamUrl,
      );

  Future<MovieDetails> movieDetails(AccountRow account, MovieRow movie) async {
    final fallback = MovieDetails(plot: movie.plot, durationSeconds: movie.durationSeconds, rating: movie.rating);
    if (account.kind != AccountKind.xtream.index) return fallback;
    final client = await accounts.xtreamClient(account);
    if (client == null) return fallback;
    try {
      final d = await client.vodInfo(movie.externalId);
      return MovieDetails(
        plot: d.plot ?? movie.plot,
        cast: d.cast,
        director: d.director,
        genre: d.genre,
        durationSeconds: d.durationSeconds ?? movie.durationSeconds,
        releaseDate: d.releaseDate,
        rating: d.rating ?? movie.rating,
        backdrop: d.backdrop,
      );
    } on SourceFailure {
      return fallback;
    }
  }

  /// Programmes that need no request: already known, or that cannot exist.
  /// They are kept as long as they tell what is on and what comes next.
  List<Programme>? keptProgrammes(AccountRow account, ChannelRow channel) {
    if (account.kind != AccountKind.xtream.index) return const [];
    final cached = _epgCache['${account.id}|${channel.externalId}'];
    if (cached == null) return null;
    final now = DateTime.now();
    final age = now.difference(cached.fetchedAt);
    final upcoming = cached.items.where((p) => p.end.isAfter(now)).toList();
    final fresh = cached.items.isEmpty
        ? age < const Duration(hours: 1)
        : age < const Duration(minutes: 15) || upcoming.length >= 2 && age < const Duration(hours: 6);
    return fresh ? upcoming : null;
  }

  /// Current and upcoming programmes of a channel (EPG-01, EPG-02).
  Future<List<Programme>> programmes(AccountRow account, ChannelRow channel) async {
    final kept = keptProgrammes(account, channel);
    if (kept != null) return kept;
    final key = '${account.id}|${channel.externalId}';
    final cached = _epgCache[key];
    final now = DateTime.now();
    final client = await accounts.xtreamClient(account);
    if (client == null) return const [];
    try {
      final list = await client.shortEpg(channel.externalId);
      final items = [
        for (final p in list)
          Programme(title: p.title, start: p.start.toLocal(), end: p.end.toLocal(), description: p.description),
      ].where((p) => p.end.isAfter(now)).toList();
      _epgCache[key] = (fetchedAt: now, items: items);
      return items;
    } on SourceFailure {
      return cached?.items ?? const [];
    }
  }

  void clearCaches() {
    _epgCache.clear();
    _seriesCache.clear();
  }
}
