import 'package:flutter_test/flutter_test.dart';
import 'package:opliplayer/data/sources/m3u_parser.dart';
import 'package:opliplayer/data/sources/models.dart';

const _playlist = '''
#EXTM3U url-tvg="http://epg.example.com/guide.xml.gz" x-tvg-url="http://other"
#EXTINF:-1 tvg-id="tf1.fr" tvg-name="TF1" tvg-logo="http://logo/tf1.png" group-title="France, Généralistes" tvg-chno="1" catchup-days="7",TF1 HD
#EXTVLCOPT:http-user-agent=VLC
http://example.com/live/user/pass/1.ts
#EXTINF:-1 tvg-id="" tvg-logo="" group-title="France, Généralistes",France 2
http://example.com/live/user/pass/2.ts
#EXTINF:-1 group-title="Films Action",Mad Max (2015)
http://example.com/movie/user/pass/100.mkv
#EXTINF:-1 tvg-logo="http://img/show.jpg" group-title="Séries",Breaking Bad S01 E02 Cat's in the Bag
http://example.com/series/user/pass/200.mp4
#EXTINF:-1 group-title="Séries",Breaking Bad S01E01
http://example.com/series/user/pass/201.mp4
''';

void main() {
  const parser = M3uParser();

  test('reads the guide address from the header', () {
    expect(parser.parse(_playlist).epgUrl, 'http://epg.example.com/guide.xml.gz');
  });

  test('sorts entries into live, movies and series', () {
    final c = parser.parse(_playlist);
    expect(c.channels.map((e) => e.name), ['TF1 HD', 'France 2']);
    expect(c.movies.single.title, 'Mad Max (2015)');
    expect(c.movies.single.year, 2015);
    expect(c.movies.single.extension, 'mkv');
    expect(c.series.single.title, 'Breaking Bad');
    expect(c.episodes, hasLength(2));
    expect(c.skippedEntries, 0);
  });

  test('keeps quoted commas in attributes and reads channel fields', () {
    final tf1 = parser.parse(_playlist).channels.first;
    expect(tf1.epgId, 'tf1.fr');
    expect(tf1.logo, 'http://logo/tf1.png');
    expect(tf1.number, 1);
    expect(tf1.archiveDays, 7);
    expect(tf1.streamUrl, 'http://example.com/live/user/pass/1.ts');
  });

  test('empty attributes become null', () {
    final france2 = parser.parse(_playlist).channels[1];
    expect(france2.epgId, isNull);
    expect(france2.logo, isNull);
  });

  test('stable key combines tvg-id, name and group', () {
    final tf1 = parser.parse(_playlist).channels.first;
    expect(tf1.externalId, 'tf1.fr|TF1 HD|France, Généralistes');
  });

  test('episodes carry season, number and their series', () {
    final c = parser.parse(_playlist);
    final ep = c.episodes.first;
    expect(ep.season, 1);
    expect(ep.number, 2);
    expect(ep.title, "Cat's in the Bag");
    expect(ep.seriesId, c.series.single.externalId);
  });

  test('categories are created once per kind and group', () {
    final cats = parser.parse(_playlist).categories;
    expect(cats.where((c) => c.kind == ContentKind.live).single.name, 'France, Généralistes');
    expect(cats.where((c) => c.kind == ContentKind.movie).single.name, 'Films Action');
    expect(cats.where((c) => c.kind == ContentKind.series).single.name, 'Séries');
  });

  test('tolerates a malformed list and counts the ignored lines (SYN-07)', () {
    const broken = '''
#EXTM3U
#EXTINF:-1 group-title="News",
http://example.com/no-name.ts
#EXTINF:-1 group-title="News",Channel without url
#EXTINF:-1 group-title="News",Good Channel
http://example.com/good.ts
not-a-url
#EXTINF:-1,Last without url
''';
    final c = parser.parse(broken);
    expect(c.channels.map((e) => e.name), ['Good Channel']);
    expect(c.skippedEntries, 4);
  });

  test('handles Windows line endings and missing group', () {
    final c = parser.parse('#EXTM3U\r\n#EXTINF:-1,Solo\r\nhttp://x/solo.m3u8\r\n');
    expect(c.channels.single.name, 'Solo');
    expect(c.categories.single.name, 'Other');
  });

  test('duplicate entries get distinct keys', () {
    final c = parser.parse('#EXTM3U\n#EXTINF:-1,A\nhttp://x/1.ts\n#EXTINF:-1,A\nhttp://x/2.ts\n');
    expect(c.channels.map((e) => e.externalId).toSet(), hasLength(2));
  });

  test('a plain mp4 without episode pattern is a movie', () {
    final c = parser.parse('#EXTM3U\n#EXTINF:-1 group-title="VOD",Some Film\nhttp://x/a/film.mp4\n');
    expect(c.movies.single.title, 'Some Film');
  });

  test('parses 50 000 entries quickly (PER-05)', () {
    final buffer = StringBuffer('#EXTM3U\n');
    for (var i = 0; i < 50000; i++) {
      buffer
        ..writeln('#EXTINF:-1 tvg-id="c$i" tvg-logo="http://l/$i.png" group-title="G${i % 50}",Channel $i HD')
        ..writeln('http://example.com/live/u/p/$i.ts');
    }
    final sw = Stopwatch()..start();
    final c = parser.parse(buffer.toString());
    sw.stop();
    expect(c.channels, hasLength(50000));
    expect(sw.elapsed, lessThan(const Duration(seconds: 10)));
  });

  test('looksLikeM3u rejects an HTML page', () {
    expect(M3uParser.looksLikeM3u('<html>Error</html>'), isFalse);
    expect(M3uParser.looksLikeM3u('  #EXTM3U\n'), isTrue);
  });
}
