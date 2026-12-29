import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../../app/providers.dart';
import '../../data/kinds.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/platform_bridge.dart';
import '../../ui/focus.dart';
import '../../ui/widgets.dart';
import '../live/programme_sheet.dart';
import 'play_request.dart';
import 'player_session.dart';

Future<void> openPlayer(BuildContext context, PlayRequest request) =>
    Navigator.of(context).push(PageRouteBuilder<void>(
      pageBuilder: (_, _, _) => PlayerScreen(request: request),
      transitionDuration: const Duration(milliseconds: 150),
      transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
    ));

class PlayerScreen extends ConsumerStatefulWidget {
  const PlayerScreen({super.key, required this.request});

  final PlayRequest request;

  @override
  ConsumerState<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends ConsumerState<PlayerScreen> {
  late final PlayerSession _session;
  final _rootFocus = FocusNode(debugLabel: 'player');
  late final _select = SelectKeyHandler(onPress: _onOk, onLongPress: _openOptions);
  Timer? _hideTimer;
  bool _controls = true;
  int _seekRepeats = 0;
  double? _volumeDragStart;

  @override
  void initState() {
    super.initState();
    _session = PlayerSession(
      request: widget.request,
      db: ref.read(databaseProvider),
      content: ref.read(contentServiceProvider),
      profileId: ref.read(activeProfileIdProvider),
      hardwareDecoding: ref.read(hardwareDecodingProvider).value ?? true,
    )..addListener(_onSession);
    unawaited(_session.start());
    _showControls();
    if (Platform.isAndroid) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      // PLT-04: phones play in landscape, either way up.
      if (!ref.read(isTvProvider)) {
        SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
      }
    }
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _select.dispose();
    _session
      ..removeListener(_onSession)
      ..dispose();
    _rootFocus.dispose();
    if (Platform.isAndroid) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      SystemChrome.setPreferredOrientations(const []);
    }
    super.dispose();
  }

  void _onSession() {
    if (mounted) setState(() {});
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

  bool get _panelShown => _session.error != null || _session.nextEpisodeCountdown != null;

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
        unawaited(_session.player.play());
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.mediaPause) {
        unawaited(_session.player.pause());
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.keyM) {
        unawaited(_session.player.setVolume(_session.player.state.volume > 0 ? 0 : 100));
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.escape) {
        Navigator.of(context).maybePop();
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
      if (down && (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.arrowRight ||
          k == LogicalKeyboardKey.mediaRewind || k == LogicalKeyboardKey.mediaFastForward)) {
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
    final picked = await showGeneralDialog<int>(
      context: context,
      barrierDismissible: true,
      barrierLabel: context.l10n.close,
      barrierColor: Colors.black38,
      transitionDuration: const Duration(milliseconds: 160),
      pageBuilder: (c, _, _) => _ChannelListPanel(request: r),
      transitionBuilder: (_, a, _, child) => SlideTransition(
        position: Tween(begin: const Offset(-0.2, 0), end: Offset.zero).animate(a),
        child: FadeTransition(opacity: a, child: child),
      ),
    );
    if (picked != null) await _session.jumpTo(picked);
    _rootFocus.requestFocus();
    _showControls();
  }

  Future<void> _openProgramme() async {
    final ch = _session.channel;
    if (ch == null) return;
    _hideTimer?.cancel();
    await showProgrammeSheet(context, channelName: splitDisplayName(ch.name).title, programmes: _session.programmes);
    _rootFocus.requestFocus();
    _showControls();
  }

  Future<void> _openOptions() async {
    _hideTimer?.cancel();
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _OptionsSheet(session: _session),
    );
    _rootFocus.requestFocus();
    _showControls();
  }

  Future<void> _openExternal() async {
    final stream = await _session.currentStream();
    await _session.player.pause();
    final ok = await PlatformBridge.openExternal(stream.url, title: _session.title);
    if (!ok && mounted) showMessage(context, context.l10n.externalUnavailable);
  }

  // ---- build ---------------------------------------------------------------------------------

  Widget _video() {
    final s = _session;
    final fit = switch (s.aspect) {
      AspectMode.fit => BoxFit.contain,
      AspectMode.fill => BoxFit.cover,
      _ => BoxFit.fill,
    };
    final video = Video(
      controller: s.controller,
      controls: NoVideoControls,
      fit: fit,
      // Section 5.7: leaving the app pauses the video.
      pauseUponEnteringBackgroundMode: true,
    );
    return switch (s.aspect) {
      AspectMode.ratio169 => Center(child: AspectRatio(aspectRatio: 16 / 9, child: video)),
      AspectMode.ratio43 => Center(child: AspectRatio(aspectRatio: 4 / 3, child: video)),
      _ => video,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final s = _session;
    final buffering = s.opening || (s.player.state.buffering && s.error == null);
    return Scaffold(
      backgroundColor: Colors.black,
      body: Focus(
        focusNode: _rootFocus,
        autofocus: true,
        onKeyEvent: _onKey,
        child: MouseRegion(
          onHover: (_) => _showControls(),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _toggleControls,
            onDoubleTapDown: s.isLive
                ? null
                : (d) {
                    final w = MediaQuery.sizeOf(context).width;
                    if (d.localPosition.dx < w / 3) unawaited(s.seekBy(const Duration(seconds: -10)));
                    if (d.localPosition.dx > w * 2 / 3) unawaited(s.seekBy(const Duration(seconds: 10)));
                  },
            onDoubleTap: s.isLive ? null : () {},
            // DIR-03 on mobile: swipe to change channel.
            onHorizontalDragEnd: s.isLive
                ? (d) {
                    final v = d.primaryVelocity ?? 0;
                    if (v.abs() > 300) unawaited(s.zap(v < 0 ? 1 : -1));
                  }
                : null,
            // LEC-09: volume on the right half.
            onVerticalDragStart: (d) {
              final w = MediaQuery.sizeOf(context).width;
              _volumeDragStart = d.localPosition.dx > w / 2 ? s.player.state.volume : null;
            },
            onVerticalDragUpdate: (d) {
              if (_volumeDragStart == null) return;
              final v = (s.player.state.volume - d.delta.dy * 0.5).clamp(0.0, 100.0);
              unawaited(s.player.setVolume(v));
              setState(() {});
            },
            child: Stack(
              fit: StackFit.expand,
              children: [
                _video(),
                if (buffering && s.reconnectAttempt == 0)
                  const Center(child: CircularProgressIndicator()),
                if (s.reconnectAttempt > 0 && s.error == null)
                  _Pill(text: l.reconnecting(s.reconnectAttempt, PlayerSession.maxReconnects)),
                if (_volumeDragStart != null)
                  _Pill(text: '🔊 ${s.player.state.volume.round()} %', alignment: Alignment.centerRight),
                AnimatedOpacity(
                  opacity: _controls && s.error == null ? 1 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: IgnorePointer(
                    ignoring: !_controls,
                    child: s.isLive
                        ? _LiveBar(
                            session: s,
                            onChannels: _openChannelList,
                            onProgramme: _openProgramme,
                            onOptions: _openOptions,
                            onExternal: _openExternal,
                          )
                        : _VodBar(session: s, onOptions: _openOptions, onExternal: _openExternal),
                  ),
                ),
                if (s.error != null) _ErrorPanel(session: s),
                if (s.nextEpisodeCountdown != null) _NextEpisodePanel(session: s),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String playbackErrorMessage(AppLocalizations l, PlaybackError e) => switch (e) {
      PlaybackError.streamDead => l.errorStreamDead,
      PlaybackError.accessDenied => l.errorAccessDenied,
      PlaybackError.tooManyConnections => l.errorTooManyConnections,
      PlaybackError.noNetwork => l.errorNoNetwork,
    };

class _Pill extends StatelessWidget {
  const _Pill({required this.text, this.alignment = Alignment.topCenter});

  final String text;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) => Align(
        alignment: alignment,
        child: Container(
          margin: const EdgeInsets.all(32),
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
        child: IconButton(
          tooltip: tooltip,
          iconSize: size,
          color: Colors.white,
          onPressed: onPressed,
          icon: Icon(icon),
        ),
      );
}

class _Gradient extends StatelessWidget {
  const _Gradient({required this.child, required this.top});

  final Widget child;
  final bool top;

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: top ? Alignment.topCenter : Alignment.bottomCenter,
            end: top ? Alignment.bottomCenter : Alignment.topCenter,
            colors: const [Colors.black87, Colors.transparent],
          ),
        ),
        child: SafeArea(child: child),
      );
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.title, required this.actions});

  final String title;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: _Gradient(
          top: true,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 32),
            child: Row(
              children: [
                _PointerButton(
                  icon: Icons.arrow_back,
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(color: Colors.white)),
                ),
                ...actions,
              ],
            ),
          ),
        ),
      );
}

