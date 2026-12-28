import 'package:flutter_test/flutter_test.dart';
import 'package:opliplayer/data/sources/content_rules.dart';

void main() {
  test('search ignores accents and case (RCH-02)', () {
    expect(normalizeForSearch('  Éléphant   ROSE '), 'elephant rose');
    expect(normalizeForSearch('Œuvre Çà'), 'oeuvre ca');
  });

  test('adult categories are detected (PAR-02)', () {
    expect(looksAdult('XXX Adults'), isTrue);
    expect(looksAdult('FR | +18'), isTrue);
    expect(looksAdult('Sport'), isFalse);
    expect(looksAdult('Documentaires'), isFalse);
  });

  test('variants of a channel share one key (DIR-09)', () {
    final keys = ['FR: TF1 HD', 'FR: TF1 FHD', 'TF1 4K', 'TF1 (SD)', 'tf1'].map(channelVariantKey).toSet();
    expect(keys, {'tf1'});
    expect(channelVariantKey('Canal+ Sport HD'), 'canal+ sport');
    expect(channelVariantKey('M6'), isNot(channelVariantKey('W9')));
  });

  test('quality ranks order variants', () {
    expect(channelQualityRank('TF1 4K'), greaterThan(channelQualityRank('TF1 FHD')));
    expect(channelQualityRank('TF1 FHD'), greaterThan(channelQualityRank('TF1 HD')));
    expect(channelQualityRank('TF1 HD'), greaterThan(channelQualityRank('TF1 SD')));
  });

  test('episode names are split', () {
    final e = parseEpisodeName('The Office (US) S03E12 - Traveling Salesmen')!;
    expect(e.show, 'The Office (US)');
    expect(e.season, 3);
    expect(e.episode, 12);
    expect(e.rest, 'Traveling Salesmen');
    expect(parseEpisodeName('Just a film'), isNull);
  });

  test('credentials are masked in urls (SEC-02)', () {
    expect(maskUrl('http://h/live/user/secret/1.ts'), 'http://h/live/***/***/1.ts');
    expect(maskUrl('http://h/get.php?username=u&password=p&type=m3u'),
        'http://h/get.php?username=***&password=***&type=m3u');
    expect(maskUrl('http://user:pw@h/list.m3u'), 'http://***@h/list.m3u');
  });
}
