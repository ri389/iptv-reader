import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import 'player_session.dart';

/// The picture of [session], whichever way it reaches the screen.
class SessionVideo extends StatefulWidget {
  const SessionVideo({
    super.key,
    required this.session,
    required this.resume,
    this.fit = BoxFit.contain,
    this.subtitleBottom = 24,
  });

  final PlayerSession session;

  /// Starts again when the app comes back to the front.
  final bool resume;
  final BoxFit fit;

  /// Room left under the subtitles, for the controls.
  final double subtitleBottom;

  @override
  State<SessionVideo> createState() => _SessionVideoState();
}

class _SessionVideoState extends State<SessionVideo> {
  final _video = GlobalKey<VideoState>();

  @override
  void didUpdateWidget(SessionVideo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.subtitleBottom != widget.subtitleBottom) _placeSubtitles();
  }

  @override
  void initState() {
    super.initState();
    _placeSubtitles();
  }

  void _placeSubtitles() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) _video.currentState?.setSubtitleViewPadding(EdgeInsets.fromLTRB(16, 0, 16, widget.subtitleBottom));
  });

  @override
  Widget build(BuildContext context) {
    final controller = widget.session.controller;
    if (controller == null) return _DirectView(widget);
    return Video(
      key: _video,
      controller: controller,
      controls: NoVideoControls,
      fit: widget.fit,
      wakelock: false, // see PlayerSession
      // A minimised window keeps playing and recording, as on any PC player.
      // A phone or a TV pauses (section 5.7), and the live channel starts again on return.
      pauseUponEnteringBackgroundMode: !Platform.isWindows,
      resumeUponEnteringForegroundMode: widget.resume,
    );
  }
}

/// The surface filled by the decoder of the TV, with the subtitles above.
class _DirectView extends StatefulWidget {
  const _DirectView(this.video);

  final SessionVideo video;

  @override
  State<_DirectView> createState() => _DirectViewState();
}

class _DirectViewState extends State<_DirectView> with WidgetsBindingObserver {
  PlayerSession get _session => widget.video.session;
  late final StreamSubscription<VideoParams> _params;
  late final StreamSubscription<List<String>> _lines;
  Size? _size;
  List<String> _subtitles = const [];
  bool _pausedHere = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final player = _session.player;
    _size = pictureSize(player.state.videoParams);
    _subtitles = player.state.subtitle;
    _params = player.stream.videoParams.listen((p) {
      final size = pictureSize(p);
      if (size != _size) setState(() => _size = size);
    });
    _lines = player.stream.subtitle.listen((lines) => setState(() => _subtitles = lines));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_params.cancel());
    unawaited(_lines.cancel());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final player = _session.player;
    if (_session.closed) return;
    if (state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      if (player.state.playing) {
        _pausedHere = true;
        unawaited(player.pause());
      }
    } else if (state == AppLifecycleState.resumed && _pausedHere) {
      _pausedHere = false;
      if (widget.video.resume) unawaited(player.play());
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = _size;
    final text = _subtitles.where((s) => s.trim().isNotEmpty).join('\n');
    return ColoredBox(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ValueListenableBuilder<int?>(
            valueListenable: _session.texture,
            builder: (_, texture, _) => texture == null || size == null
                ? const SizedBox.shrink()
                : ClipRect(
                    child: FittedBox(
                      fit: widget.video.fit,
                      child: SizedBox.fromSize(size: size, child: Texture(textureId: texture)),
                    ),
                  ),
          ),
          if (text.isNotEmpty)
            LayoutBuilder(
              builder: (_, box) => Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(16, 0, 16, widget.video.subtitleBottom),
                  child: Text(
                    text,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      height: 1.4,
                      // As large as in the other display, whatever the frame.
                      fontSize: (box.maxHeight * 0.055).clamp(12, 48),
                      color: Colors.white,
                      backgroundColor: const Color(0xaa000000),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Size at which a video is shown: its pixels are not always square.
Size? pictureSize(VideoParams p) {
  var (w, h) = (p.dw ?? p.w ?? 0, p.dh ?? p.h ?? 0);
  if (w <= 0 || h <= 0) return null;
  if (p.rotate == 90 || p.rotate == 270) (w, h) = (h, w);
  return Size(w.toDouble(), h.toDouble());
}
