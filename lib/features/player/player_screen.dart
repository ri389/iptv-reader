import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../../app/providers.dart';
import '../../data/db/database.dart';
import '../../data/kinds.dart';
import '../../data/playback_settings.dart';
import '../../data/recording/live_recorder.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/platform_bridge.dart';
import '../../ui/focus.dart';
import '../../ui/layout.dart';
import '../../ui/theme.dart';
import '../../ui/widgets.dart';
import '../live/programme_sheet.dart';
import 'channel_picker.dart';
import 'mobile_data.dart';
import 'multi_view_screen.dart';
import 'phone_orientation.dart';
import 'pip_screen.dart';
import 'play_request.dart';
import 'player_session.dart';
import 'session_video.dart';

Future<void> openPlayer(BuildContext context, PlayRequest request) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  if (!await confirmMobileData(context, request: request)) return;
  await navigator.push(
    PageRouteBuilder<void>(
      pageBuilder: (_, _, _) => PlayerScreen(request: request),
      transitionDuration: const Duration(milliseconds: 150),
      transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
    ),
  );
}

/// Shows the video of [session], already playing in a page, on the whole
/// screen. Completes when the user comes back to the page.
Future<void> openFullscreen(BuildContext context, PlayerSession session) =>
    Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder<void>(
        pageBuilder: (_, _, _) => PlayerScreen.shared(session: session),
        transitionDuration: const Duration(milliseconds: 150),
        transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
      ),
    );

PlayerSession createSession(WidgetRef ref, PlayRequest request, {bool secondary = false, bool direct = false}) {
  final (sync, downloads) = (ref.read(syncServiceProvider), ref.read(downloadServiceProvider));
  final hardware = ref.read(hardwareDecodingProvider).value ?? true;
  return PlayerSession(
    request: request,
    db: ref.read(databaseProvider),
    content: ref.read(contentServiceProvider),
    profileId: ref.read(activeProfileIdProvider),
    hardwareDecoding: hardware,
    dataSaver: ref.read(dataSaverProvider).value ?? false,
    buffer: ref.read(bufferModeProvider).value ?? BufferMode.normal,
    secondary: secondary,
    direct: direct && hardware && !PlayerSession.directUnavailable,
    onActive: (active) => streamActivity(sync, downloads, active),
  );
}

/// The player on the whole window. It owns its session, or borrows the one of
/// the page it was opened from.
class PlayerScreen extends ConsumerStatefulWidget {
  const PlayerScreen({super.key, required PlayRequest this.request}) : session = null;
  const PlayerScreen.shared({super.key, required PlayerSession this.session}) : request = null;

  final PlayRequest? request;
  final PlayerSession? session;

  @override
  ConsumerState<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends ConsumerState<PlayerScreen> {
  late PlayerSession _session;
  bool get _shared => widget.session != null;

  /// Windows only: the window covers the taskbar.
  bool _native = false;

  @override
  void initState() {
    super.initState();
    if (_shared) {
      _session = widget.session!;
      if (Platform.isWindows) _setNative(true);
    } else {
      final direct = ref.read(isTvProvider) && (ref.read(directVideoProvider).value ?? true);
      _session = createSession(ref, widget.request!, direct: direct)..addListener(_onSession);
      unawaited(_session.start());
    }
    if (Platform.isAndroid) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    }
  }

  /// The TV cannot show this video directly: it is drawn the usual way.
  void _onSession() {
    if (!_session.directFailed || _multi || !mounted) return;
    final failed = _session..removeListener(_onSession);
    final next = createSession(ref, failed.request);
    setState(() => _session = next);
    unawaited(() async {
      // The account may allow a single connection.
      await failed.close();
      if (!next.closed) await next.start(at: failed.handover);
      failed.dispose();
    }());
  }

  bool? _phone;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_phone != null) return;
    _phone = PhoneOrientation.isPhone(context, tv: ref.read(isTvProvider));
    if (_phone!) PhoneOrientation.landscape();
  }

  void _setNative(bool on) {
    _native = on;
    unawaited(on ? defaultEnterNativeFullscreen() : defaultExitNativeFullscreen());
  }

  @override
  void dispose() {
    if (_native) _setNative(false);
    if (!_shared) _session.dispose();
    if (Platform.isAndroid) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    if (_phone ?? false) {
      PhoneOrientation.portrait();
      // A page with the player stays upright until that player closes.
      if (!_shared) PhoneOrientation.release();
    }
    super.dispose();
  }

  void _toggleFullscreen() {
    if (_shared) {
      Navigator.of(context).pop();
    } else {
      setState(() => _setNative(!_native));
    }
  }

  /// The video is shown by a screen opened above: multi-view, small window.
  bool _multi = false;

  Future<void> _openMulti() async {
    if (_multi) return;
    setState(() => _multi = true);
    await openMultiView(context, _session, fromPage: false);
    if (mounted) setState(() => _multi = false);
    _onSession();
  }

  Future<void> _openPip() async {
    if (_multi) return;
    setState(() => _multi = true);
    final full = _native;
    if (full) await defaultExitNativeFullscreen();
    if (!mounted) return;
    final close = await openPip(context, _session);
    if (!mounted) return;
    if (full && !close) await defaultEnterNativeFullscreen();
    if (!mounted) return;
    if (close && !_shared) return Navigator.of(context).pop();
    setState(() => _multi = false);
    if (close) {
      ref.read(playerSlotProvider).close?.call();
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    body: _multi
        ? null
        : PlayerSurface(
            key: ObjectKey(_session),
            session: _session,
            embedded: false,
            fullscreen: _shared || _native,
            onToggleFullscreen: _shared || Platform.isWindows ? _toggleFullscreen : null,
            onMultiView: _openMulti,
            onPip: _openPip,
            onClose: () => Navigator.of(context).maybePop(),
          ),
  );
}

/// The video with its controls, on the whole screen or inside a page.
class PlayerSurface extends ConsumerStatefulWidget {
  const PlayerSurface({
    super.key,
    required this.session,
    required this.embedded,
    required this.fullscreen,
    required this.onToggleFullscreen,
    required this.onMultiView,
    required this.onPip,
    required this.onClose,
  });

