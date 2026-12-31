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
  const PlayableStream(this.url, {this.headers = const {}, this.local = false});

  final String url;
  final Map<String, String> headers;

  /// A file of this device: no connection of the account is used.
  final bool local;
}

class ContentService {
  ContentService(this.db, this.accounts);

  final AppDatabase db;
  final AccountService accounts;

  /// Finds the file of a downloaded film or episode (TEL-03).
  Future<String?> Function(int accountId, ContentKind kind, String key)? localFile;

  Future<PlayableStream?> _downloaded(AccountRow a, ContentKind kind, String key) async {
    final path = await localFile?.call(a.id, kind, key);
    return path == null ? null : PlayableStream(path, local: true);
  }

  final _epgCache = <String, ({DateTime fetchedAt, List<Programme> items})>{};
  final _seriesCache = <String, SeriesDetails>{};

  Map<String, String> _headers(AccountRow a) => {
        if (a.userAgent != null)
          'User-Agent': a.userAgent!
        else if (a.kind == AccountKind.xtream.index)
          'User-Agent': XtreamClient.defaultUserAgent,
      };

  /// Address of an M3U entry, encrypted in the database (SEC-01).
  Future<PlayableStream> _sealed(String value, AccountRow account) async {
    final url = await accounts.vault.open(value);
    if (url == null) throw const SourceFailure(SourceFailureKind.invalidList, 'sealed address');
    return PlayableStream(url, headers: _headers(account));
  }

  Future<PlayableStream> channelStream(AccountRow account, ChannelRow channel) async {
    if (channel.streamUrl != null) return _sealed(channel.streamUrl!, account);
    final client = await accounts.xtreamClient(account);
    if (client == null) throw const SourceFailure(SourceFailureKind.invalidCredentials);
    return PlayableStream(client.urls.live(channel.externalId), headers: _headers(account));
  }

  /// [remote] ignores the downloaded file, which other apps cannot read.
  Future<PlayableStream> movieStream(AccountRow account, MovieRow movie, {bool remote = false}) async {
    final file = remote ? null : await _downloaded(account, ContentKind.movie, movie.externalId);
    if (file != null) return file;
    if (movie.streamUrl != null) return _sealed(movie.streamUrl!, account);
    final client = await accounts.xtreamClient(account);
    if (client == null) throw const SourceFailure(SourceFailureKind.invalidCredentials);
    return PlayableStream(client.urls.movie(movie.externalId, movie.extension), headers: _headers(account));
  }

  Future<PlayableStream> episodeStream(AccountRow account, EpisodeItem episode, {bool remote = false}) async {
    final file = remote ? null : await _downloaded(account, ContentKind.episode, episode.key);
    if (file != null) return file;
    if (episode.streamUrl != null) return _sealed(episode.streamUrl!, account);
    final client = await accounts.xtreamClient(account);
    if (client == null) throw const SourceFailure(SourceFailureKind.invalidCredentials);
    return PlayableStream(client.urls.episode(episode.key, episode.extension), headers: _headers(account));
  }

  /// What to download for [d]; null when the provider no longer has it.
  Future<PlayableStream?> downloadStream(AccountRow account, DownloadRow d) async {
    final movie = d.kind == ContentKind.movie.index;
    if (account.kind == AccountKind.m3u.index) {
      final sealed = movie
          ? (await db.movieByKey(account.id, d.stableKey))?.streamUrl
          : (await db.episodeByKey(account.id, d.stableKey))?.streamUrl;
      return sealed == null ? null : _sealed(sealed, account);
    }
    final client = await accounts.xtreamClient(account);
    if (client == null) throw const SourceFailure(SourceFailureKind.invalidCredentials);
    return PlayableStream(
      movie ? client.urls.movie(d.stableKey, d.extension) : client.urls.episode(d.stableKey, d.extension),
      headers: _headers(account),
    );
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

  /// The coming hours of a channel, to choose what to be reminded of.
  Future<List<Programme>> schedule(AccountRow account, ChannelRow channel) async {
    if (account.kind != AccountKind.xtream.index) return const [];
    final client = await accounts.xtreamClient(account);
    if (client == null) return const [];
    try {
      final now = DateTime.now();
      return [
        for (final p in await client.shortEpg(channel.externalId, limit: 24))
          Programme(title: p.title, start: p.start.toLocal(), end: p.end.toLocal(), description: p.description),
      ].where((p) => p.end.isAfter(now)).toList();
    } on SourceFailure {
      return programmes(account, channel);
    }
  }

  void clearCaches() {
    _epgCache.clear();
    _seriesCache.clear();
  }
}
