import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:opliplayer/data/sources/models.dart';
import 'package:opliplayer/data/sources/xtream_client.dart';
import 'package:opliplayer/data/sources/xtream_parser.dart';

void main() {
  const parser = XtreamParser();

  group('account', () {
    test('reads status, expiry and connections with string numbers', () {
      final s = parser.parseAccount({
        'user_info': {
          'auth': 1,
          'status': 'Active',
          'exp_date': '1893456000',
          'active_cons': '0',
          'max_connections': '2',
        },
      });
      expect(s.active, isTrue);
      expect(s.expiresAt, DateTime.utc(2030, 1, 1));
      expect(s.maxConnections, 2);
      expect(s.activeConnections, 0);
    });

    test('null expiry means unlimited', () {
      final s = parser.parseAccount({
        'user_info': {'auth': '1', 'status': 'Active', 'exp_date': null},
      });
      expect(s.expiresAt, isNull);
      expect(s.active, isTrue);
    });

    test('auth 0 is not authenticated', () {
      expect(parser.isAuthenticated({'user_info': {'auth': 0}}), isFalse);
      expect(parser.isAuthenticated([]), isFalse);
      expect(parser.isAuthenticated(null), isFalse);
    });
  });

  test('categories skip entries without id or name', () {
    final cats = parser.parseCategories([
      {'category_id': '1', 'category_name': 'Sport'},
      {'category_id': 2, 'category_name': 'News'},
      {'category_name': 'No id'},
      'garbage',
    ], ContentKind.live);
    expect(cats.map((c) => c.externalId), ['1', '2']);
    expect(cats[1].sortOrder, 1);
  });

  test('live streams tolerate mixed types (FIA-03)', () {
    final r = parser.parseLiveStreams([
      {
        'num': '5',
        'name': 'Canal+',
        'stream_id': 42,
        'stream_icon': 'http://logo/c.png',
        'epg_channel_id': 'canal.fr',
        'category_id': 3,
        'tv_archive': '1',
        'tv_archive_duration': '3',
      },
      {'name': 'missing id'},
      {'stream_id': 7, 'name': 'No icon', 'stream_icon': '', 'tv_archive': 0, 'tv_archive_duration': 5},
    ]);
    expect(r.skipped, 1);
    final c = r.items.first;
    expect(c.externalId, '42');
    expect(c.number, 5);
    expect(c.categoryId, '3');
    expect(c.archiveDays, 3);
    expect(r.items[1].logo, isNull);
    expect(r.items[1].archiveDays, 0);
  });

  test('vod streams read rating, extension and added date', () {
    final r = parser.parseVodStreams([
      {
        'stream_id': '9',
        'name': 'Dune (2021)',
        'rating': '7,8',
        'container_extension': 'mkv',
        'added': '1700000000',
        'category_id': '10',
      },
    ]);
    final m = r.items.single;
    expect(m.rating, 7.8);
    expect(m.year, 2021);
    expect(m.extension, 'mkv');
    expect(m.addedAt, DateTime.fromMillisecondsSinceEpoch(1700000000000, isUtc: true));
  });

  test('a map instead of a list is accepted', () {
    final r = parser.parseSeries({
      'a': {'series_id': 1, 'name': 'Show', 'cover': 'http://c.jpg', 'releaseDate': '2019-05-01'},
    });
    expect(r.items.single.year, 2019);
  });

  test('series info accepts episodes as a map of seasons and sorts them', () {
    final d = parser.parseSeriesInfo({
      'info': {'plot': 'Plot', 'backdrop_path': ['', 'http://b.jpg']},
      'episodes': {
        '2': [
          {'id': '21', 'episode_num': '1', 'title': 'S2E1', 'season': 2, 'container_extension': 'mp4'},
        ],
        '1': [
          {'id': '12', 'episode_num': 2, 'season': '1', 'info': {'duration': '00:42:10'}},
          {'id': '11', 'episode_num': 1, 'season': 1, 'info': {'duration_secs': 2400}},
        ],
      },
    });
    expect(d.episodes.map((e) => e.externalId), ['11', '12', '21']);
    expect(d.episodes[1].durationSeconds, 42 * 60 + 10);
    expect(d.episodes[1].title, 'S1E2');
    expect(d.backdrop, 'http://b.jpg');
  });

  test('short EPG decodes base64 titles', () {
    final list = parser.parseShortEpg({
      'epg_listings': [
        {
          'title': base64.encode(utf8.encode('Journal de 20h')),
          'description': base64.encode(utf8.encode('Les infos')),
          'start_timestamp': '1700000000',
          'stop_timestamp': '1700001800',
        },
        {'title': 'Plain title', 'start': '2023-11-14 22:30:00', 'end': '2023-11-14 23:00:00'},
        {'title': 'No times'},
      ],
    });
    expect(list, hasLength(2));
    final news = list.firstWhere((p) => p.title == 'Journal de 20h');
    expect(news.description, 'Les infos');
    expect(news.end.difference(news.start), const Duration(minutes: 30));
    expect(list.map((p) => p.title), contains('Plain title'));
  });

  group('credentials', () {
    test('normalizes server addresses', () {
      expect(XtreamCredentials.normalizeServer('example.com:8080'), 'http://example.com:8080');
      expect(XtreamCredentials.normalizeServer('https://ex.com/player_api.php'), 'https://ex.com');
      expect(XtreamCredentials.normalizeServer('http://ex.com:80/'), 'http://ex.com');
      expect(XtreamCredentials.normalizeServer('http://ex.com/sub/'), 'http://ex.com/sub');
    });

    test('recognises an Xtream M3U link (CPT-04)', () {
      final c = XtreamCredentials.fromM3uUrl('http://ex.com:8080/get.php?username=u1&password=p1&type=m3u_plus');
      expect(c, isNotNull);
      expect(c!.server, 'http://ex.com:8080');
      expect(c.username, 'u1');
      expect(c.password, 'p1');
      expect(XtreamCredentials.fromM3uUrl('http://ex.com/list.m3u'), isNull);
    });

    test('builds stream urls', () {
      const urls = XtreamUrls(XtreamCredentials(server: 'http://ex.com:8080', username: 'u', password: 'p'));
      expect(urls.live('1'), 'http://ex.com:8080/live/u/p/1.ts');
      expect(urls.movie('2', 'mkv'), 'http://ex.com:8080/movie/u/p/2.mkv');
      expect(urls.episode('3', null), 'http://ex.com:8080/series/u/p/3.mp4');
    });
  });
}
