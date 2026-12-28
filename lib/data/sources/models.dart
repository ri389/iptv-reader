/// Plain data returned by the source layer (layer 1).
///
/// These classes never depend on Flutter or on the database, so they can be
/// produced inside a background isolate and tested in isolation.
library;

enum ContentKind { live, movie, series }

enum AccountKind { xtream, m3u }

class SourceCategory {
  const SourceCategory({
    required this.externalId,
    required this.kind,
    required this.name,
    required this.sortOrder,
  });

  final String externalId;
  final ContentKind kind;
  final String name;
  final int sortOrder;
}

class SourceChannel {
  const SourceChannel({
    required this.externalId,
    required this.name,
    required this.categoryId,
    required this.sortOrder,
    this.number,
    this.logo,
    this.epgId,
    this.archiveDays = 0,
    this.streamUrl,
  });

  final String externalId;
  final String name;
  final String categoryId;
  final int sortOrder;
  final int? number;
  final String? logo;
  final String? epgId;
  final int archiveDays;

  /// Direct URL, only for M3U sources. Xtream URLs are rebuilt at play time.
  final String? streamUrl;
}

class SourceMovie {
  const SourceMovie({
    required this.externalId,
    required this.title,
    required this.categoryId,
    required this.sortOrder,
    this.poster,
    this.year,
    this.rating,
    this.durationSeconds,
    this.plot,
    this.extension,
    this.addedAt,
    this.streamUrl,
  });

  final String externalId;
  final String title;
  final String categoryId;
  final int sortOrder;
  final String? poster;
  final int? year;
  final double? rating;
  final int? durationSeconds;
  final String? plot;
  final String? extension;
  final DateTime? addedAt;
  final String? streamUrl;
}

class SourceSeries {
  const SourceSeries({
    required this.externalId,
    required this.title,
    required this.categoryId,
    required this.sortOrder,
    this.poster,
    this.plot,
    this.genre,
    this.year,
    this.rating,
    this.addedAt,
  });

  final String externalId;
  final String title;
  final String categoryId;
  final int sortOrder;
  final String? poster;
  final String? plot;
  final String? genre;
  final int? year;
  final double? rating;
  final DateTime? addedAt;
}

class SourceEpisode {
  const SourceEpisode({
    required this.externalId,
    required this.season,
    required this.number,
    required this.title,
    this.durationSeconds,
    this.extension,
    this.plot,
    this.image,
    this.streamUrl,
    this.seriesId,
  });

  final String externalId;

  /// Series this episode belongs to. Only set by M3U sources, whose episodes
  /// are stored with the catalog; Xtream episodes are fetched on demand.
  final String? seriesId;
  final int season;
  final int number;
  final String title;
  final int? durationSeconds;
  final String? extension;
  final String? plot;
  final String? image;
  final String? streamUrl;
}

class SourceMovieDetails {
  const SourceMovieDetails({
    this.plot,
    this.cast,
    this.director,
    this.genre,
    this.durationSeconds,
    this.releaseDate,
    this.rating,
    this.backdrop,
    this.trailer,
  });

  final String? plot;
  final String? cast;
  final String? director;
  final String? genre;
  final int? durationSeconds;
  final String? releaseDate;
  final double? rating;
  final String? backdrop;
  final String? trailer;
}

class SourceSeriesDetails {
  const SourceSeriesDetails({
    required this.episodes,
    this.plot,
    this.cast,
    this.genre,
    this.backdrop,
  });

  /// Episodes sorted by season then number.
  final List<SourceEpisode> episodes;
  final String? plot;
  final String? cast;
  final String? genre;
  final String? backdrop;
}

class SourceProgram {
  const SourceProgram({
    required this.title,
    required this.start,
    required this.end,
    this.description,
  });

  final String title;
  final DateTime start;
  final DateTime end;
  final String? description;
}

class AccountStatus {
  const AccountStatus({
    required this.active,
    this.status,
    this.expiresAt,
    this.activeConnections,
    this.maxConnections,
  });

  final bool active;
  final String? status;
  final DateTime? expiresAt;
  final int? activeConnections;
  final int? maxConnections;
}

/// Everything one synchronisation produces.
class SourceCatalog {
  const SourceCatalog({
    this.categories = const [],
    this.channels = const [],
    this.movies = const [],
    this.series = const [],
    this.episodes = const [],
    this.skippedEntries = 0,
    this.epgUrl,
  });

  final List<SourceCategory> categories;
  final List<SourceChannel> channels;
  final List<SourceMovie> movies;
  final List<SourceSeries> series;

  /// M3U episodes only, each with [SourceEpisode.seriesId] set.
  final List<SourceEpisode> episodes;

  /// Lines or entries ignored because they were malformed (SYN-07).
  final int skippedEntries;
  final String? epgUrl;

  int get totalEntries => channels.length + movies.length + series.length;
}
