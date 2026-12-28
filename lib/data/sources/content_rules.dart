/// Pure text rules shared by the parsers and the catalog.
library;

const _accents = {
  'à': 'a', 'á': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a', 'æ': 'ae',
  'ç': 'c',
  'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e',
  'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i',
  'ñ': 'n',
  'ò': 'o', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o', 'ø': 'o', 'œ': 'oe',
  'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u',
  'ý': 'y', 'ÿ': 'y',
  'ß': 'ss',
};

/// Lower case, accents removed, spaces collapsed (RCH-02).
String normalizeForSearch(String input) {
  final lower = input.toLowerCase();
  final buffer = StringBuffer();
  for (final rune in lower.runes) {
    final char = String.fromCharCode(rune);
    buffer.write(_accents[char] ?? char);
  }
  return buffer.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}

final _adultPattern = RegExp(
  r'(adult|xxx|porn|18\s*\+|\+\s*18|for adults|erotic|hot\s*tv)',
  caseSensitive: false,
);

/// Categories locked by default by parental control (PAR-02).
bool looksAdult(String categoryName) => _adultPattern.hasMatch(categoryName);

final _qualityToken = RegExp(
  r'\b(sd|hd|fhd|uhd|hq|lq|4k|8k|hevc|h\.?265|h\.?264|50\s?fps|60\s?fps|1080p?|720p?|2160p?|backup|alt)\b',
  caseSensitive: false,
);
final _countryPrefix = RegExp(r'^\s*[a-z]{2,3}\s*[:|]\s*', caseSensitive: false);
final _brackets = RegExp(r'[\[\(][^\]\)]*[\]\)]');
final _symbols = RegExp(r'[^a-z0-9+ ]');

/// Key that groups SD, HD, FHD and 4K variants of a channel (DIR-09).
String channelVariantKey(String name) {
  var key = normalizeForSearch(name);
  key = key.replaceFirst(_countryPrefix, '');
  key = key.replaceAll(_brackets, ' ');
  key = key.replaceAll(_qualityToken, ' ');
  key = key.replaceAll(_symbols, ' ');
  key = key.replaceAll(RegExp(r'\s+'), ' ').trim();
  return key.isEmpty ? normalizeForSearch(name) : key;
}

/// Ranks a variant so the best quality comes first.
int channelQualityRank(String name) {
  final n = name.toLowerCase();
  if (RegExp(r'\b(4k|uhd|2160p?)\b').hasMatch(n)) return 4;
  if (RegExp(r'\b(fhd|1080p?)\b').hasMatch(n)) return 3;
  if (RegExp(r'\b(hd|720p?)\b').hasMatch(n)) return 2;
  if (RegExp(r'\bsd\b').hasMatch(n)) return 1;
  return 0;
}

final episodePattern = RegExp(
  r'^(.*?)[\s._\-]*\bS(\d{1,3})[\s._\-]*E(\d{1,4})\b(.*)$',
  caseSensitive: false,
);

/// Splits "Show Name S01 E02 Title" into its parts, or returns null.
({String show, int season, int episode, String rest})? parseEpisodeName(String name) {
  final m = episodePattern.firstMatch(name.trim());
  if (m == null) return null;
  final show = m.group(1)!.replaceAll(RegExp(r'[\s._\-|:]+$'), '').trim();
  if (show.isEmpty) return null;
  return (
    show: show,
    season: int.parse(m.group(2)!),
    episode: int.parse(m.group(3)!),
    rest: m.group(4)!.replaceAll(RegExp(r'^[\s._\-|:]+'), '').trim(),
  );
}

/// Masks credentials in URLs before logging (SEC-02).
String maskUrl(String url) {
  var masked = url.replaceAllMapped(
    RegExp(r'([?&](username|password|user|pass|token)=)[^&]*', caseSensitive: false),
    (m) => '${m.group(1)}***',
  );
  masked = masked.replaceAllMapped(
    RegExp(r'/(live|movie|series|timeshift)/[^/]+/[^/]+/'),
    (m) => '/${m.group(1)}/***/***/',
  );
  masked = masked.replaceAllMapped(RegExp(r'//[^/@]+@'), (m) => '//***@');
  return masked;
}
