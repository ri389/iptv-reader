import 'content_rules.dart';
import 'models.dart';

/// Parses an extended M3U playlist into a [SourceCatalog].
///
/// Tolerant by design (SYN-07): a malformed entry is skipped and counted,
/// never thrown. Runs fine inside an isolate (no Flutter imports).
class M3uParser {
  const M3uParser();

  static final _attribute = RegExp(r'([\w\-]+)="([^"]*)"');
  static final _vodExtensions = {'mp4', 'mkv', 'avi', 'mov', 'wmv', 'flv', 'webm', 'm4v', 'mpg', 'mpeg'};

  SourceCatalog parse(String content) {
    final lines = content.split(RegExp(r'\r?\n'));
    String? epgUrl;
    var skipped = 0;

    final categories = <String, SourceCategory>{};
    final channels = <SourceChannel>[];
    final movies = <SourceMovie>[];
    final seriesById = <String, SourceSeries>{};
    final episodes = <SourceEpisode>[];
    final seenKeys = <String>{};
    final episodeCounts = <String, int>{};

    _Extinf? pending;
    String? pendingGroup;
    var discardNextUrl = false;

    String categoryFor(ContentKind kind, String group) {
      final id = '${kind.name}:$group';
      categories.putIfAbsent(
        id,
        () => SourceCategory(externalId: id, kind: kind, name: group, sortOrder: categories.length),
      );
      return id;
    }

    String uniqueKey(String base) {
      var key = base;
      var i = 2;
      while (!seenKeys.add(key)) {
        key = '$base#${i++}';
      }
      return key;
    }

    for (var raw in lines) {
      final line = raw.trim();
      if (line.isEmpty) continue;

      if (line.startsWith('#EXTM3U')) {
        final attrs = _attributes(line);
        epgUrl ??= attrs['url-tvg'] ?? attrs['x-tvg-url'] ?? attrs['tvg-url'];
        if (epgUrl != null && epgUrl.contains(',')) epgUrl = epgUrl.split(',').first.trim();
        continue;
      }
      if (line.startsWith('#EXTINF')) {
        if (pending != null) skipped++; // previous entry had no URL
        pending = _parseExtinf(line);
        pendingGroup = null;
        if (pending == null) {
          skipped++;
          discardNextUrl = true; // its URL belongs to an entry already counted
        } else {
          discardNextUrl = false;
        }
        continue;
      }
      if (line.startsWith('#EXTGRP:')) {
        pendingGroup = line.substring(8).trim();
        continue;
      }
      if (line.startsWith('#')) continue; // #EXTVLCOPT, #KODIPROP and others

      // A URL line.
      final entry = pending;
      pending = null;
      if (discardNextUrl) {
        discardNextUrl = false;
        continue;
      }
      if (entry == null || !_isUrl(line)) {
        skipped++;
        continue;
      }

      final group = _cleanGroup(entry.attrs['group-title'] ?? pendingGroup);
      final kind = _classify(line, group, entry.name);
      final tvgId = entry.attrs['tvg-id'];
      final logo = _emptyToNull(entry.attrs['tvg-logo']);

      switch (kind) {
        case ContentKind.live:
          final catId = categoryFor(ContentKind.live, group);
          channels.add(SourceChannel(
            externalId: uniqueKey('${tvgId ?? ''}|${entry.name}|$group'),
            name: entry.name,
            categoryId: catId,
            sortOrder: channels.length,
            number: int.tryParse(entry.attrs['tvg-chno'] ?? entry.attrs['channel-number'] ?? ''),
            logo: logo,
            epgId: _emptyToNull(tvgId),
            archiveDays: int.tryParse(entry.attrs['catchup-days'] ?? entry.attrs['tvg-rec'] ?? '') ?? 0,
            streamUrl: line,
          ));
        case ContentKind.movie:
          final catId = categoryFor(ContentKind.movie, group);
          movies.add(SourceMovie(
            externalId: uniqueKey('${tvgId ?? ''}|${entry.name}|$group'),
            title: entry.name,
            categoryId: catId,
            sortOrder: movies.length,
            poster: logo,
            year: _yearFrom(entry.name),
            extension: _extension(line),
            streamUrl: line,
          ));
        case ContentKind.series || ContentKind.episode:
          final parsed = parseEpisodeName(entry.name);
          final catId = categoryFor(ContentKind.series, group);
          final show = parsed?.show ?? entry.name;
          final seriesId = 'm3u-series|$show|$group';
          seriesById.putIfAbsent(
            seriesId,
            () => SourceSeries(
              externalId: seriesId,
              title: show,
              categoryId: catId,
              sortOrder: seriesById.length,
              poster: logo,
            ),
          );
          episodes.add(SourceEpisode(
            externalId: uniqueKey('${entry.name}|$group'),
            seriesId: seriesId,
            season: parsed?.season ?? 1,
            number: parsed?.episode ?? (episodeCounts[seriesId] = (episodeCounts[seriesId] ?? 0) + 1),
            title: parsed == null || parsed.rest.isEmpty ? entry.name : parsed.rest,
            extension: _extension(line),
            image: logo,
            streamUrl: line,
          ));
      }
    }
    if (pending != null) skipped++;

    return SourceCatalog(
      categories: categories.values.toList(),
      channels: channels,
      movies: movies,
      series: seriesById.values.toList(),
      episodes: episodes,
      skippedEntries: skipped,
      epgUrl: epgUrl,
    );
  }

