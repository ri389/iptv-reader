import 'dart:async';
import 'dart:io' show File;
import 'dart:math' as math;

import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart' show TargetPlatform, debugPrint, defaultTargetPlatform, kDebugMode;
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:path/path.dart' as p;
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../data/catalog/content_service.dart';
import '../../data/catalog/display_name.dart';
import '../../data/catalog/languages.dart';
import '../../data/db/database.dart';
import '../../data/kinds.dart';
import '../../data/playback_settings.dart';
import '../../data/recording/live_recorder.dart';
import '../../platform/direct_video.dart';
import 'aspect.dart';
import 'play_request.dart';
import 'sound_turn.dart';

export 'aspect.dart' show AspectMode;

/// The smallest labelled quality below that of [current], if there is one.
ChannelRow? lighterVariant(ChannelRow current, List<ChannelRow> variants) {
  final below = [
    for (final v in variants)
      if (v.id != current.id && v.qualityRank > 0 && (current.qualityRank == 0 ? v.qualityRank == 1 : v.qualityRank < current.qualityRank)) v,
  ]..sort((a, b) => a.qualityRank.compareTo(b.qualityRank));
  return below.firstOrNull;
}

/// A recording that ended: where it is, if anything was written, and what
/// stopped it when nobody asked.
typedef RecordingEnd = ({File? file, RecordingError? error});

/// See [PlayerSession.videoFacts].
class VideoFacts {
  const VideoFacts({
    this.codec,
    this.width,
    this.height,
    this.fps,
    required this.hardware,
    required this.direct,
    required this.dropped,
    this.audio,
  });

  final String? codec;
  final int? width;
  final int? height;
  final double? fps;
  final bool hardware;
  final bool direct;
  final int dropped;

  /// Codec and number of channels, such as "AC3 5.1".
  final String? audio;
}

enum PlaybackError { streamDead, accessDenied, tooManyConnections, noNetwork }

/// Classifies libmpv error messages into the causes shown to the user (LEC-06).
PlaybackError classifyPlaybackError(String message) {
  final m = message.toLowerCase();
  if (RegExp(r'\b(429|458|509)\b').hasMatch(m) || m.contains('too many') || m.contains('max connection')) {
    return PlaybackError.tooManyConnections;
  }
  if (RegExp(r'\b(401|403)\b').hasMatch(m) || m.contains('forbidden') || m.contains('unauthorized')) {
    return PlaybackError.accessDenied;
  }
  if (m.contains('resolve') ||
      m.contains('network is unreachable') ||
      m.contains('no route') ||
      m.contains('connection refused') ||
      m.contains('timed out') ||
      m.contains('host')) {
    return PlaybackError.noNetwork;
  }
  return PlaybackError.streamDead;
}

/// Playback logic shared by every screen size: opening, reconnecting,
/// zapping, resume points and next episode. The widget only draws it.
class PlayerSession extends ChangeNotifier implements SoundUser {
  PlayerSession({
    required this._request,
    required this.db,
    required this.content,
    required this.profileId,
    required bool hardwareDecoding,
    this.dataSaver = false,
    this.buffer = BufferMode.normal,
    this.secondary = false,
    this.direct = false,
    this.onActive,
  }) : player = Player(
         configuration: PlayerConfiguration(
           title: 'IPTV Reader',
           bufferSize: (secondary ? 24 : 64) * 1024 * 1024,
           logLevel: MPVLogLevel.warn,
         ),
       ) {
    controller = direct
        ? null
        : VideoController(
            player,
            configuration: VideoControllerConfiguration(enableHardwareAcceleration: hardwareDecoding),
    );
    _subs = [
      player.stream.error.listen(_onError),
      player.stream.completed.listen(_onCompleted),
      player.stream.buffering.listen(_onBuffering),
      player.stream.playing.listen((playing) {
        // Held here, not by the video widgets: two of them follow each other
        // when going full screen, and the first one leaving would release it.
        _keepAwake(playing);
        _onPlaying(playing);
        notifyListeners();
      }),
      player.stream.position.listen(_onPosition),
      player.stream.tracks.listen(_onTracks),
      // Debug builds only: libmpv's own messages, to diagnose a stream.
      if (kDebugMode) player.stream.log.listen((l) => debugPrint('mpv[${l.level}] ${l.prefix}: ${l.text.trim()}')),
    ];
  }

  /// Several players can be open at once: the screen may sleep only once none
  /// of them plays.
  static final _awake = <PlayerSession>{};

  void _keepAwake(bool on) {
    on ? _awake.add(this) : _awake.remove(this);
    unawaited(WakelockPlus.toggle(enable: _awake.isNotEmpty).catchError((_) {}));
  }

