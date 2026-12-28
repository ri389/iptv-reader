import '../../data/catalog/content_service.dart';
import '../../data/db/database.dart';

/// What the player is asked to play.
sealed class PlayRequest {
  const PlayRequest(this.account);

  final AccountRow account;
}

/// A live channel inside the list used for zapping (DIR-03).
class LivePlayRequest extends PlayRequest {
  const LivePlayRequest(super.account, {required this.channels, required this.index});

  final List<ChannelRow> channels;
  final int index;
}

/// A film (FIL-03).
class MoviePlayRequest extends PlayRequest {
  const MoviePlayRequest(super.account, {required this.movie, this.start});

  final MovieRow movie;
  final Duration? start;
}

/// An episode, with the whole series so the next one can follow (SER-04).
class EpisodePlayRequest extends PlayRequest {
  const EpisodePlayRequest(
    super.account, {
    required this.series,
    required this.episodes,
    required this.index,
    this.start,
  });

  final SeriesRow series;
  final List<EpisodeItem> episodes;
  final int index;
  final Duration? start;

  EpisodeItem get episode => episodes[index];
  EpisodeItem? get next => index + 1 < episodes.length ? episodes[index + 1] : null;

  EpisodePlayRequest copyWithIndex(int i) =>
      EpisodePlayRequest(account, series: series, episodes: episodes, index: i);
}