  final PlayerSession session;
  final bool embedded;
  final bool fullscreen;
  final VoidCallback? onToggleFullscreen;
  final VoidCallback onMultiView;
  final VoidCallback onPip;
  final VoidCallback onClose;

  @override
  ConsumerState<PlayerSurface> createState() => _PlayerSurfaceState();
}

class _PlayerSurfaceState extends ConsumerState<PlayerSurface> {
  PlayerSession get _session => widget.session;
  final _rootFocus = FocusNode(debugLabel: 'player');
  late final _select = SelectKeyHandler(onPress: _onOk, onLongPress: _openOptions);
  Timer? _hideTimer;
  Timer? _noticeTimer;
  bool _aspectNotice = false;
  Size _box = Size.zero;
  bool _controls = true;
  final _videoKey = GlobalKey();
  int _seekRepeats = 0;
  double? _volumeDragStart;

  /// Shown for a moment after an arrow key changed the volume.
  double? _volumeNotice;
  Timer? _volumeTimer;
  (DateTime, Offset)? _lastClick;
  double _width = 0;

  /// Shown while the left half is dragged (LEC-09).
  double? _brightness;
  bool _brightnessChanged = false;
  bool _dimming = false;
  late final StreamSubscription<RecordingEnd> _recordings;

  static final _mouse = Platform.isWindows;

  @override
  void initState() {
    super.initState();
    _session.addListener(_onSession);
    _recordings = _session.recordings.listen(_onRecordingEnd);
    _showControls();
  }

  @override
  void dispose() {
    _noticeTimer?.cancel();
    _volumeTimer?.cancel();
    _hideTimer?.cancel();
    unawaited(_recordings.cancel());
    if (_brightnessChanged) unawaited(PlatformBridge.setBrightness(null));
    _select.dispose();
    _session.removeListener(_onSession);
    _rootFocus.dispose();
    super.dispose();
  }

  void _onSession() {
    if (mounted) setState(() {});
  }

  void _onRecordingEnd(RecordingEnd end) {
    if (!mounted) return;
    final l = context.l10n;
    showMessage(
      context,
      [
        if (end.error != null)
          switch (end.error!) {
            RecordingError.unsupported => l.recordUnsupported,
            RecordingError.network => l.recordCut,
            RecordingError.disk => l.recordDisk,
          },
        if (end.file != null) l.recordSaved(end.file!.path),
      ].join(' '),
    );
  }

  Future<void> _toggleRecording() async {
    if (_session.recorder != null) return _session.stopRecording();
    final folder = await ref.read(recordFolderProvider.future);
    await _session.startRecording(folder);
  }

  Future<void> _startDimming() async {
    _dimming = true;
    final v = await PlatformBridge.brightness();
    if (mounted && _dimming) setState(() => _brightness = v);
  }

  void _dim(double dy) {
    final v = _brightness;
    if (v == null) return;
    // Never fully dark: the way back would not be visible.
    final next = (v - dy * 0.004).clamp(0.02, 1.0);
    _brightnessChanged = true;
    setState(() => _brightness = next);
    unawaited(PlatformBridge.setBrightness(next));
  }