  /// media_kit turns mpv's disk cache on, but Android gives libmpv no
  /// writable cache folder: opening then hangs on "Failed to create file
  /// cache". The 64 MB memory buffer is enough for live and VOD.
  late final Future<void> _configured = () async {
    final native = player.platform;
    if (native is! NativePlayer) return;
    await native.setProperty('cache-on-disk', 'no');
    // media_kit gives up after 5 s without an answer: too short for a slow or
    // busy mobile network.
    await native.setProperty('network-timeout', '20');
    // Streams that offer several qualities: mpv takes the heaviest.
    if (dataSaver) await native.setProperty('hls-bitrate', '1500000');
    await _applyPatience();
    if (direct) await _connectSurface(native);
    // Surround mixed down to two speakers keeps its loudness. Normalised, it
    // would never clip, but everything comes out 8 dB lower: voices get lost.
    await native.setProperty('audio-normalize-downmix', 'no');
    await native.setProperty('volume-max', '${maxVolume.round()}');
    // Silent until its turn comes, see [takeSound].
    if (_oneSound) await native.setProperty('ao', 'null');
  }();

  // ---- direct display -----------------------------------------------------------------

  /// The decoder of the device puts its pictures on screen itself. The graphics
  /// chip of many TVs is too slow to draw each of them first: the picture then
  /// jerks and falls behind the sound.
  final bool direct;

  /// The device cannot show this video directly: another session has to play
  /// it, with [direct] off.
  bool directFailed = false;

  /// The device cannot do it at all.
  static bool directUnavailable = false;
  static int _commonFailures = 0;

  Timer? _directTimer;

  DirectVideo? _surface;

  /// Texture filled by the decoder.
  final texture = ValueNotifier<int?>(null);

  /// Before anything is opened: libmpv freezes at times when its output
  /// changes under a video that already plays.
  Future<void> _connectSurface(NativePlayer native) async {
    final surface = await DirectVideo.open();
    if (surface == null || _disposed) {
      await surface?.close();
      directUnavailable = true;
      if (!_disposed) _giveUpDirect();
      return;
    }
    _surface = surface;
    await native.setProperty('hwdec', 'mediacodec');
    await native.setProperty('hwdec-codecs', 'h264,hevc,mpeg4,mpeg2video,vp8,vp9,av1');
    await native.setProperty('wid', '${surface.surface.value}');
    await native.setProperty('vo', 'mediacodec_embed');
    // media_kit leaves the video out as long as its own output is not used.
    await native.setProperty('vid', 'auto');
    surface.surface.addListener(_onSurface);
    texture.value = surface.texture;
  }

  /// Android takes the surface away while the app is behind another.
  Future<void> _onSurface() async {
    final native = player.platform;
    final wid = _surface?.surface.value;
    if (_disposed || native is! NativePlayer || wid == null) return;
    if (wid == 0) {
      await native.setProperty('vid', 'no');
    } else {
      await native.setProperty('wid', '$wid');
      await native.setProperty('vid', 'auto');
    }
  }

  /// Checked every second until the decoder shows its pictures.
  void _watchDirect() {
    _directTimer?.cancel();
    if (!direct || directFailed) return;
    var misses = 0;
    _directTimer = Timer.periodic(const Duration(seconds: 1), (timer) async {
      final native = player.platform;
      if (native is! NativePlayer || _surface?.surface.value == 0) return;
      final moving = _started && !opening && player.state.playing && !player.state.buffering;
      if (!moving || !hasVideo(player.state.tracks)) return;
      final decoder = await native.getProperty('hwdec-current');
      if (!timer.isActive || _disposed || _suspended) return;
      if (decoder == 'mediacodec') return timer.cancel();
      if (++misses >= 3) _giveUpDirect();
    });
  }

  void _giveUpDirect() {
    _directTimer?.cancel();
    if (directFailed) return;
    directFailed = true;
    // Every TV decodes this format: twice is enough to stop trying.
    if (player.state.tracks.video.any((t) => t.codec == 'h264') && ++_commonFailures >= 2) directUnavailable = true;
    notifyListeners();
  }

  static bool hasVideo(Tracks tracks) => tracks.video.any((t) => t.id != 'auto' && t.id != 'no' && t.albumart != true);

  /// What is being decoded and how, to understand a video that jerks.
  Future<VideoFacts?> videoFacts() async {
    final native = player.platform;
    if (native is! NativePlayer || _disposed) return null;
    Future<String> read(String name) => native.getProperty(name);
    final decoder = await read('hwdec-current');
    final audio = await read('audio-codec-name');
    return VideoFacts(
      audio: audio.isEmpty ? null : '${audio.toUpperCase()} ${await read('audio-params/hr-channels')}'.trim(),
      codec: player.state.tracks.video.map((t) => t.codec).nonNulls.firstOrNull,
      width: player.state.width,
      height: player.state.height,
      fps: double.tryParse(await read('container-fps')),
      hardware: decoder.isNotEmpty && decoder != 'no',
      direct: await read('current-vo') == 'mediacodec_embed',
      dropped: (int.tryParse(await read('frame-drop-count')) ?? 0) +
          (int.tryParse(await read('decoder-frame-drop-count')) ?? 0),
    );
  }