  /// True when the content looks like an M3U playlist at all.
  static bool looksLikeM3u(String content) {
    final start = content.trimLeft();
    return start.startsWith('#EXTM3U') || start.contains('#EXTINF');
  }

  _Extinf? _parseExtinf(String line) {
    // Find the comma that separates attributes from the display name,
    // ignoring commas inside quoted attribute values.
    var inQuotes = false;
    var commaIndex = -1;
    for (var i = 8; i < line.length; i++) {
      final c = line[i];
      if (c == '"') inQuotes = !inQuotes;
      if (c == ',' && !inQuotes) {
        commaIndex = i;
        break;
      }
    }
    final head = commaIndex == -1 ? line : line.substring(0, commaIndex);
    final attrs = _attributes(head);
    var name = commaIndex == -1 ? '' : line.substring(commaIndex + 1).trim();
    if (name.isEmpty) name = attrs['tvg-name']?.trim() ?? '';
    if (name.isEmpty) return null;
    return _Extinf(name, attrs);
  }

  Map<String, String> _attributes(String text) {
    final map = <String, String>{};
    for (final m in _attribute.allMatches(text)) {
      map[m.group(1)!.toLowerCase()] = m.group(2)!.trim();
    }
    return map;
  }

  ContentKind _classify(String url, String group, String name) {
    final path = Uri.tryParse(url)?.path.toLowerCase() ?? url.toLowerCase();
    if (path.contains('/series/')) return ContentKind.series;
    if (path.contains('/movie/')) return ContentKind.movie;
    if (path.contains('/live/')) return ContentKind.live;
    final ext = _extension(url);
    if (ext != null && _vodExtensions.contains(ext)) {
      return parseEpisodeName(name) != null ? ContentKind.series : ContentKind.movie;
    }
    final g = group.toLowerCase();
    if (RegExp(r'\b(series|séries|serie|tv shows)\b').hasMatch(g) && parseEpisodeName(name) != null) {
      return ContentKind.series;
    }
    return ContentKind.live;
  }

  static String? _extension(String url) {
    final path = Uri.tryParse(url)?.path ?? url;
    final dot = path.lastIndexOf('.');
    final slash = path.lastIndexOf('/');
    if (dot == -1 || dot < slash) return null;
    final ext = path.substring(dot + 1).toLowerCase();
    return ext.isEmpty || ext.length > 5 ? null : ext;
  }

  static int? _yearFrom(String title) {
    final m = RegExp(r'[\(\[\s\-](19\d\d|20\d\d)[\)\]\s]*$').firstMatch(title);
    return m == null ? null : int.parse(m.group(1)!);
  }

  static bool _isUrl(String line) {
    final lower = line.toLowerCase();
    return lower.startsWith('http://') ||
        lower.startsWith('https://') ||
        lower.startsWith('rtmp://') ||
        lower.startsWith('rtsp://') ||
        lower.startsWith('udp://') ||
        lower.startsWith('rtp://');
  }

  static String _cleanGroup(String? group) {
    final g = group?.trim() ?? '';
    return g.isEmpty ? 'Other' : g;
  }

  static String? _emptyToNull(String? value) => value == null || value.trim().isEmpty ? null : value.trim();
}

class _Extinf {
  _Extinf(this.name, this.attrs);
  final String name;
  final Map<String, String> attrs;
}