  /// LEC-07: controls hide after 4 s and come back on the first action.
  void _showControls() {
    _hideTimer?.cancel();
    if (!_controls) setState(() => _controls = true);
    _hideTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && _session.player.state.playing) setState(() => _controls = false);
    });
  }

  void _toggleControls() {
    if (_controls) {
      _hideTimer?.cancel();
      setState(() => _controls = false);
    } else {
      _showControls();
    }
  }

  void _onOk() {
    unawaited(_session.togglePlay());
    _showControls();
  }

  /// On a PC two clicks pause or resume, one only shows the controls. Counted
  /// here and not by [GestureDetector.onDoubleTap], which would hold back every
  /// button over the video and take two quick presses of one for itself.
  void _onClick(TapUpDetails d) {
    final last = _lastClick;
    final now = DateTime.now();
    if (last != null &&
        now.difference(last.$1) < const Duration(milliseconds: 500) &&
        (d.localPosition - last.$2).distance < 40) {
      _lastClick = null;
      return _onOk();
    }
    _lastClick = (now, d.localPosition);
    _showControls();
  }

  void _stepVolume({required bool up, required bool held}) {
    final v = PlayerSession.steppedVolume(_volumeNotice ?? _session.player.state.volume, up: up, held: held);
    unawaited(_session.setVolume(v));
    setState(() => _volumeNotice = v);
    _volumeTimer?.cancel();
    _volumeTimer = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) setState(() => _volumeNotice = null);
    });
  }

  bool get _panelShown => _session.error != null || _session.nextEpisodeCountdown != null;

  /// Many TVs have no small window: no button for it there.
  VoidCallback? get _pip => (ref.read(canPipProvider).value ?? false) ? widget.onPip : null;

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    final k = e.logicalKey;
    final down = e is KeyDownEvent || e is KeyRepeatEvent;

    // Media and PC keys work everywhere (PLT-06).
    if (e is KeyDownEvent) {
      if (k == LogicalKeyboardKey.mediaPlayPause || k == LogicalKeyboardKey.space) {
        _onOk();
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.mediaPlay) {
        if (!_session.player.state.playing) unawaited(_session.togglePlay());
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.mediaPause) {
        unawaited(_session.player.pause());
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.keyM) {
        _volumeNotice = null;
        unawaited(_session.toggleMute());
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.keyA) {
        _cycleAspect();
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.keyF && widget.onToggleFullscreen != null) {
        widget.onToggleFullscreen!();
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.escape && !widget.embedded) {
        // Leaves full screen first, then the player.
        widget.fullscreen ? widget.onToggleFullscreen!() : widget.onClose();
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.channelUp) {
        unawaited(_session.zap(1));
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.channelDown) {
        unawaited(_session.zap(-1));
        return KeyEventResult.handled;
      }
    }

    if (_mouse && !_panelShown) {
      if (k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.arrowDown) {
        if (down) {
          _stepVolume(up: k == LogicalKeyboardKey.arrowUp, held: e is KeyRepeatEvent);
        } else {
          unawaited(_session.keepVolume());
        }
        return KeyEventResult.handled;
      }
      // The arrows being taken, these change channel on a keyboard.
      if (_session.isLive && e is KeyDownEvent && (k == LogicalKeyboardKey.pageUp || k == LogicalKeyboardKey.pageDown)) {
        unawaited(_session.zap(k == LogicalKeyboardKey.pageUp ? 1 : -1));
        _showControls();
        return KeyEventResult.handled;
      }
    }

    // Inside a page the arrows and OK move around the page.
    if (widget.embedded && (_session.isLive || k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.arrowDown)) {
      return KeyEventResult.ignored;
    }

    if (_session.isLive) {
      if (e is KeyDownEvent && k == LogicalKeyboardKey.arrowUp) {
        unawaited(_session.zap(1));
        _showControls();
        return KeyEventResult.handled;
      }
      if (e is KeyDownEvent && k == LogicalKeyboardKey.arrowDown) {
        unawaited(_session.zap(-1));
        _showControls();
        return KeyEventResult.handled;
      }
      if (_panelShown) return KeyEventResult.ignored; // let the remote reach the buttons
      if (e is KeyDownEvent && k == LogicalKeyboardKey.arrowLeft) {
        _openChannelList();
        return KeyEventResult.handled;
      }
      if (e is KeyDownEvent && k == LogicalKeyboardKey.arrowRight) {
        _openProgramme(); // section 6: right shows the current programme
        return KeyEventResult.handled;
      }
      if (e is KeyDownEvent && k == LogicalKeyboardKey.backspace) {
        unawaited(_session.previousChannel());
        return KeyEventResult.handled;
      }
    } else {
      if (_panelShown) return KeyEventResult.ignored;
      // LEC-02: 10 s steps, faster while the key is held.
      if (down &&
          (k == LogicalKeyboardKey.arrowLeft ||
              k == LogicalKeyboardKey.arrowRight ||
              k == LogicalKeyboardKey.mediaRewind ||
              k == LogicalKeyboardKey.mediaFastForward)) {
        _seekRepeats = e is KeyRepeatEvent ? _seekRepeats + 1 : 0;
        final step = _seekRepeats > 20 ? 60 : (_seekRepeats > 6 ? 30 : 10);
        final back = k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.mediaRewind;
        unawaited(_session.seekBy(Duration(seconds: back ? -step : step)));
        _showControls();
        return KeyEventResult.handled;
      }
      if (e is KeyDownEvent && (k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.arrowDown)) {
        _showControls();
        return KeyEventResult.handled;
      }
    }
    if (_panelShown) return KeyEventResult.ignored;
    return _select.handle(e);
  }

  // ---- overlays ---------------------------------------------------------------------------

  /// DIR-04: the channel list opens over the video, which keeps playing.
  Future<void> _openChannelList() async {
    final r = _session.request;
    if (r is! LivePlayRequest) return;
    _hideTimer?.cancel();
    final picked = await pickChannel(context, accounts: [r.account], account: r.account, current: r);
    // Choosing what is already on only closes the list.
    if (picked != null && picked.channels[picked.index].id != _session.channel?.id) {
      unawaited(_session.switchTo(picked));
    }
    if (!mounted) return;
    _rootFocus.requestFocus();
    _showControls();
  }

  Future<void> _openProgramme() async {
    final ch = _session.channel;
    if (ch == null) return;
    _hideTimer?.cancel();
    await showProgrammeSheet(context, account: _session.request.account, channel: ch, programmes: _session.programmes);
    _rootFocus.requestFocus();
    _showControls();
  }

  Future<void> _openOptions() async {
    _hideTimer?.cancel();
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      constraints: const BoxConstraints(maxWidth: 640),
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _OptionsSheet(session: _session, onMultiView: widget.onMultiView, onPip: _pip),
    );
    // The multi-view screen may have taken the place of this one.
    if (!mounted) return;
    _rootFocus.requestFocus();
    _showControls();
  }

  /// One press per format, with its name on the picture.
  void _cycleAspect() {
    _session.cycleAspect(_box);
    _showControls();
    setState(() => _aspectNotice = true);
    _noticeTimer?.cancel();
    _noticeTimer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _aspectNotice = false);
    });
  }

  Future<void> _openExternal() async {
    final stream = await _session.currentStream();
    await _session.player.pause();
    final ok = await PlatformBridge.openExternal(stream.url, title: _session.title);
    if (!ok && mounted) showMessage(context, context.l10n.externalUnavailable);
  }

  // ---- build ---------------------------------------------------------------------------------

  /// Subtitles move up while the buttons are shown over the bottom of the video.
  Widget _video() {
    final s = _session;
    final fit = switch (s.aspect) {
      AspectMode.fit => BoxFit.contain,
      AspectMode.fill => BoxFit.cover,
      _ => BoxFit.fill,
    };
    final video = SessionVideo(
      key: _videoKey,
      session: s,
      fit: fit,
      resume: s.isLive,
      subtitleBottom: _controls ? (widget.embedded ? 120 : 140) : 24,
    );
    return switch (s.aspect) {
      AspectMode.ratio169 => Center(
        child: AspectRatio(aspectRatio: 16 / 9, child: video),
      ),
      AspectMode.ratio43 => Center(
        child: AspectRatio(aspectRatio: 4 / 3, child: video),
      ),
      _ => video,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final s = _session;
    ref.watch(canPipProvider);
    final buffering = s.opening || (s.player.state.buffering && s.error == null);
    final bar = _Controls(
      session: s,
      embedded: widget.embedded,
      fullscreen: widget.fullscreen,
      onToggleFullscreen: widget.onToggleFullscreen,
      onMultiView: widget.onMultiView,
      onPip: _pip,
      onRecord: s.isLive && Platform.isWindows ? _toggleRecording : null,
      onClose: widget.onClose,
      onChannels: _openChannelList,
      onProgramme: _openProgramme,
      onOptions: _openOptions,
      onAspect: _cycleAspect,
      onExternal: _openExternal,
    );
    final pillTop = !_controls ? 32.0 : (widget.embedded ? 58.0 : 96.0);
    return Focus(
      focusNode: _rootFocus,
      autofocus: !widget.embedded,
      onKeyEvent: _onKey,
      child: MouseRegion(
        cursor: _controls || widget.embedded ? MouseCursor.defer : SystemMouseCursors.none,
        onHover: (_) => _showControls(),
        onExit: (_) {
          if (widget.embedded && s.player.state.playing && mounted) setState(() => _controls = false);
        },
        child: LayoutBuilder(
          builder: (context, c) {
            _width = c.maxWidth;
            _box = c.biggest;
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) {
                _rootFocus.requestFocus();
                _mouse ? _onClick(d) : _toggleControls();
              },
              onDoubleTapDown: s.isLive || _mouse
                  ? null
                  : (d) {
                      if (d.localPosition.dx < _width / 3) unawaited(s.seekBy(const Duration(seconds: -10)));
                      if (d.localPosition.dx > _width * 2 / 3) unawaited(s.seekBy(const Duration(seconds: 10)));
                    },
              onDoubleTap: s.isLive || _mouse ? null : () {},
              // DIR-03 on mobile: swipe to change channel.
              onHorizontalDragEnd: s.isLive && !_mouse
                  ? (d) {
                      final v = d.primaryVelocity ?? 0;
                      if (v.abs() > 300) unawaited(s.zap(v < 0 ? 1 : -1));
                    }
                  : null,
              // LEC-09: volume on the right half, brightness on the left one
              // of a phone. Inside a page the same
              // gesture scrolls the page.
              onVerticalDragStart: widget.embedded
                  ? null
                  : (d) {
                      final right = d.localPosition.dx > _width / 2;
                      _volumeDragStart = right ? s.player.state.volume : null;
                      if (!right && Platform.isAndroid) unawaited(_startDimming());
                    },
              onVerticalDragUpdate: widget.embedded
                  ? null
                  : (d) {
                      if (_volumeDragStart == null) return _dim(d.delta.dy);
                      final v = s.player.state.volume - d.delta.dy * 0.5;
                      unawaited(s.setVolume(v));
                      setState(() {});
                    },
              onVerticalDragEnd: widget.embedded ? null : (_) => setState(() {
                      if (_volumeDragStart != null) unawaited(s.keepVolume());
                      _volumeDragStart = null;
                      _brightness = null;
                      _dimming = false;
                    }),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _video(),
                  if (buffering && s.reconnectAttempt == 0) const Center(child: CircularProgressIndicator()),
                  if (s.reconnectAttempt > 0 && s.error == null)
                    _Pill(text: l.reconnecting(s.reconnectAttempt, PlayerSession.maxReconnects), top: pillTop),
                  if (s.caughtUp && s.error == null && s.reconnectAttempt == 0) _Pill(text: l.pauseTooLong, top: pillTop),
                  if (_volumeDragStart != null || _volumeNotice != null)
                    IgnorePointer(
                      child: _Pill(
                        text: '🔊 ${(_volumeNotice ?? s.player.state.volume).round()} %',
                        alignment: Alignment.centerRight,
                      ),
                    ),
                  if (_brightness != null)
                    _Pill(text: '☀ ${(_brightness! * 100).round()} %', alignment: Alignment.centerLeft),
                  AnimatedOpacity(
                    opacity: _controls && s.error == null ? 1 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: IgnorePointer(ignoring: !_controls || s.error != null, child: bar),
                  ),
                  if (s.recorder != null && !_controls)
                    IgnorePointer(
                      child: Align(
                        alignment: Alignment.topRight,
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: _RecordingTime(recorder: s.recorder!),
                        ),
                      ),
                    ),
                  if (_aspectNotice && s.error == null)
                    IgnorePointer(child: _Pill(text: aspectLabel(l, s.aspect), top: pillTop)),
                  if (s.error != null) _ErrorPanel(session: s, onClose: widget.onClose),
                  if (s.nextEpisodeCountdown != null) _NextEpisodePanel(session: s),
                  if (s.lighter != null && s.error == null) _LighterPanel(session: s, channel: s.lighter!),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

String aspectLabel(AppLocalizations l, AspectMode mode) => switch (mode) {
  AspectMode.fit => l.aspectFit,
  AspectMode.fill => l.aspectFill,
  AspectMode.stretch => l.aspectStretch,
  AspectMode.ratio169 => l.aspect169,
  AspectMode.ratio43 => l.aspect43,
};

String playbackErrorMessage(AppLocalizations l, PlaybackError e) => switch (e) {
  PlaybackError.streamDead => l.errorStreamDead,
  PlaybackError.accessDenied => l.errorAccessDenied,
  PlaybackError.tooManyConnections => l.errorTooManyConnections,
  PlaybackError.noNetwork => l.errorNoNetwork,
};

class _Pill extends StatelessWidget {
  const _Pill({required this.text, this.alignment = Alignment.topCenter, this.top = 32});

  final String text;
  final Alignment alignment;

  /// Lower while the controls are shown: the time is there.
  final double top;

  @override
  Widget build(BuildContext context) => Align(
    alignment: alignment,
    child: Container(
      margin: EdgeInsets.fromLTRB(32, top, 32, 32),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(24)),
      child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 16)),
    ),
  );
}

/// Icon button for mouse and touch only: the remote drives the player with
/// its keys, so these never take keyboard focus.
class _PointerButton extends StatelessWidget {
  const _PointerButton({required this.icon, required this.tooltip, required this.onPressed, this.size = 30});

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeFocus(
    child: IconButton(tooltip: tooltip, iconSize: size, color: Colors.white, onPressed: onPressed, icon: Icon(icon)),
  );
}

class _Gradient extends StatelessWidget {
  const _Gradient({required this.child, required this.top, required this.safe});

  final Widget child;
  final bool top;
  final bool safe;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: top ? Alignment.topCenter : Alignment.bottomCenter,
        end: top ? Alignment.bottomCenter : Alignment.topCenter,
        colors: const [Colors.black87, Colors.transparent],
      ),
    ),
    child: safe ? SafeArea(child: child) : child,
  );
}