  /// More ahead than behind: that is up to two minutes of video in store at
  /// 6 Mb/s.
  int get _ahead => switch (buffer) {
    BufferMode.low => 32,
    BufferMode.normal => 96,
    BufferMode.high => 192,
  };

  static final _oneSound = defaultTargetPlatform == TargetPlatform.android;
  static final _sound = SoundTurn();
  late bool _wantsSound = !secondary;

  /// Becomes the one player that is heard. Elsewhere than on Android, players
  /// can sound together and only their volume matters.
  Future<void> takeSound() async {
    if (_oneSound) await _sound.take(this);
  }

  @override
  Future<void> setSound(bool on) async {
    final native = player.platform;
    if (native is! NativePlayer) return;
    await _configured;
    if (on && _disposed) throw StateError('closed');
    // media_kit picks OpenSL ES, deprecated and run on a tiny low-latency
    // buffer; AudioTrack is meant for media. OpenSL stays as a fallback.
    await native.setProperty('ao', on ? 'audiotrack,opensles' : 'null');
  }

  /// Seconds of video to gather before playing again after a pause of the
  /// network. The more often it runs dry, the more is gathered: one longer
  /// wait is better than a cut every other second.
  static const _patience = [2, 5, 10, 15];
  late int _patienceLevel = dataSaver || buffer == BufferMode.high ? 1 : 0;

  Future<void> _applyPatience() async {
    final native = player.platform;
    if (native is! NativePlayer || _disposed) return;
    await native.setProperty('cache-pause-wait', '${_patience[_patienceLevel]}');
    await native.setProperty('cache-pause-initial', _patienceLevel > 0 ? 'yes' : 'no');
  }

  /// Slow connection: prefers light streams and gathers more before starting.
  final bool dataSaver;

  final BufferMode buffer;

  /// One of several videos on screen: keeps less in memory.
  final bool secondary;

  /// Opened beyond what the account allows: gives up after a few cuts instead
  /// of taking the place of the other videos again and again.
  bool beyondLimit = false;
  int _cuts = 0;
  static const maxCutsBeyondLimit = 3;

  /// Told when a stream of the account opens and closes. Opening waits for it:
  /// the connection may have to be freed first.
  final Future<void> Function(bool active)? onActive;
  bool _online = false;

  Future<void> _setOnline(bool on) async {
    if (_online == on) return;
    _online = on;
    await onActive?.call(on);
  }

  final AppDatabase db;
  final ContentService content;
  final int profileId;
  final Player player;

  /// Null with a [direct] display, see [texture].
  late final VideoController? controller;
  late final List<StreamSubscription<Object?>> _subs;

  PlayRequest _request;
  PlayRequest get request => _request;
  bool get isLive => _request is LivePlayRequest;

  PlaybackError? error;
  int reconnectAttempt = 0;
  static const maxReconnects = 5; // LEC-05
  static const _retryDelays = [2, 4, 6, 8, 10];
  bool opening = false;
  AspectMode aspect = AspectMode.fit;
  List<Programme> programmes = const [];
  List<ChannelRow> variants = const [];
  int? nextEpisodeCountdown;

  Timer? _retryTimer;
  Timer? _stallTimer;
  Timer? _saveTimer;
  Timer? _countdownTimer;
  int? _previousIndex;
  Duration _lastPosition = Duration.zero;
  bool _disposed = false;
  bool _suspended = false;
  bool _tracksApplied = false;

  // ---- current item -------------------------------------------------------------

  ChannelRow? get channel => switch (_request) {
    LivePlayRequest(:final channels, :final index) => channels[index],
    _ => null,
  };

  String get title => switch (_request) {
    LivePlayRequest(:final channels, :final index) => channels[index].name,
    MoviePlayRequest(:final movie) => movie.title,
    EpisodePlayRequest r => [
        splitDisplayName(r.series.title).title,
        'S${r.episode.season}E${r.episode.number}',
        episodeTitle(r.episode.title, r.series.title, ''),
      ].where((p) => p.isNotEmpty).join(' · '),
  };

  Programme? get currentProgramme {
    final now = DateTime.now();
    return programmes.where((p) => p.isOnAt(now)).firstOrNull;
  }

  Programme? get nextProgramme {
    final now = DateTime.now();
    return programmes.where((p) => p.start.isAfter(now)).firstOrNull;
  }

  // ---- opening ------------------------------------------------------------------------

  /// Starts at [at], or where the request says.
  Future<void> start({Duration? at}) {
    unawaited(_loadAspect());
    unawaited(_loadVolume().catchError((_) {}));
    return _open(resumeAt: at ?? _startPosition());
  }

  /// Where a session that replaces this one has to start.
  Duration? get handover => isLive || _lastPosition == Duration.zero ? null : _lastPosition;

  Duration? _startPosition() => switch (_request) {
    MoviePlayRequest(:final start) => start,
    EpisodePlayRequest(:final start) => start,
    _ => null,
  };

