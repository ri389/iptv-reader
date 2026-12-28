import 'dart:convert';

import 'models.dart';

/// Tolerant converters from Xtream Codes JSON to source models (FIA-03).
///
/// Servers disagree on types: numbers arrive as strings, strings as numbers,
/// lists as maps. Any entry missing a required field is skipped and counted.
class XtreamParser {
  const XtreamParser();

  AccountStatus parseAccount(Object? json) {
    final root = _map(json);
    final user = _map(root?['user_info']);
    if (user == null) throw const FormatException('missing user_info');
    final auth = _int(user['auth']);
    final status = _str(user['status']);
    return AccountStatus(
      active: auth == 1 && (status == null || status.toLowerCase() == 'active'),
      status: status,
      expiresAt: _epoch(user['exp_date']),
      activeConnections: _int(user['active_cons']),
      maxConnections: _int(user['max_connections']),
    );
  }

  bool isAuthenticated(Object? json) => _int(_map(_map(json)?['user_info'])?['auth']) == 1;

  List<SourceCategory> parseCategories(Object? json, ContentKind kind) {
    final out = <SourceCategory>[];
    for (final item in _list(json)) {
      final m = _map(item);
      final id = _str(m?['category_id']);
      final name = _str(m?['category_name']);
      if (id == null || name == null) continue;
      out.add(SourceCategory(externalId: id, kind: kind, name: name, sortOrder: out.length));
    }
    return out;
  }

  ({List<SourceChannel> items, int skipped}) parseLiveStreams(Object? json) {
    final out = <SourceChannel>[];
    var skipped = 0;
    for (final item in _list(json)) {
      final m = _map(item);
      final id = _str(m?['stream_id']);
      final name = _str(m?['name']);
      if (m == null || id == null || name == null) {
        skipped++;
        continue;
      }
      final archive = _int(m['tv_archive']) == 1;
      out.add(SourceChannel(
        externalId: id,
        name: name,
        categoryId: _str(m['category_id']) ?? '0',
        sortOrder: out.length,
        number: _int(m['num']),
        logo: _url(m['stream_icon']),
        epgId: _str(m['epg_channel_id']),
        archiveDays: archive ? (_int(m['tv_archive_duration']) ?? 0) : 0,
      ));
    }
    return (items: out, skipped: skipped);
  }

  ({List<SourceMovie> items, int skipped}) parseVodStreams(Object? json) {
    final out = <SourceMovie>[];
    var skipped = 0;
    for (final item in _list(json)) {
      final m = _map(item);
      final id = _str(m?['stream_id']);
      final name = _str(m?['name']);
      if (m == null || id == null || name == null) {
        skipped++;
        continue;
      }
      out.add(SourceMovie(
        externalId: id,
        title: name,
        categoryId: _str(m['category_id']) ?? '0',
        sortOrder: out.length,
        poster: _url(m['stream_icon']),
        year: _int(m['year']) ?? _yearFrom(name),
        rating: _double(m['rating']),
        extension: _str(m['container_extension']),
        addedAt: _epoch(m['added']),
      ));
    }
    return (items: out, skipped: skipped);
  }

  ({List<SourceSeries> items, int skipped}) parseSeries(Object? json) {
    final out = <SourceSeries>[];
    var skipped = 0;
    for (final item in _list(json)) {
      final m = _map(item);
      final id = _str(m?['series_id']);
      final name = _str(m?['name']);
      if (m == null || id == null || name == null) {
        skipped++;
        continue;
      }
      out.add(SourceSeries(
        externalId: id,
        title: name,
        categoryId: _str(m['category_id']) ?? '0',
        sortOrder: out.length,
        poster: _url(m['cover']),
        plot: _str(m['plot']),
        genre: _str(m['genre']),
        year: _yearFromDate(_str(m['releaseDate']) ?? _str(m['release_date'])),
        rating: _double(m['rating']),
        addedAt: _epoch(m['last_modified']),
      ));
    }
    return (items: out, skipped: skipped);
  }

  SourceSeriesDetails parseSeriesInfo(Object? json) {
    final root = _map(json) ?? const {};
    final info = _map(root['info']) ?? const {};
    final episodes = <SourceEpisode>[];
    final raw = root['episodes'];
    final groups = <Object?>[];
    if (raw is Map) {
      groups.addAll(raw.values);
    } else if (raw is List) {
      groups.addAll(raw);
    }
    for (final group in groups) {
      final entries = group is List ? group : [group];
      for (final e in entries) {
        final m = _map(e);
        final id = _str(m?['id']);
        if (m == null || id == null) continue;
        final epInfo = _map(m['info']) ?? const {};
        final season = _int(m['season']) ?? _int(epInfo['season']) ?? 1;
        final number = _int(m['episode_num']) ?? 0;
        episodes.add(SourceEpisode(
          externalId: id,
          season: season,
          number: number,
          title: _str(m['title']) ?? 'S${season}E$number',
          durationSeconds: _int(epInfo['duration_secs']) ?? _durationFrom(_str(epInfo['duration'])),
          extension: _str(m['container_extension']),
          plot: _str(epInfo['plot']),
          image: _url(epInfo['movie_image']),
        ));
      }
    }
    episodes.sort((a, b) {
      final s = a.season.compareTo(b.season);
      return s != 0 ? s : a.number.compareTo(b.number);
    });
    return SourceSeriesDetails(
      episodes: episodes,
      plot: _str(info['plot']),
      cast: _str(info['cast']),
      genre: _str(info['genre']),
      backdrop: _firstUrl(info['backdrop_path']),
    );
  }

