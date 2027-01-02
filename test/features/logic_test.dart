import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:opliplayer/data/catalog/content_service.dart';
import 'package:opliplayer/data/db/database.dart';
import 'package:opliplayer/data/kinds.dart';
import 'package:opliplayer/features/live/live_screen.dart';
import 'package:opliplayer/features/player/player_session.dart';
import 'package:opliplayer/features/vod/series_detail_screen.dart';

ChannelRow _ch(int id, String name, String key, int rank) => ChannelRow(
      id: id,
      accountId: 1,
      externalId: '$id',
      name: name,
      searchName: name.toLowerCase(),
      variantKey: key,
      qualityRank: rank,
      categoryId: '1',
      archiveDays: 0,
      sortOrder: id,
    );

ProgressRow _p(String key, {int pos = 0, bool watched = false, required DateTime at}) => ProgressRow(
      profileId: 1,
      accountId: 1,
      kind: ContentKind.episode.index,
      stableKey: key,
      title: key,
      positionMs: pos,
      durationMs: 100000,
      watched: watched,
      updatedAt: at,
    );

void main() {
  group('playback errors (LEC-06)', () {
    test('are classified from libmpv messages', () {
      expect(classifyPlaybackError('HTTP error 403 Forbidden'), PlaybackError.accessDenied);
      expect(classifyPlaybackError('http: HTTP error 458'), PlaybackError.tooManyConnections);
      expect(classifyPlaybackError('Failed to resolve hostname'), PlaybackError.noNetwork);
      expect(classifyPlaybackError('Failed to recognize file format.'), PlaybackError.streamDead);
    });
  });

  test('channel variants are folded, best quality kept, order preserved (DIR-09)', () {
    final grouped = groupVariants([
      _ch(1, 'TF1 SD', 'tf1', 1),
      _ch(2, 'M6', 'm6', 0),
      _ch(3, 'TF1 FHD', 'tf1', 3),
      _ch(4, 'TF1 HD', 'tf1', 2),
    ]);
    expect(grouped.map((c) => c.name), ['TF1 FHD', 'M6']);
  });

  test('on a slow connection the lightest quality is kept', () {
    final grouped = groupVariants([
      _ch(3, 'TF1 FHD', 'tf1', 3),
      _ch(1, 'TF1 SD', 'tf1', 1),
      _ch(4, 'TF1 HD', 'tf1', 2),
      _ch(5, 'M6 HD', 'm6', 2),
      _ch(6, 'M6', 'm6', 0),
    ], light: true);
    expect(grouped.map((c) => c.name), ['TF1 SD', 'M6']);
  });

  test('a lighter quality is only offered when there is one', () {
    final fhd = _ch(3, 'TF1 FHD', 'tf1', 3);
    final sd = _ch(1, 'TF1 SD', 'tf1', 1);
    final hd = _ch(4, 'TF1 HD', 'tf1', 2);
    expect(lighterVariant(fhd, [fhd, hd, sd])?.name, 'TF1 SD');
    expect(lighterVariant(sd, [fhd, hd, sd]), isNull);
    // Without a label only SD is sure to be lighter.
    expect(lighterVariant(_ch(9, 'TF1', 'tf1', 0), [fhd, hd]), isNull);
  });

  group('series resume target (SER-03)', () {
    const eps = [
      EpisodeItem(key: 'a', season: 1, number: 1, title: 'A'),
      EpisodeItem(key: 'b', season: 1, number: 2, title: 'B'),
      EpisodeItem(key: 'c', season: 1, number: 3, title: 'C'),
    ];
    final t0 = DateTime(2026);

    test('starts at the first episode when nothing was watched', () {
      expect(pickEpisode(eps, {}).index, 0);
    });

    test('resumes the episode in progress', () {
      final r = pickEpisode(eps, {
        'a': _p('a', watched: true, at: t0),
        'b': _p('b', pos: 5000, at: t0.add(const Duration(hours: 1))),
      });
      expect(r.index, 1);
      expect(r.start, const Duration(seconds: 5));
    });

    test('moves to the next episode after a finished one', () {
      final r = pickEpisode(eps, {'b': _p('b', watched: true, at: t0)});
      expect(r.index, 2);
      expect(r.start, isNull);
    });
  });

  test('programme progress is clamped', () {
    final p = Programme(title: 'x', start: DateTime(2026, 1, 1, 20), end: DateTime(2026, 1, 1, 21));
    expect(p.progressAt(DateTime(2026, 1, 1, 20, 30)), closeTo(0.5, 0.001));
    expect(p.progressAt(DateTime(2026, 1, 1, 22)), 1.0);
    expect(p.isOnAt(DateTime(2026, 1, 1, 21)), isFalse);
  });

  test('a direct display is only judged on a real video track', () {
    const automatic = [VideoTrack('auto', null, null), VideoTrack('no', null, null)];
    Tracks tracks(List<VideoTrack> video) => Tracks(video: video);
    expect(PlayerSession.hasVideo(tracks(automatic)), isFalse);
    // A radio with its logo.
    expect(PlayerSession.hasVideo(tracks([...automatic, const VideoTrack('1', null, null, albumart: true)])), isFalse);
    expect(PlayerSession.hasVideo(tracks([...automatic, const VideoTrack('1', null, null, codec: 'h264')])), isTrue);
  });

  test('the arrow keys step the volume, a held key stops at 100', () {
    expect(PlayerSession.steppedVolume(50, up: true), 55);
    expect(PlayerSession.steppedVolume(3, up: false), 0);
    expect(PlayerSession.steppedVolume(98, up: true, held: true), 100);
    expect(PlayerSession.steppedVolume(100, up: true, held: true), 100);
    expect(PlayerSession.steppedVolume(100, up: true), 105);
    expect(PlayerSession.steppedVolume(120, up: true, held: true), 120);
    expect(PlayerSession.steppedVolume(120, up: false, held: true), 115);
    expect(PlayerSession.steppedVolume(150, up: true), 150);
  });
}