  int _generation = 0;

  Future<void> _open({Duration? resumeAt}) async {
    final generation = ++_generation;
    bool stale() => _disposed || generation != _generation;
    _retryTimer?.cancel();
    _countdownTimer?.cancel();
    _endPause();
    _behind = Duration.zero;
    nextEpisodeCountdown = null;
    error = null;
    opening = true;
    _suspended = false;
    _tracksApplied = false;
    _started = false;
    notifyListeners();
    try {
      final stream = await _resolve();
      await _configured;
      if (_wantsSound || (!secondary && _sound.free)) {
        _wantsSound = false;
        await takeSound();
      }
      // Close the previous stream first: accounts limit connections (LEC-21).
      await player.stop();
      if (stale()) return;
      await _setOnline(!stream.local || _recorder != null);
      if (stale()) return;
      await _sizeStore();
      if (stale()) return;
      await player.open(Media(stream.url, httpHeaders: stream.headers, start: resumeAt));
      if (stale()) return;
      _afterOpen();
    } catch (e) {
      if (!stale()) _fail(PlaybackError.streamDead);
    } finally {
      if (generation == _generation) {
        opening = false;
        notifyListeners();
      }
    }
  }

  /// Nobody goes back in a live channel: that memory lengthens the pauses it
  /// can take instead. Lent and taken back as it plays, it would fill up the
  /// store after a pause, and lose pictures.
  Future<void> _sizeStore() async {
    final native = player.platform;
    if (native is! NativePlayer) return;
    final back = secondary ? 4 : 32;
    final ahead = secondary ? 24 : _ahead;
    final keep = isLive ? 4 : back;
    await native.setProperty('demuxer-donate-buffer', isLive ? 'no' : 'yes');
    await native.setProperty('demuxer-max-back-bytes', '${keep * 1024 * 1024}');
    await native.setProperty('demuxer-max-bytes', '${(ahead + back - keep) * 1024 * 1024}');
  }

  Future<PlayableStream> _resolve({bool remote = false}) async {
    final r = _request;
    final recorder = _recorder;
    if (recorder != null && !remote) return PlayableStream(recorder.url, local: true);
    return switch (r) {
      LivePlayRequest() => content.channelStream(r.account, r.channels[r.index]),
      MoviePlayRequest() => content.movieStream(r.account, r.movie, remote: remote),
      EpisodePlayRequest() => content.episodeStream(r.account, r.episode, remote: remote),
    };
  }

  // ---- recording (ENR-01) -------------------------------------------------------------

  LiveRecorder? _recorder;
  LiveRecorder? get recorder => _recorder;
  final _recordings = StreamController<RecordingEnd>.broadcast();

  /// Recordings that ended, for the screen to tell.
  Stream<RecordingEnd> get recordings => _recordings.stream;

  /// Records the channel being watched into [folder]. The channel is then
  /// received by the recorder, which hands it to the player.
  Future<void> startRecording(String folder) async {
    final ch = channel;
    if (ch == null || _recorder != null || opening) return;
    final generation = ++_generation;
    bool stale() => _disposed || generation != _generation;
    for (final t in [_retryTimer, _stallTimer]) {
      t?.cancel();
    }
    reconnectAttempt = 0;
    error = null;
    opening = true;
    notifyListeners();
    RecordingError? failure;
    try {
      final stream = await content.channelStream(_request.account, ch);
      // The account may allow a single connection.
      await player.stop();
      if (stale()) return;
      late final LiveRecorder recorder;
      recorder = LiveRecorder(
        stream: stream,
        file: File(p.join(folder, recordingFileName(splitDisplayName(ch.name).title, DateTime.now()))),
        onEnded: (e) => unawaited(_recorderEnded(recorder, e)),
      );
      await recorder.start();
      if (stale()) return await recorder.stop();
      _recorder = recorder;
    } on RecordingFailure catch (f) {
      failure = f.error;
    } catch (_) {
      failure = RecordingError.network;
    }
    if (stale()) return;
    if (failure != null) _recordings.add((file: null, error: failure));
    await _open();
  }

  Future<void> _recorderEnded(LiveRecorder recorder, RecordingError e) async {
    if (!identical(_recorder, recorder)) return;
    await _dropRecorder(error: e);
    if (!_disposed && !_suspended) await _open();
  }

  Future<void> stopRecording() async {
    if (_recorder == null) return;
    await player.stop();
    await _dropRecorder();
    if (!_disposed) await _open();
  }

  /// Ends the recording, if there is one, and says so.
  Future<void> _dropRecorder({RecordingError? error}) async {
    final recorder = _recorder;
    if (recorder == null) return;
    _recorder = null;
    await recorder.stop();
    if (!_recordings.isClosed) _recordings.add((file: recorder.bytes > 0 ? recorder.file : null, error: error));
  }

