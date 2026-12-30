/// A catalog name split into the provider's leading tag and the real title.
///
/// Providers prefix names with a language, country or bouquet marker:
/// "|FR| CANAL+ FOOT", "FR - Footloose (2011)", "C+ RÉU| TF1 HD",
/// "|EN| ✪ DramaBite". The tag is shown as a small badge so the title keeps
/// the room it needs.
typedef DisplayName = ({String? tag, String title});

// "|FR| …", "[FR] …", "(FR) …"
final _boxed = RegExp(r'^\s*[|\[(]\s*([^|\[\]()]{1,10}?)\s*[|\])]\s*');
// "C+ RÉU| …", "FR | …"
final _piped = RegExp(r'^\s*([^\s|][^|]{0,9}?)\s*\|\s*');
// "FR: …" (upper-case code only, so "Mission: Impossible" stays whole)
final _coloned = RegExp(r'^\s*([A-Z]{2,4})\s*:\s+');
// "FR - …", "VOSTFR - …"
final _dashed = RegExp(r'^\s*([A-Z]{2,6}(?:\+)?)\s+[-–]\s+');
// Decorative symbols providers put around names.
final _ornaments = RegExp(r'^[\s✪★☆●•◆♦▶►|\-–:]+|[\s✪★☆●•◆♦◀◄|\-–:]+$');

DisplayName splitDisplayName(String raw) {
  for (final pattern in [_boxed, _piped, _coloned, _dashed]) {
    final m = pattern.firstMatch(raw);
    if (m == null) continue;
    final title = raw.substring(m.end).replaceAll(_ornaments, '').trim();
    final tag = m.group(1)!.trim();
    if (title.isEmpty || tag.isEmpty) break;
    return (tag: tag, title: title);
  }
  final title = raw.replaceAll(_ornaments, '').trim();
  return (tag: null, title: title.isEmpty ? raw.trim() : title);
}

/// Episode names often repeat the series name ("Broke to Billionaire -
/// S01E03"); what is left after removing it is shown, else the code.
String episodeTitle(String title, String seriesTitle, String code) {
  final series = splitDisplayName(seriesTitle).title.toLowerCase();
  var t = splitDisplayName(title).title;
  if (series.isNotEmpty && t.toLowerCase().startsWith(series)) {
    t = t.substring(series.length);
  }
  t = t
      .replaceAll(RegExp(r'^[\s\-–:|.]+'), '')
      .replaceAll(RegExp(r'^S\d+\s*E\d+[\s\-–:|.]*', caseSensitive: false), '')
      .trim();
  return t.isEmpty ? code : t;
}