/// Red dot and time since the recording began.
class _RecordingTime extends StatelessWidget {
  const _RecordingTime({required this.recorder});

  final LiveRecorder recorder;

  @override
  Widget build(BuildContext context) => StreamBuilder<void>(
    stream: Stream<void>.periodic(const Duration(seconds: 1)),
    builder: (context, _) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.fiber_manual_record_rounded, color: _recordRed, size: 18),
        const SizedBox(width: 6),
        Text(formatClock(DateTime.now().difference(recorder.startedAt)), style: _clockStyle),
      ],
    ),
  );
}

const _recordRed = Color(0xFFFF4B55);

/// Starts and stops a recording (ENR-01).
class _RecordButton extends StatelessWidget {
  const _RecordButton({required this.session, required this.onPressed});

  final PlayerSession session;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final recorder = session.recorder;
    if (recorder == null) {
      return _PointerButton(
        icon: Icons.radio_button_checked_rounded,
        tooltip: l.record,
        size: 26,
        onPressed: session.opening || session.error != null ? null : onPressed,
      );
    }
    return Tooltip(
      message: l.recordStop,
      child: ExcludeFocus(
        child: TextButton(
          style: TextButton.styleFrom(backgroundColor: Colors.black54, minimumSize: const Size(48, 40)),
          onPressed: onPressed,
          child: _RecordingTime(recorder: recorder),
        ),
      ),
    );
  }
}