  void _afterOpen() {
    _watchDirect();
    _saveTimer?.cancel();
    final r = _request;
    if (r is LivePlayRequest) {
      final ch = r.channels[r.index];
      unawaited(_recordChannel(ch));
      unawaited(_loadProgrammes(ch));
    } else {
      // FIA-05: resume point saved every 10 s and on exit.
      _saveTimer = Timer.periodic(const Duration(seconds: 10), (_) => saveProgress());
    }
  }

  Future<void> _recordChannel(ChannelRow ch) => db.saveProgress(
    WatchProgressCompanion.insert(
      profileId: profileId,
      accountId: ch.accountId,
      kind: ContentKind.live.index,
      stableKey: ch.externalId,
      title: ch.name,
      image: Value(ch.logo),
      updatedAt: DateTime.now(),
    ),
  );

  Future<void> _loadProgrammes(ChannelRow ch) async {
    programmes = const [];
    final list = await content.programmes(_request.account, ch);
    if (_disposed || channel?.id != ch.id) return;
    programmes = list;
    notifyListeners();
  }

  // ---- errors and reconnection (LEC-05, LEC-06, FIA-02) --------------------------

  void _onError(String message) {
    if (kDebugMode) debugPrint('player error: $message');
    if (_disposed || opening) return;
    // Opening again would play: that waits for the end of the pause.
    if (_pausedAt != null) {
      _lost = true;
      return;
    }
    // The decoder refuses this video: opening it again would not help.
    if (direct && message.toLowerCase().contains('could not open codec')) return _giveUpDirect();
    _scheduleReconnect(classifyPlaybackError(message));
  }

  void _onBuffering(bool buffering) {
    if (kDebugMode) debugPrint('player buffering: $buffering');
    _stallTimer?.cancel();
    if (buffering && !_disposed && !_suspended) {
      _onDry();
      // Nothing received for 20 s is treated as a cut. As long as something
      // arrives, however slowly, reconnecting would only lose it.
      var received = player.state.buffer;
      _stallTimer = Timer.periodic(const Duration(seconds: 20), (_) {
        final now = player.state.buffer;
        if (now > received || _pausedAt != null) {
          received = now;
        } else {
          _scheduleReconnect(PlaybackError.noNetwork);
        }
      });
    }
    notifyListeners();
  }

  // ---- slow connection ----------------------------------------------------------------

  /// The picture moved since the stream was opened.
  bool _started = false;
  DateTime _lastSeek = DateTime(0);
  int _dryCount = 0;
  bool _lighterAsked = false;

  /// Lighter quality of the current channel, offered when the connection
  /// cannot keep up with it.
  ChannelRow? lighter;

  void _onDry() {
    // Opening and seeking always buffer: that says nothing of the network.
    if (!_started || opening || DateTime.now().difference(_lastSeek) < const Duration(seconds: 5)) return;
    _dryCount++;
    if (_patienceLevel < _patience.length - 1) {
      _patienceLevel++;
      unawaited(_applyPatience().catchError((_) {}));
    }
    final ch = channel;
    if (ch != null && _dryCount >= 3 && !_lighterAsked) {
      _lighterAsked = true;
      unawaited(_findLighter(ch));
    }
  }

  Future<void> _findLighter(ChannelRow ch) async {
    final found = lighterVariant(ch, await db.channelVariants(ch.accountId, ch.variantKey));
    if (_disposed || channel?.id != ch.id || found == null) return;
    lighter = found;
    notifyListeners();
  }

  void _resetDry() {
    _dryCount = 0;
    _lighterAsked = false;
    lighter = null;
  }

  void dismissLighter() {
    lighter = null;
    notifyListeners();
  }

  void _onCompleted(bool completed) {
    if (kDebugMode && completed) debugPrint('player completed');
    if (!completed || _disposed || _suspended || opening) return;
    // libmpv pauses at the end of what it has: nobody asked for it.
    _endPause();
    final r = _request;
    if (r is LivePlayRequest) {
      // A live stream never ends on its own: the connection dropped.
      _scheduleReconnect(PlaybackError.noNetwork);
      return;
    }
    final duration = player.state.duration;
    if (duration > Duration.zero && _lastPosition < duration - const Duration(seconds: 15)) {
      _scheduleReconnect(PlaybackError.noNetwork);
      return;
    }
    unawaited(saveProgress(finished: true));
    if (r is EpisodePlayRequest && r.next != null) _startNextCountdown();
  }

  void _scheduleReconnect(PlaybackError kind) {
    if (_disposed || _suspended || directFailed || _retryTimer?.isActive == true) return;
    if (kDebugMode) debugPrint('player reconnect #${reconnectAttempt + 1}: $kind');
    _stallTimer?.cancel();
    if (kind == PlaybackError.accessDenied || kind == PlaybackError.tooManyConnections) {
      // Retrying would not help and would hold one more connection.
      _fail(kind);
      return;
    }
    if (beyondLimit && ++_cuts >= maxCutsBeyondLimit) {
      _fail(PlaybackError.tooManyConnections);
      return;
    }
    if (reconnectAttempt >= maxReconnects) {
      _fail(kind);
      return;
    }
    final delay = _retryDelays[reconnectAttempt];
    reconnectAttempt++;
    notifyListeners();
    _retryTimer = Timer(Duration(seconds: delay), () {
      if (_disposed) return;
      _open(resumeAt: isLive ? null : _lastPosition);
    });
  }