class _LiveBar extends ConsumerWidget {
  const _LiveBar({
    required this.session,
    required this.onChannels,
    required this.onProgramme,
    required this.onOptions,
    required this.onExternal,
  });

  final PlayerSession session;
  final VoidCallback onChannels;
  final VoidCallback onProgramme;
  final VoidCallback onOptions;
  final VoidCallback onExternal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final ch = session.channel!;
    final now = session.currentProgramme;
    final next = session.nextProgramme;
    final t = DateTime.now();
    final white = Theme.of(context).textTheme.apply(bodyColor: Colors.white, displayColor: Colors.white);
    return Stack(
      children: [
        _TopBar(title: splitDisplayName(ch.name).title, actions: [
          _PointerButton(icon: Icons.list, tooltip: l.channelList, onPressed: onChannels),
          _PointerButton(icon: Icons.info_outline, tooltip: l.programmeInfo, onPressed: onProgramme),
          if (session.hasPreviousChannel)
            _PointerButton(icon: Icons.history, tooltip: l.previousChannel, onPressed: session.previousChannel),
          _PointerButton(icon: Icons.open_in_new, tooltip: l.openExternal, onPressed: onExternal),
          _PointerButton(icon: Icons.tune, tooltip: l.audioTrack, onPressed: onOptions),
        ]),
        Align(
          alignment: Alignment.bottomCenter,
          child: _Gradient(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 48, 24, 20),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      color: Colors.white10,
                      width: 96,
                      height: 72,
                      padding: const EdgeInsets.all(6),
                      child: NetImage(ch.logo, width: 84, fit: BoxFit.contain, placeholderIcon: Icons.live_tv),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(color: Colors.red, borderRadius: BorderRadius.circular(4)),
                            child: Text(l.liveBadge, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                          ),
                          const SizedBox(width: 8),
                          if (ch.number != null) Text('${ch.number}  ', style: white.titleMedium),
                          Expanded(
                            child: Text(splitDisplayName(ch.name).title,
                                style: white.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                          ),
                        ]),
                        const SizedBox(height: 6),
                        if (now == null)
                          Text(l.noEpg, style: white.bodyMedium?.copyWith(color: Colors.white70))
                        else ...[
                          Text(
                            '${formatTimeOfDay(context, now.start)} – ${formatTimeOfDay(context, now.end)}  ${now.title}',
                            style: white.titleSmall,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 6),
                          LinearProgressIndicator(value: now.progressAt(t), minHeight: 3),
                        ],
                        if (next != null) ...[
                          const SizedBox(height: 6),
                          Text('${l.upNext} · ${formatTimeOfDay(context, next.start)}  ${next.title}',
                              style: white.bodyMedium?.copyWith(color: Colors.white70),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _VodBar extends StatelessWidget {
  const _VodBar({required this.session, required this.onOptions, required this.onExternal});

  final PlayerSession session;
  final VoidCallback onOptions;
  final VoidCallback onExternal;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = session.player;
    final request = session.request;
    return Stack(
      children: [
        _TopBar(title: splitDisplayName(session.title).title, actions: [
          _PointerButton(icon: Icons.open_in_new, tooltip: l.openExternal, onPressed: onExternal),
          _PointerButton(icon: Icons.tune, tooltip: l.audioTrack, onPressed: onOptions),
        ]),
        Align(
          alignment: Alignment.bottomCenter,
          child: _Gradient(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 48, 16, 12),
              child: StreamBuilder<Duration>(
                stream: p.stream.position,
                initialData: p.state.position,
                builder: (context, snap) {
                  final pos = snap.data ?? Duration.zero;
                  final dur = p.state.duration;
                  final max = dur.inMilliseconds.toDouble();
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(children: [
                        Text(formatClock(pos), style: const TextStyle(color: Colors.white)),
                        Expanded(
                          child: ExcludeFocus(
                            child: Slider(
                              value: max <= 0 ? 0 : pos.inMilliseconds.clamp(0, max).toDouble(),
                              max: max <= 0 ? 1 : max,
                              onChanged: max <= 0 ? null : (v) => p.seek(Duration(milliseconds: v.round())),
                            ),
                          ),
                        ),
                        Text(formatClock(dur), style: const TextStyle(color: Colors.white)),
                      ]),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _PointerButton(
                            icon: Icons.replay_10,
                            tooltip: l.back10,
                            onPressed: () => session.seekBy(const Duration(seconds: -10)),
                          ),
                          const SizedBox(width: 16),
                          _PointerButton(
                            icon: p.state.playing ? Icons.pause_circle_filled : Icons.play_circle_filled,
                            tooltip: p.state.playing ? l.pause : l.play,
                            size: 56,
                            onPressed: session.togglePlay,
                          ),
                          const SizedBox(width: 16),
                          _PointerButton(
                            icon: Icons.forward_10,
                            tooltip: l.forward10,
                            onPressed: () => session.seekBy(const Duration(seconds: 10)),
                          ),
                          if (request is EpisodePlayRequest && request.next != null) ...[
                            const SizedBox(width: 16),
                            _PointerButton(
                              icon: Icons.skip_next,
                              tooltip: l.playNow,
                              onPressed: session.playNextEpisode,
                            ),
                          ],
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ErrorPanel extends StatelessWidget {
  const _ErrorPanel({required this.session});

  final PlayerSession session;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Container(
      color: Colors.black87,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(32),
      child: FocusTraversalGroup(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, color: Colors.white70, size: 56),
            const SizedBox(height: 16),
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
            const SizedBox(height: 24),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              alignment: WrapAlignment.center,
              children: [
                TvButton(label: l.retry, icon: Icons.refresh, primary: true, autofocus: true, onPressed: session.retry),
                for (final v in session.variants)
                  TvButton(label: l.tryVariant(v.name), onPressed: () => session.playVariant(v)),
                TvButton(label: l.close, onPressed: () => Navigator.of(context).maybePop()),
              ],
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
        margin: const EdgeInsets.all(32),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(16)),
        child: FocusTraversalGroup(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l.nextEpisodeIn(session.nextEpisodeCountdown ?? 0),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(color: Colors.white)),
              const SizedBox(height: 4),
              Text('${l.episodeCode(next.season, next.number)} · ${next.title}',
                  style: const TextStyle(color: Colors.white70)),
              const SizedBox(height: 16),
              Row(mainAxisSize: MainAxisSize.min, children: [
                TvButton(label: l.playNow, primary: true, onPressed: session.playNextEpisode),
                const SizedBox(width: 12),
                TvButton(label: l.cancel, autofocus: true, onPressed: session.cancelNextEpisode),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChannelListPanel extends ConsumerWidget {
  const _ChannelListPanel({required this.request});

  final LivePlayRequest request;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final width = MediaQuery.sizeOf(context).width.clamp(280.0, 420.0);
    return Align(
      alignment: Alignment.centerLeft,
      child: Material(
        color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.94),
        child: SizedBox(
          width: width,
          height: double.infinity,
          child: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SectionTitle(l.channelList),
                Expanded(
                  child: ListView.builder(
                    itemCount: request.channels.length,
                    itemExtent: 64,
                    // Starts near the playing channel.
                    controller: ScrollController(initialScrollOffset: (request.index - 3).clamp(0, 1 << 20) * 64.0),
                    itemBuilder: (c, i) {
                      final ch = request.channels[i];
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        child: FocusCard(
                          autofocus: i == request.index,
                          scale: 1.02,
                          onPressed: () => Navigator.pop(c, i),
                          semanticLabel: splitDisplayName(ch.name).title,
                          child: Container(
                            color: i == request.index ? Theme.of(c).colorScheme.primaryContainer : null,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Row(children: [
                              SizedBox(
                                width: 44,
                                child: Text(ch.number?.toString() ?? '${i + 1}', style: Theme.of(c).textTheme.bodySmall),
                              ),
                              NetImage(ch.logo, width: 48, height: 36, fit: BoxFit.contain, placeholderIcon: Icons.live_tv),
                              const SizedBox(width: 12),
                              Expanded(child: Text(splitDisplayName(ch.name).title, maxLines: 1, overflow: TextOverflow.ellipsis)),
                            ]),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Long press on OK: favorite, audio, subtitles, aspect ratio (LEC-03, LEC-04).
class _OptionsSheet extends ConsumerWidget {
  const _OptionsSheet({required this.session});

  final PlayerSession session;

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
            if (ch != null)
              ListTile(
                autofocus: true,
                leading: Icon(isFav ? Icons.star : Icons.star_border),
                title: Text(isFav ? l.removeFavorite : l.addFavorite),
                onTap: () => toggleFavorite(ref, ch.accountId, ContentKind.live, ch.externalId),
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
            for (final (mode, text) in [
              (AspectMode.fit, l.aspectFit),
              (AspectMode.fill, l.aspectFill),
              (AspectMode.stretch, l.aspectStretch),
              (AspectMode.ratio169, l.aspect169),
              (AspectMode.ratio43, l.aspect43),
            ])
              ListTile(
                autofocus: ch == null && audio.length <= 1 && mode == AspectMode.fit,
                leading: Icon(session.aspect == mode ? Icons.radio_button_checked : Icons.radio_button_off),
                title: Text(text),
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