/// Everything drawn over the video. The remote drives the player with its
/// keys, so nothing here takes the focus.
class _Controls extends StatelessWidget {
  const _Controls({
    required this.session,
    required this.embedded,
    required this.fullscreen,
    required this.onToggleFullscreen,
    required this.onMultiView,
    required this.onPip,
    required this.onRecord,
    required this.onClose,
    required this.onChannels,
    required this.onProgramme,
    required this.onOptions,
    required this.onAspect,
    required this.onExternal,
  });

  final PlayerSession session;
  final bool embedded;
  final bool fullscreen;
  final VoidCallback? onToggleFullscreen;
  final VoidCallback onMultiView;
  final VoidCallback? onPip;
  final VoidCallback? onRecord;
  final VoidCallback onClose;
  final VoidCallback onChannels;
  final VoidCallback onProgramme;
  final VoidCallback onOptions;
  final VoidCallback onAspect;
  final VoidCallback onExternal;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final live = session.isLive;
    return LayoutBuilder(
      builder: (context, c) {
        // Room for every button on one line; PCs have a volume slider too.
        final compact = c.maxWidth < (Platform.isWindows ? 760 : 700);
        return Stack(
          children: [
            Align(
              alignment: Alignment.topCenter,
              child: _Gradient(
                top: true,
                safe: !embedded,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(8, embedded ? 6 : 10, 8, embedded ? 16 : 36),
                  child: _topBar(context),
                ),
              ),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: _Gradient(
                top: false,
                safe: !embedded,
                child: Padding(
                  padding: compact
                      ? const EdgeInsets.fromLTRB(6, 24, 6, 6)
                      : const EdgeInsets.fromLTRB(28, 48, 28, 18),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (live) _LiveInfo(session: session, compact: compact) else _SeekBar(session: session),
                      SizedBox(height: compact ? 2 : 10),
                      Row(
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                if (Platform.isWindows) _VolumeControl(session: session, slider: !compact),
                                _PointerButton(
                                  icon: Icons.aspect_ratio_rounded,
                                  tooltip: '${l.aspectRatio} : ${aspectLabel(l, session.aspect)}',
                                  size: 24,
                                  onPressed: onAspect,
                                ),
                              ],
                            ),
                          ),
                          ..._transport(context, compact),
                          Expanded(
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                if (!live && !compact) _SpeedButton(session: session),
                                _PointerButton(
                                  icon: Icons.tune_rounded,
                                  tooltip: l.audioTrack,
                                  size: 24,
                                  onPressed: onOptions,
                                ),
                                if (onToggleFullscreen != null)
                                  _PointerButton(
                                    icon: fullscreen ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded,
                                    tooltip: fullscreen ? l.exitFullscreen : l.fullscreen,
                                    size: 28,
                                    onPressed: onToggleFullscreen,
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// Title, time in the middle and buttons. Where the buttons reach the middle,
  /// the time goes below them, or to the free left side inside a page.
  Widget _topBar(BuildContext context) {
    final l = context.l10n;
    final live = session.isLive;
    final buttons = [
        if (live) ...[
          if (!embedded)
            _PointerButton(icon: Icons.list_rounded, tooltip: l.channelList, onPressed: onChannels),
          _PointerButton(
            icon: Icons.info_outline_rounded,
            tooltip: l.programmeInfo,
            onPressed: onProgramme,
          ),
          if (session.hasPreviousChannel)
            _PointerButton(
              icon: Icons.history,
              tooltip: l.previousChannel,
              onPressed: session.previousChannel,
            ),
        ],
        if (onRecord != null) _RecordButton(session: session, onPressed: onRecord!),
        if (onPip != null)
          _PointerButton(
            icon: Icons.picture_in_picture_alt_rounded,
            tooltip: l.pip,
            size: 26,
            onPressed: onPip!,
          ),
        _PointerButton(icon: Icons.grid_view_rounded, tooltip: l.multiView, size: 26, onPressed: onMultiView),
        _PointerButton(icon: Icons.open_in_new_rounded, tooltip: l.openExternal, onPressed: onExternal),
    ];
    final time = CurrentTime(
      style: _clockStyle.copyWith(fontSize: embedded ? 15 : 20, shadows: const [Shadow(blurRadius: 6)]),
    );
    final title = [
      _PointerButton(
        icon: Icons.arrow_back_rounded,
        tooltip: MaterialLocalizations.of(context).backButtonTooltip,
        onPressed: onClose,
      ),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          splitDisplayName(session.title).title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(color: Colors.white),
        ),
      ),
    ];
    return LayoutBuilder(
      builder: (context, c) {
        final count = (live ? (embedded ? 1 : 2) + (session.hasPreviousChannel ? 1 : 0) : 0) +
            (onRecord != null ? 1 : 0) +
            (onPip != null ? 1 : 0) +
            2;
        // 48 a button, more for the time of a recording, and half the clock.
        final centred = c.maxWidth / 2 > count * 48 + (session.recorder != null ? 60 : 0) + 40;
        if (centred) {
          return Row(
            children: [
              Expanded(child: Row(children: embedded ? const [] : title)),
              Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: time),
              Expanded(
                child: Row(mainAxisAlignment: MainAxisAlignment.end, children: buttons),
              ),
            ],
          );
        }
        if (embedded) {
          return Row(children: [const SizedBox(width: 8), time, const Spacer(), ...buttons]);
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(children: [...title, ...buttons]),
            time,
          ],
        );
      },
    );
  }

  List<Widget> _transport(BuildContext context, bool compact) {
    final l = context.l10n;
    final request = session.request;
    final playing = session.player.state.playing;
    final gap = SizedBox(width: compact ? 2 : 12);
    final play = _PlayButton(playing: playing, size: compact ? 48 : 64, onPressed: session.togglePlay);
    if (request is LivePlayRequest) {
      final several = request.channels.length > 1;
      return [
        if (several)
          _PointerButton(
            icon: Icons.skip_previous_rounded,
            tooltip: l.previousChannel,
            onPressed: () => session.zap(-1),
          ),
        gap,
        play,
        gap,
        if (several)
          _PointerButton(icon: Icons.skip_next_rounded, tooltip: l.nextChannel, onPressed: () => session.zap(1)),
      ];
    }
    final episodes = request is EpisodePlayRequest && !compact;
    return [
      if (episodes) ...[
        _PointerButton(
          icon: Icons.skip_previous_rounded,
          tooltip: l.previousEpisode,
          onPressed: request.index > 0 ? session.playPreviousEpisode : null,
        ),
        gap,
      ],
      _PointerButton(
        icon: Icons.replay_10_rounded,
        tooltip: l.back10,
        onPressed: () => session.seekBy(const Duration(seconds: -10)),
      ),
      gap,
      play,
      gap,
      _PointerButton(
        icon: Icons.forward_10_rounded,
        tooltip: l.forward10,
        onPressed: () => session.seekBy(const Duration(seconds: 10)),
      ),
      if (episodes) ...[
        gap,
        _PointerButton(
          icon: Icons.skip_next_rounded,
          tooltip: l.nextEpisode,
          onPressed: request.next != null ? session.playNextEpisode : null,
        ),
      ],
    ];
  }
}

/// The one button that must be found at a glance.
class _PlayButton extends StatelessWidget {
  const _PlayButton({required this.playing, required this.size, required this.onPressed});

  final bool playing;
  final double size;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => ExcludeFocus(
    child: DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [BoxShadow(color: actionBlue.withValues(alpha: 0.5), blurRadius: 22, spreadRadius: 2)],
      ),
      child: IconButton.filled(
        tooltip: playing ? context.l10n.pause : context.l10n.play,
        style: IconButton.styleFrom(
          backgroundColor: actionBlue,
          foregroundColor: Colors.white,
          fixedSize: Size.square(size),
          padding: EdgeInsets.zero,
        ),
        iconSize: size * 0.56,
        onPressed: onPressed,
        icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
      ),
    ),
  );
}