  void _fail(PlaybackError kind) {
    error = kind;
    reconnectAttempt = 0;
    unawaited(player.stop());
    if (_request case LivePlayRequest(:final channels, :final index)) {
      unawaited(_loadVariants(channels[index]));
    }
    if (!_disposed) notifyListeners();
  }

  /// Other qualities of a dead channel, offered but never imposed (DIR-10).
  Future<void> _loadVariants(ChannelRow ch) async {
    final list = await db.channelVariants(ch.accountId, ch.variantKey);
    variants = list.where((c) => c.id != ch.id).take(3).toList();
    if (!_disposed) notifyListeners();
  }

  Future<void> retry() {
    reconnectAttempt = 0;
    _cuts = 0;
    return _open(resumeAt: isLive ? null : _lastPosition);
  }

  Future<void> playVariant(ChannelRow variant) {
    final r = _request as LivePlayRequest;
    final list = [...r.channels];
    list[r.index] = variant;
    _resetDry();
    _request = LivePlayRequest(r.account, channels: list, index: r.index);
    variants = const [];
    reconnectAttempt = 0;
    return _dropRecorder().then((_) => _open());
  }

  // ---- live zapping (DIR-03, DIR-05) ------------------------------------------------

  Future<void> zap(int delta) async {
    final r = _request;
    if (r is! LivePlayRequest || r.channels.length < 2) return;
    final i = (r.index + delta) % r.channels.length;
    await jumpTo(i < 0 ? i + r.channels.length : i);
  }

  Future<void> jumpTo(int index) async {
    final r = _request;
    if (r is! LivePlayRequest || index == r.index) return;
    _previousIndex = r.index;
    _resetDry();
    _request = LivePlayRequest(r.account, channels: r.channels, index: index);
    reconnectAttempt = 0;
    variants = const [];
    await _dropRecorder();
    await _open();
  }

  bool get hasPreviousChannel => _previousIndex != null;

  Future<void> previousChannel() async {
    final p = _previousIndex;
    if (p != null) await jumpTo(p);
  }

  // ---- VOD controls ---------------------------------------------------------------------

  void _onPosition(Duration p) {
    if (p > Duration.zero) {
      _lastPosition = p;
      if (player.state.playing && !player.state.buffering) _started = true;
    }
    if (reconnectAttempt > 0 && p > Duration.zero && player.state.playing) {
      reconnectAttempt = 0;
      notifyListeners();
    }
  }

  Future<void> seekBy(Duration delta) async {
    if (isLive) return;
    final duration = player.state.duration;
    var target = player.state.position + delta;
    if (target < Duration.zero) target = Duration.zero;
    if (duration > Duration.zero && target > duration) target = duration - const Duration(seconds: 1);
    await seekTo(target);
  }

  Future<void> seekTo(Duration target) {
    _lastSeek = DateTime.now();
    return player.seek(target);
  }

  Future<void> togglePlay() => _pausedAt != null && _lost ? _openAfterPause() : player.playOrPause();

  // ---- pause ------------------------------------------------------------------------------

  DateTime? _pausedAt;
  Timer? _pauseTimer;

  /// What comes next was not received during the pause. Playing on would show
  /// what is in store, then jump ahead with the sound out of step, or stop.
  bool _lost = false;

  Duration _behind = Duration.zero;

  /// How far the pauses put this channel behind the live broadcast.
  Duration get behind {
    if (!isLive) return Duration.zero;
    final since = _pausedAt;
    return since == null ? _behind : _behind + DateTime.now().difference(since);
  }

  /// The pause was too long to go on from there: said on screen for a while.
  bool caughtUp = false;
  Timer? _caughtUpTimer;

  void _onPlaying(bool playing) {
    if (_disposed || playing != player.state.playing) return;
    if (playing) {
      if (_pausedAt == null) return;
      final (late, lost) = (behind, _lost);
      _endPause();
      _behind = late;
      // Started again by something else than [togglePlay].
      if (lost) unawaited(_openAfterPause());
    } else if (_pausedAt == null &&
        !opening &&
        !_suspended &&
        error == null &&
        _retryTimer?.isActive != true &&
        !player.state.completed) {
      _pausedAt = DateTime.now();
      _lost = false;
      if (isLive) _watchPause();
    }
  }