  SourceMovieDetails parseVodInfo(Object? json) {
    final info = _map(_map(json)?['info']) ?? const {};
    return SourceMovieDetails(
      plot: _str(info['plot']) ?? _str(info['description']),
      cast: _str(info['cast']) ?? _str(info['actors']),
      director: _str(info['director']),
      genre: _str(info['genre']),
      durationSeconds: _int(info['duration_secs']) ?? _durationFrom(_str(info['duration'])),
      releaseDate: _str(info['releasedate']) ?? _str(info['release_date']),
      rating: _double(info['rating']),
      backdrop: _firstUrl(info['backdrop_path']),
      trailer: _str(info['youtube_trailer']),
    );
  }

  List<SourceProgram> parseShortEpg(Object? json) {
    final out = <SourceProgram>[];
    for (final item in _list(_map(json)?['epg_listings'])) {
      final m = _map(item);
      if (m == null) continue;
      final start = _epoch(m['start_timestamp']) ?? _date(m['start']);
      final end = _epoch(m['stop_timestamp']) ?? _date(m['end']) ?? _date(m['stop']);
      final title = _maybeBase64(_str(m['title']));
      if (start == null || end == null || title == null) continue;
      out.add(SourceProgram(
        title: title,
        start: start,
        end: end,
        description: _maybeBase64(_str(m['description'])),
      ));
    }
    out.sort((a, b) => a.start.compareTo(b.start));
    return out;
  }

  // ---- tolerant primitives -------------------------------------------------

  static Map<String, Object?>? _map(Object? v) {
    if (v is Map) return v.map((k, value) => MapEntry(k.toString(), value));
    return null;
  }

  static List<Object?> _list(Object? v) {
    if (v is List) return v;
    if (v is Map) return v.values.toList();
    return const [];
  }

  static String? _str(Object? v) {
    if (v == null) return null;
    final s = v.toString().trim();
    return s.isEmpty || s == 'null' ? null : s;
  }

  static int? _int(Object? v) {
    if (v is int) return v;
    if (v is double) return v.round();
    if (v is bool) return v ? 1 : 0;
    final s = _str(v);
    if (s == null) return null;
    return int.tryParse(s) ?? double.tryParse(s)?.round();
  }

  static double? _double(Object? v) {
    if (v is num) return v.toDouble();
    final s = _str(v);
    if (s == null) return null;
    final d = double.tryParse(s.replaceAll(',', '.'));
    return d == null || d <= 0 ? null : d;
  }

  static DateTime? _epoch(Object? v) {
    final n = _int(v);
    if (n == null || n <= 0) return null;
    return DateTime.fromMillisecondsSinceEpoch(n * 1000, isUtc: true);
  }

  static DateTime? _date(Object? v) {
    final s = _str(v);
    if (s == null) return null;
    return DateTime.tryParse(s.replaceFirst(' ', 'T'));
  }

  static String? _url(Object? v) {
    final s = _str(v);
    if (s == null) return null;
    return s.startsWith('http') ? s : null;
  }

  static String? _firstUrl(Object? v) {
    if (v is List) {
      for (final e in v) {
        final u = _url(e);
        if (u != null) return u;
      }
      return null;
    }
    return _url(v);
  }

  static int? _durationFrom(String? hhmmss) {
    if (hhmmss == null) return null;
    final parts = hhmmss.split(':').map(int.tryParse).toList();
    if (parts.length != 3 || parts.any((p) => p == null)) return null;
    return parts[0]! * 3600 + parts[1]! * 60 + parts[2]!;
  }

  static int? _yearFrom(String title) {
    final m = RegExp(r'[\(\[\s\-](19\d\d|20\d\d)[\)\]\s]*$').firstMatch(title);
    return m == null ? null : int.parse(m.group(1)!);
  }

  static int? _yearFromDate(String? date) {
    if (date == null) return null;
    final m = RegExp(r'(19\d\d|20\d\d)').firstMatch(date);
    return m == null ? null : int.parse(m.group(1)!);
  }

  static final _base64 = RegExp(r'^[A-Za-z0-9+/]+={0,2}$');

  /// Xtream encodes EPG text in base64 on most servers, but not all.
  static String? _maybeBase64(String? s) {
    if (s == null) return null;
    if (s.length % 4 == 0 && _base64.hasMatch(s)) {
      try {
        return utf8.decode(base64.decode(s)).trim();
      } on FormatException {
        return s;
      }
    }
    return s;
  }
}