const _clockStyle = TextStyle(
  color: Colors.white,
  fontSize: 14,
  fontWeight: FontWeight.w600,
  fontFeatures: [FontFeature.tabularFigures()],
);

/// Elapsed time, position and time left. Seeks once, when released.
class _SeekBar extends StatefulWidget {
  const _SeekBar({required this.session});

  final PlayerSession session;

  @override
  State<_SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<_SeekBar> {
  double? _dragged;

  @override
  Widget build(BuildContext context) {
    final p = widget.session.player;
    return StreamBuilder<Duration>(
      stream: p.stream.position,
      initialData: p.state.position,
      builder: (context, snap) {
        final total = p.state.duration;
        final max = total.inMilliseconds.toDouble();
        final value = (_dragged ?? (snap.data ?? Duration.zero).inMilliseconds.toDouble()).clamp(0.0, max);
        final position = Duration(milliseconds: value.round());
        return Row(
          children: [
            Text(formatClock(position), style: _clockStyle),
            Expanded(
              child: ExcludeFocus(
                child: SliderTheme(
                  data: _sliderTheme(5, 9),
                  child: Slider(
                    value: value,
                    max: max <= 0 ? 1 : max,
                    onChanged: max <= 0 ? null : (v) => setState(() => _dragged = v),
                    onChangeEnd: (v) async {
                      await widget.session.seekTo(Duration(milliseconds: v.round()));
                      if (mounted) setState(() => _dragged = null);
                    },
                  ),
                ),
              ),
            ),
            Text('-${formatClock(total - position)}', style: _clockStyle.copyWith(color: Colors.white70)),
          ],
        );
      },
    );
  }
}

SliderThemeData _sliderTheme(double track, double thumb) => SliderThemeData(
  trackHeight: track,
  activeTrackColor: accent,
  inactiveTrackColor: Colors.white24,
  disabledActiveTrackColor: Colors.white24,
  disabledInactiveTrackColor: Colors.white24,
  thumbColor: Colors.white,
  disabledThumbColor: Colors.white38,
  overlayColor: accent.withValues(alpha: 0.3),
  thumbShape: RoundSliderThumbShape(enabledThumbRadius: thumb),
  overlayShape: RoundSliderOverlayShape(overlayRadius: thumb * 1.9),
  trackShape: const RoundedRectSliderTrackShape(),
);

/// Amplified sound: a loud passage may be distorted.
const _louderColor = Color(0xFFFFB84D);

class _VolumeControl extends StatelessWidget {
  const _VolumeControl({required this.session, required this.slider});

  final PlayerSession session;
  final bool slider;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = session.player;
    return StreamBuilder<double>(
      stream: p.stream.volume,
      initialData: p.state.volume,
      builder: (context, snap) {
        final v = (snap.data ?? 100).clamp(0.0, PlayerSession.maxVolume);
        final louder = v > 100;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _PointerButton(
              icon: v == 0 ? Icons.volume_off_rounded : (v < 50 ? Icons.volume_down_rounded : Icons.volume_up_rounded),
              tooltip: v == 0 ? l.unmute : l.mute,
              size: 24,
              onPressed: session.toggleMute,
            ),
            if (slider)
              SizedBox(
                width: 120,
                child: ExcludeFocus(
                  child: SliderTheme(
                    data: _sliderTheme(4, 7).copyWith(activeTrackColor: louder ? _louderColor : Colors.white),
                    child: Slider(
                      value: v,
                      max: PlayerSession.maxVolume,
                      onChanged: (v) => session.setVolume((v - 100).abs() < 4 ? 100 : v),
                      onChangeEnd: (_) => session.keepVolume(),
                    ),
                  ),
                ),
              ),
            if (slider && louder) Text('${v.round()} %', style: _clockStyle.copyWith(color: _louderColor)),
          ],
        );
      },
    );
  }
}

