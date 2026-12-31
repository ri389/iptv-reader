import 'dart:async';
import 'dart:io';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../../platform/platform_bridge.dart';
import '../../ui/widgets.dart';
import 'player_session.dart';

/// Shows only the video of [session] while the app is a small window above
/// the others (LEC-10). Completes when it is back to its size; true when the
/// user closed the video.
Future<bool> openPip(BuildContext context, PlayerSession session) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  if (!await PlatformBridge.canPip()) {
    if (context.mounted) showMessage(context, context.l10n.pipUnavailable);
    return false;
  }
  return await navigator.push<bool>(PageRouteBuilder<bool>(
        pageBuilder: (_, _, _) => PipScreen(session: session),
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
      )) ??
      false;
}

class PipScreen extends StatefulWidget {
  const PipScreen({super.key, required this.session});

  final PlayerSession session;

  @override
  State<PipScreen> createState() => _PipScreenState();
}

class _PipScreenState extends State<PipScreen> {
  static final _window = Platform.isWindows;
  bool _hover = false;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    widget.session.addListener(_refresh);
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_enter()));
  }

  Future<void> _enter() async {
    final s = widget.session.player.state;
    final (w, h) = (s.width, s.height);
    final ratio = s.videoParams.aspect ?? (w != null && h != null && h > 0 ? w / h : 16 / 9);
    final ok = await PlatformBridge.enterPip(ratio);
    if (!mounted) return;
    if (!ok) return Navigator.of(context).pop(false);
    PlatformBridge.pip.addListener(_onPip);
  }

  /// Android left the small window, which the app cannot decide.
  void _onPip() {
    if (!PlatformBridge.pip.value && mounted && !_leaving) Navigator.of(context).pop(false);
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.session.removeListener(_refresh);
    PlatformBridge.pip.removeListener(_onPip);
    // Closed from elsewhere, such as a reminder that opens its channel.
    if (_window && !_leaving && PlatformBridge.pip.value) unawaited(PlatformBridge.exitPip());
    super.dispose();
  }

  Future<void> _leave({bool close = false}) async {
    if (_leaving) return;
    _leaving = true;
    if (_window) await PlatformBridge.exitPip();
    if (mounted) Navigator.of(context).pop(close);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final video = Video(
      controller: s.controller,
      controls: NoVideoControls,
      wakelock: false,
      // A minimised window keeps playing and recording, as on any PC player.
      // A phone or a TV pauses, and the live channel starts again on return.
      pauseUponEnteringBackgroundMode: !Platform.isWindows,
      resumeUponEnteringForegroundMode: s.isLive,
    );
    if (!_window) return ColoredBox(color: Colors.black, child: video);

    final l = context.l10n;
    Widget button(IconData icon, String tooltip, VoidCallback onPressed) => IconButton(
          tooltip: tooltip,
          color: Colors.white,
          icon: Icon(icon),
          onPressed: onPressed,
        );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): _leave,
        const SingleActivator(LogicalKeyboardKey.space): s.togglePlay,
      },
      child: Focus(
        autofocus: true,
        child: Material(
          color: Colors.black,
          child: MouseRegion(
            onEnter: (_) => setState(() => _hover = true),
            onExit: (_) => setState(() => _hover = false),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: (_) => PlatformBridge.dragWindow(),
              onDoubleTap: _leave,
              // A finger does not hover.
              onTapUp: (d) {
                if (d.kind == PointerDeviceKind.touch) setState(() => _hover = !_hover);
              },
              child: Stack(
                fit: StackFit.expand,
                children: [
                  video,
                  if (s.opening || (s.player.state.buffering && s.error == null))
                    const Center(child: CircularProgressIndicator()),
                  if (_hover) ...[
                    const IgnorePointer(child: ColoredBox(color: Colors.black38)),
                    Align(
                      alignment: Alignment.topRight,
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        button(Icons.open_in_full_rounded, l.pipLeave, _leave),
                        button(Icons.close_rounded, l.closePlayer, () => _leave(close: true)),
                      ]),
                    ),
                    Center(
                      child: IconButton(
                        tooltip: s.player.state.playing ? l.pause : l.play,
                        iconSize: 48,
                        color: Colors.white,
                        icon: Icon(s.player.state.playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
                        onPressed: s.togglePlay,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// While the window is small, the screens behind keep the size they had: they
/// would otherwise turn into their phone layout and lose what they play.
class KeepLayoutInPip extends StatefulWidget {
  const KeepLayoutInPip({super.key, required this.child});

  final Widget child;

  @override
  State<KeepLayoutInPip> createState() => _KeepLayoutInPipState();
}

class _KeepLayoutInPipState extends State<KeepLayoutInPip> {
  MediaQueryData? _kept;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: PlatformBridge.pip,
        builder: (context, small, _) {
          final now = MediaQuery.of(context);
          if (!small || _kept == null) _kept = now;
          return MediaQuery(data: _kept!, child: widget.child);
        },
      );
}