  /// A channel goes on during the pause and is stored, as long as there is
  /// room and the server agrees.
  void _watchPause() {
    var stored = '';
    var fedAt = DateTime.now();
    _pauseTimer?.cancel();
    _pauseTimer = Timer.periodic(const Duration(seconds: 1), (timer) async {
      final native = player.platform;
      if (native is! NativePlayer) return;
      final idle = await native.getProperty('demuxer-cache-idle') == 'yes';
      final end = await native.getProperty('demuxer-cache-time');
      if (!timer.isActive || _disposed) return;
      final now = DateTime.now();
      if (end != stored) (stored, fedAt) = (end, now);
      // Nothing new for long: the connection died, or the device slept.
      if (idle || now.difference(fedAt) > const Duration(seconds: 20)) _lost = true;
      notifyListeners();
    });
  }

  void _endPause() {
    _pauseTimer?.cancel();
    _pausedAt = null;
    _lost = false;
  }

  Future<void> _openAfterPause() {
    reconnectAttempt = 0;
    if (!isLive) return _open(resumeAt: _lastPosition);
    caughtUp = true;
    _caughtUpTimer?.cancel();
    _caughtUpTimer = Timer(const Duration(seconds: 4), () {
      caughtUp = false;
      notifyListeners();
    });
    return _open();
  }

  /// Leaves the delay left by the pauses.
  Future<void> goLive() {
    reconnectAttempt = 0;
    return _open();
  }

  // ---- volume ------------------------------------------------------------------------------

  /// Beyond 100, quiet videos are amplified: up to 10 dB more.
  static const maxVolume = 150.0;

  double _audible = 100;

  Future<void> setVolume(double volume) {
    final v = volume.clamp(0.0, maxVolume);
    if (v > 0) _audible = v;
    return player.setVolume(v);
  }

  /// The volume after one press of an arrow key. A key held down stops at 100:
  /// amplifying takes a press of its own.
  static double steppedVolume(double volume, {required bool up, bool held = false}) {
    final v = (volume + (up ? 5 : -5)).clamp(0.0, maxVolume);
    return held && up && v > 100 ? math.max(volume, 100) : v;
  }

  Future<void> toggleMute() => setVolume(player.state.volume > 0 ? 0 : _audible);

  /// An amplified volume is kept for the next videos of this profile.
  Future<void> keepVolume() => db.setSetting(
    'volume',
    _audible > 100 ? '${_audible.round()}' : null,
    profileId: profileId,
  );

  Future<void> _loadVolume() async {
    final saved = double.tryParse(await db.setting('volume', profileId: profileId) ?? '');
    // Muted or changed meanwhile: that choice stays.
    if (saved == null || _disposed || secondary || player.state.volume != 100) return;
    await setVolume(saved);
  }

  /// Kept for the next videos of this profile.
  void setAspect(AspectMode mode) {
    aspect = mode;
    notifyListeners();
    unawaited(db.setSetting('aspect', mode.name, profileId: profileId));
  }

  /// Next picture format for a player of size [box].
  void cycleAspect(Size box) {
    final v = player.state.videoParams;
    final (w, h) = (player.state.width, player.state.height);
    final video = v.aspect ?? (w != null && h != null && h > 0 ? w / h : null);
    setAspect(nextAspect(aspect, box: box, video: video));
  }

  Future<void> _loadAspect() async {
    final name = await db.setting('aspect', profileId: profileId);
    final saved = AspectMode.values.asNameMap()[name];
    if (saved == null || _disposed) return;
    aspect = saved;
    notifyListeners();
  }

  // ---- tracks (LEC-03) --------------------------------------------------------------------

  void _onTracks(Tracks tracks) {
    if (_tracksApplied || _disposed) return;
    _tracksApplied = true;
    unawaited(_applyPreferredLanguages(tracks));
    notifyListeners();
  }

  Future<void> _applyPreferredLanguages(Tracks tracks) async {
    final audio = normalizeLanguage(await db.setting('audioLang', profileId: profileId));
    final subs = normalizeLanguage(await db.setting('subtitleLang', profileId: profileId));
    if (audio != null) {
      final match = tracks.audio.where((t) => normalizeLanguage(t.language ?? t.title) == audio).firstOrNull;
      if (match != null) await player.setAudioTrack(match);
    }
    if (subs == 'off') {
      await player.setSubtitleTrack(SubtitleTrack.no());
    } else if (subs != null) {
      final match = tracks.subtitle.where((t) => normalizeLanguage(t.language ?? t.title) == subs).firstOrNull;
      if (match != null) await player.setSubtitleTrack(match);
    }
  }

  Future<void> selectAudio(AudioTrack t) async {
    await player.setAudioTrack(t);
    final language = normalizeLanguage(t.language);
    if (language != null) await db.setSetting('audioLang', language, profileId: profileId);
  }

  Future<void> selectSubtitle(SubtitleTrack t) async {
    await player.setSubtitleTrack(t);
    await db.setSetting('subtitleLang', t.id == 'no' ? 'off' : normalizeLanguage(t.language), profileId: profileId);
  }

  // ---- progress and next episode (FIL-03, FIL-05, SER-04, FIA-05) ------------------------