class _SpeedButton extends StatelessWidget {
  const _SpeedButton({required this.session});

  final PlayerSession session;

  static String _label(double r) => '${r == r.roundToDouble() ? r.round() : r}×';

  @override
  Widget build(BuildContext context) => ExcludeFocus(
    child: StreamBuilder<double>(
      stream: session.player.stream.rate,
      initialData: session.player.state.rate,
      builder: (context, snap) => PopupMenuButton<double>(
        tooltip: context.l10n.playbackSpeed,
        initialValue: snap.data,
        onSelected: session.player.setRate,
        itemBuilder: (_) => [
          for (final r in const [0.5, 0.75, 1.0, 1.25, 1.5, 2.0]) PopupMenuItem(value: r, child: Text(_label(r))),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.speed_rounded, color: Colors.white, size: 24),
              const SizedBox(width: 6),
              Text(_label(snap.data ?? 1), style: _clockStyle),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Channel, current programme and the next one (DIR-02).
class _LiveInfo extends StatelessWidget {
  const _LiveInfo({required this.session, required this.compact});

  final PlayerSession session;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final ch = session.channel!;
    final now = session.currentProgramme;
    final next = session.nextProgramme;
    final white = Theme.of(context).textTheme.apply(bodyColor: Colors.white, displayColor: Colors.white);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (!compact) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Container(
              color: Colors.white10,
              width: 96,
              height: 72,
              padding: const EdgeInsets.all(6),
              child: NetImage(ch.logo, width: 84, fit: BoxFit.contain, placeholderIcon: Icons.live_tv),
            ),
          ),
          const SizedBox(width: 16),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  if (session.behind >= const Duration(seconds: 5))
                    _BackToLive(session: session)
                  else
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(color: const Color(0xFFD92D3A), borderRadius: BorderRadius.circular(5)),
                      child: Text(
                        l.liveBadge,
                        style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                    ),
                  const SizedBox(width: 8),
                  if (ch.number != null) Text('${ch.number}  ', style: white.titleMedium),
                  Expanded(
                    child: Text(
                      splitDisplayName(ch.name).title,
                      style: white.titleMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              if (now != null) ...[
                const SizedBox(height: 6),
                Text(
                  '${formatTimeOfDay(context, now.start)} – ${formatTimeOfDay(context, now.end)}  ${now.title}',
                  style: white.titleSmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                LinearProgressIndicator(
                  value: now.progressAt(DateTime.now()),
                  minHeight: 4,
                  backgroundColor: Colors.white24,
                ),
              ] else if (!compact) ...[
                const SizedBox(height: 6),
                Text(l.noEpg, style: white.bodyMedium?.copyWith(color: Colors.white70)),
              ],
              if (next != null && !compact) ...[
                const SizedBox(height: 6),
                Text(
                  '${l.upNext} · ${formatTimeOfDay(context, next.start)}  ${next.title}',
                  style: white.bodyMedium?.copyWith(color: Colors.white70),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Takes the place of the live badge after a pause: how late the picture is,
/// and the way back.
class _BackToLive extends StatelessWidget {
  const _BackToLive({required this.session});

  final PlayerSession session;

  @override
  Widget build(BuildContext context) => ExcludeFocus(
    child: TextButton.icon(
      style: TextButton.styleFrom(
        backgroundColor: Colors.white24,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 34),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()]),
      ),
      onPressed: session.goLive,
      icon: const Icon(Icons.fast_forward_rounded, size: 18),
      label: Text('${context.l10n.backToLive}  -${formatClock(session.behind)}'),
    ),
  );
}

class _ErrorPanel extends StatelessWidget {
  const _ErrorPanel({required this.session, required this.onClose});

  final PlayerSession session;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Container(
      color: Colors.black87,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(16),
      child: FocusTraversalGroup(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, color: Colors.white70, size: 40),
              const SizedBox(height: 8),
              Text(splitDisplayName(session.title).title, style: const TextStyle(color: Colors.white70)),
              const SizedBox(height: 8),
              Semantics(
                liveRegion: true,
                child: Text(
                  playbackErrorMessage(l, session.error!),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(color: Colors.white),
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                alignment: WrapAlignment.center,
                children: [
                  TvButton(
                    label: l.retry,
                    icon: Icons.refresh,
                    primary: true,
                    autofocus: true,
                    onPressed: session.retry,
                  ),
                  for (final v in session.variants)
                    TvButton(label: l.tryVariant(v.name), onPressed: () => session.playVariant(v)),
                  TvButton(label: l.close, onPressed: onClose),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The connection cannot keep up: a lighter quality of the channel, one press
/// away and never imposed.
class _LighterPanel extends StatelessWidget {
  const _LighterPanel({required this.session, required this.channel});

  final PlayerSession session;
  final ChannelRow channel;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Align(
      alignment: Alignment.topCenter,
      child: Container(
        margin: const EdgeInsets.all(12),
        padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
        decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(16)),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 6,
          children: [
            Text(l.slowConnection, style: const TextStyle(color: Colors.white)),
            TvButton(
              label: splitDisplayName(channel.name).title,
              primary: true,
              onPressed: () => session.playVariant(channel),
            ),
            IconButton(
              tooltip: l.close,
              color: Colors.white,
              icon: const Icon(Icons.close, size: 20),
              onPressed: session.dismissLighter,
            ),
          ],
        ),
      ),
    );
  }
}

class _NextEpisodePanel extends StatelessWidget {
  const _NextEpisodePanel({required this.session});

  final PlayerSession session;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final r = session.request as EpisodePlayRequest;
    final next = r.next!;
    return Align(
      alignment: Alignment.bottomRight,
      child: Container(
        margin: const EdgeInsets.all(16),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(16)),
        child: FocusTraversalGroup(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l.nextEpisodeIn(session.nextEpisodeCountdown ?? 0),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(color: Colors.white),
              ),
              const SizedBox(height: 4),
              Text(
                '${l.episodeCode(next.season, next.number)} · '
                '${episodeTitle(next.title, r.series.title, l.episodeNumber(next.number))}',
                style: const TextStyle(color: Colors.white70),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TvButton(label: l.playNow, primary: true, onPressed: session.playNextEpisode),
                  const SizedBox(width: 12),
                  TvButton(label: l.cancel, autofocus: true, onPressed: session.cancelNextEpisode),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Long press on OK: favorite, audio, subtitles, aspect ratio (LEC-03, LEC-04).
class _OptionsSheet extends ConsumerWidget {
  const _OptionsSheet({required this.session, required this.onMultiView, required this.onPip});

  final PlayerSession session;
  final VoidCallback onMultiView;
  final VoidCallback? onPip;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final tracks = session.player.state.tracks;
    final track = session.player.state.track;
    final audio = tracks.audio.where((t) => t.id != 'no').toList();
    final subs = tracks.subtitle.where((t) => t.id != 'auto').toList();
    final ch = session.channel;
    final favKeys = ch == null ? const <String>{} : ref.watch(favoriteKeysProvider(ch.accountId));
    final isFav = ch != null && favKeys.contains(favoriteKey(ContentKind.live, ch.externalId));

    String label(String id, String? title, String? language, int i) {
      if (id == 'no') return l.tracksOff;
      final parts = [?title, ?language];
      return parts.isEmpty ? l.trackNumber(i + 1) : parts.join(' · ');
    }

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
        child: ListView(
          shrinkWrap: true,
          children: [
            _VideoFactsLine(session: session),
            if (session.behind >= const Duration(seconds: 5))
              ListTile(
                leading: const Icon(Icons.fast_forward_rounded),
                title: Text(l.backToLive),
                onTap: () {
                  Navigator.pop(context);
                  unawaited(session.goLive());
                },
              ),
            if (ch != null)
              ListTile(
                autofocus: true,
                leading: Icon(isFav ? Icons.favorite : Icons.favorite_border),
                title: Text(isFav ? l.removeFavorite : l.addFavorite),
                onTap: () => toggleFavorite(ref, ch.accountId, ContentKind.live, ch.externalId),
              ),
            ListTile(
              leading: const Icon(Icons.grid_view_rounded),
              title: Text(l.multiView),
              onTap: () {
                Navigator.pop(context);
                onMultiView();
              },
            ),
            _LouderTile(session: session),
            if (onPip != null)
              ListTile(
                leading: const Icon(Icons.picture_in_picture_alt_rounded),
                title: Text(l.pip),
                onTap: () {
                  Navigator.pop(context);
                  onPip!();
                },
              ),
            if (audio.length > 1) ...[
              SectionTitle(l.audioTrack),
              for (final (i, t) in audio.indexed)
                ListTile(
                  autofocus: ch == null && i == 0,
                  leading: Icon(track.audio.id == t.id ? Icons.radio_button_checked : Icons.radio_button_off),
                  title: Text(label(t.id, t.title, t.language, i)),
                  onTap: () {
                    session.selectAudio(t);
                    Navigator.pop(context);
                  },
                ),
            ],
            if (subs.isNotEmpty) ...[
              SectionTitle(l.subtitles),
              for (final (i, t) in subs.indexed)
                ListTile(
                  leading: Icon(track.subtitle.id == t.id ? Icons.radio_button_checked : Icons.radio_button_off),
                  title: Text(label(t.id, t.title, t.language, i)),
                  onTap: () {
                    session.selectSubtitle(t);
                    Navigator.pop(context);
                  },
                ),
            ],
            SectionTitle(l.aspectRatio),
            for (final mode in AspectMode.values)
              ListTile(
                autofocus: ch == null && audio.length <= 1 && mode == AspectMode.fit,
                leading: Icon(session.aspect == mode ? Icons.radio_button_checked : Icons.radio_button_off),
                title: Text(aspectLabel(l, mode)),
                onTap: () {
                  session.setAspect(mode);
                  Navigator.pop(context);
                },
              ),
          ],
        ),
      ),
    );
  }
}

/// Amplifies a video whose sound is too quiet: a press goes to the next level.
class _LouderTile extends StatelessWidget {
  const _LouderTile({required this.session});

  final PlayerSession session;

  @override
  Widget build(BuildContext context) => StreamBuilder<double>(
    stream: session.player.stream.volume,
    initialData: session.player.state.volume,
    builder: (context, snap) {
      final v = snap.data ?? 100;
      final next = v < 125 ? 125.0 : (v < PlayerSession.maxVolume ? PlayerSession.maxVolume : 100.0);
      return ListTile(
        leading: Icon(Icons.volume_up_rounded, color: v > 100 ? _louderColor : null),
        title: Text(context.l10n.louder),
        trailing: Text('${v.round()} %', style: Theme.of(context).textTheme.titleMedium),
        onTap: () async {
          await session.setVolume(next);
          await session.keepVolume();
        },
      );
    },
  );
}

/// What the player decodes and how, refreshed every second: says where a video
/// that jerks loses its pictures.
class _VideoFactsLine extends StatefulWidget {
  const _VideoFactsLine({required this.session});

  final PlayerSession session;

  @override
  State<_VideoFactsLine> createState() => _VideoFactsLineState();
}

class _VideoFactsLineState extends State<_VideoFactsLine> {
  VideoFacts? _facts;
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _read());
    _read();
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  Future<void> _read() async {
    try {
      final facts = await widget.session.videoFacts();
      if (mounted) setState(() => _facts = facts);
    } catch (_) {
      // The player has just been closed.
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final f = _facts;
    final parts = [
      if (f != null) ...[
        if (f.codec != null) f.codec!.toUpperCase(),
        if (f.width != null && f.height != null) '${f.width} × ${f.height}',
        if (f.fps != null && f.fps! > 0) l.videoFps(f.fps!.round()),
        f.direct ? l.videoDirect : (f.hardware ? l.videoHardware : l.videoSoftware),
        l.videoDropped(f.dropped),
        ?f.audio,
      ],
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      child: Text(
        parts.join(' · '),
        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    );
  }
}