  Future<void> saveProgress({bool finished = false}) async {
    final r = _request;
    if (r is LivePlayRequest) return;
    final duration = player.state.duration;
    final position = finished ? duration : _lastPosition;
    if (position <= Duration.zero) return;
    final watched = finished || (duration > Duration.zero && position.inMilliseconds >= duration.inMilliseconds * 0.9);
    final companion = switch (r) {
      MoviePlayRequest(:final movie) => WatchProgressCompanion.insert(
        profileId: profileId,
        accountId: r.account.id,
        kind: ContentKind.movie.index,
        stableKey: movie.externalId,
        title: movie.title,
        image: Value(movie.poster),
        extension: Value(movie.extension),
        positionMs: Value(watched ? 0 : position.inMilliseconds),
        durationMs: Value(duration.inMilliseconds),
        watched: Value(watched),
        updatedAt: DateTime.now(),
      ),
      EpisodePlayRequest() => WatchProgressCompanion.insert(
        profileId: profileId,
        accountId: r.account.id,
        kind: ContentKind.episode.index,
        stableKey: r.episode.key,
        title: '${r.series.title} · S${r.episode.season}E${r.episode.number}',
        image: Value(r.episode.image ?? r.series.poster),
        seriesKey: Value(r.series.externalId),
        season: Value(r.episode.season),
        episode: Value(r.episode.number),
        extension: Value(r.episode.extension),
        positionMs: Value(watched ? 0 : position.inMilliseconds),
        durationMs: Value(duration.inMilliseconds),
        watched: Value(watched),
        updatedAt: DateTime.now(),
      ),
      LivePlayRequest() => null,
    };
    if (companion != null) await db.saveProgress(companion);
  }

  void _startNextCountdown() {
    nextEpisodeCountdown = 10;
    notifyListeners();
    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      final left = (nextEpisodeCountdown ?? 0) - 1;
      if (left <= 0) {
        t.cancel();
        unawaited(playNextEpisode());
      } else {
        nextEpisodeCountdown = left;
        notifyListeners();
      }
    });
  }

  void cancelNextEpisode() {
    _countdownTimer?.cancel();
    nextEpisodeCountdown = null;
    notifyListeners();
  }

  Future<void> playNextEpisode() async {
    final r = _request;
    if (r is EpisodePlayRequest && r.next != null) await switchTo(r.copyWithIndex(r.index + 1));
  }

  Future<void> playPreviousEpisode() async {
    final r = _request;
    if (r is EpisodePlayRequest && r.index > 0) await switchTo(r.copyWithIndex(r.index - 1));
  }

  /// Plays something else in the same player; the resume point of what was
  /// playing is saved first.
  Future<void> switchTo(PlayRequest next) async {
    if (_disposed) return;
    final current = _request;
    if (!_suspended && next is LivePlayRequest && current is LivePlayRequest && identical(next.channels, current.channels)) {
      return jumpTo(next.index);
    }
    final save = saveProgress();
    _cuts = 0;
    _request = next;
    _lastPosition = Duration.zero;
    _previousIndex = null;
    reconnectAttempt = 0;
    programmes = const [];
    variants = const [];
    _resetDry();
    notifyListeners();
    await save;
    await _dropRecorder();
    await _open(resumeAt: _startPosition());
  }

  /// For another player, which cannot read the files of this app.
  Future<PlayableStream> currentStream() => _resolve(remote: true);

  bool get closed => _disposed;

  /// Closes the stream but keeps the player, which [switchTo] or [retry]
  /// starts again.
  Future<void> suspend() async {
    if (_disposed) return;
    _generation++;
    _suspended = true;
    opening = false;
    error = null;
    reconnectAttempt = 0;
    for (final t in [_retryTimer, _stallTimer, _saveTimer, _countdownTimer, _directTimer]) {
      t?.cancel();
    }
    _endPause();
    nextEpisodeCountdown = null;
    await saveProgress();
    await _dropRecorder();
    if (_disposed || !_suspended) return;
    await player.stop();
    if (_suspended) await _setOnline(false);
  }

  // ---- teardown ------------------------------------------------------------------------

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  /// Saves the resume point and closes the stream at once (LEC-21).
  Future<void> close() async {
    if (_disposed) return;
    // Reads position and duration synchronously before the player goes away.
    final save = saveProgress();
    _disposed = true;
    for (final t in [_retryTimer, _stallTimer, _saveTimer, _countdownTimer, _directTimer, _pauseTimer, _caughtUpTimer]) {
      t?.cancel();
    }
    for (final s in _subs) {
      await s.cancel();
    }
    await save;
    _keepAwake(false);
    await _dropRecorder();
    await _recordings.close();
    await _sound.leave(this);
    await player.dispose();
    _surface?.surface.removeListener(_onSurface);
    await _surface?.close();
    await _setOnline(false);
  }

  @override
  void dispose() {
    unawaited(close());
    super.dispose();
  }
}
