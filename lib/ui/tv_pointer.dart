import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../app/providers.dart';
import '../l10n/app_localizations.dart';
import 'focus.dart';

/// A mouse moved with the arrows of the remote, for the TV: OK clicks, a long
/// OK is a long press, and pushing against an edge scrolls the page. The Menu
/// key turns it on and off; every other key keeps its usual role.
class TvPointer extends ConsumerStatefulWidget {
  const TvPointer({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<TvPointer> createState() => _TvPointerState();
}

class _TvPointerState extends ConsumerState<TvPointer> with SingleTickerProviderStateMixin {
  static const _device = 0x7E5E;

  /// One short press, then the speed of a key that stays down.
  static const _step = 24.0;
  static const _holdDelay = Duration(milliseconds: 160);
  static const _slow = 260.0;
  static const _fast = 1150.0;
  static const _speedUp = 1.3;

  /// Remotes repeat a held key; without news of it, its release was lost.
  static const _lostAfter = Duration(milliseconds: 900);

  static final _arrows = {
    LogicalKeyboardKey.arrowLeft: const Offset(-1, 0),
    LogicalKeyboardKey.arrowRight: const Offset(1, 0),
    LogicalKeyboardKey.arrowUp: const Offset(0, -1),
    LogicalKeyboardKey.arrowDown: const Offset(0, 1),
  };

  late final Ticker _ticker = createTicker(_tick);
  late final AppLifecycleListener _lifecycle;
  final _place = ValueNotifier<Offset>(Offset.zero);
  final _held = <LogicalKeyboardKey>{};
  Duration _last = Duration.zero;
  Duration _quiet = Duration.zero;
  bool _on = false;
  bool _placed = false;
  bool _visible = false;
  bool _hint = false;
  int _pointer = 0;
  LogicalKeyboardKey? _pressed;
  Timer? _hideTimer;
  Timer? _hintTimer;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addEarlyKeyEventHandler(_onKey);
    _lifecycle = AppLifecycleListener(onInactive: _letGo);
    ref.listenManual(tvPointerProvider, (_, v) => _turn(v.value ?? false), fireImmediately: true);
  }

  @override
  void dispose() {
    FocusManager.instance.removeEarlyKeyEventHandler(_onKey);
    _lifecycle.dispose();
    _hideTimer?.cancel();
    _hintTimer?.cancel();
    _ticker.dispose();
    _place.dispose();
    super.dispose();
  }

  Size get _size => MediaQuery.sizeOf(context);

  void _turn(bool on) {
    if (on == _on) return;
    if (on) {
      _on = true;
      // The first frame gives the size of the screen.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_on) return;
        if (!_placed) {
          _place.value = _size.center(Offset.zero);
          _placed = true;
        }
        _send(PointerAddedEvent(
            viewId: _view, device: _device, kind: PointerDeviceKind.mouse, position: _place.value));
        _hover(Offset.zero);
        _hintTimer?.cancel();
        _hintTimer = Timer(const Duration(seconds: 7), () {
          if (mounted) setState(() => _hint = false);
        });
        setState(() => _hint = true);
        _wake();
      });
      WidgetsBinding.instance.scheduleFrame();
    } else {
      _letGo();
      _hideTimer?.cancel();
      _hintTimer?.cancel();
      _on = false;
      _send(PointerRemovedEvent(
          viewId: _view, device: _device, kind: PointerDeviceKind.mouse, position: _place.value));
      if (mounted) {
        setState(() {
          _visible = false;
          _hint = false;
        });
      }
    }
  }

  int get _view => View.of(context).viewId;

  void _send(PointerEvent e) => GestureBinding.instance.handlePointerEvent(e);

  Duration get _now => SchedulerBinding.instance.currentSystemFrameTimeStamp;

  void _hover(Offset delta) => _send(_pressed == null
      ? PointerHoverEvent(
          viewId: _view,
          timeStamp: _now,
          device: _device,
          kind: PointerDeviceKind.mouse,
          position: _place.value,
          delta: delta)
      : PointerMoveEvent(
          viewId: _view,
          timeStamp: _now,
          device: _device,
          pointer: _pointer,
          kind: PointerDeviceKind.mouse,
          position: _place.value,
          delta: delta,
          buttons: kPrimaryButton));

  /// Shows the pointer, and hides it when it is left alone: it would sit in
  /// the middle of the film.
  void _wake() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _visible = false);
    });
    if (!_visible) setState(() => _visible = true);
  }

  KeyEventResult _onKey(KeyEvent e) {
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.contextMenu) {
      if (e is KeyDownEvent) unawaited(setTvPointer(ref, !_on));
      return KeyEventResult.handled;
    }
    if (!_on) return KeyEventResult.ignored;
    if (_arrows.containsKey(k)) {
      _quiet = Duration.zero;
      if (e is KeyUpEvent) {
        _held.remove(k);
        if (_held.isEmpty) _ticker.stop();
      } else if (_held.add(k)) {
        _wake();
        _move(_arrows[k]! * _step);
        if (!_ticker.isActive) {
          _last = Duration.zero;
          _ticker.start();
        }
      }
      return KeyEventResult.handled;
    }
    if (isSelectKey(k)) {
      if (e is KeyDownEvent && _pressed == null) {
        _wake();
        _hover(Offset.zero);
        _pointer++;
        _pressed = k;
        _send(PointerDownEvent(
            viewId: _view,
            timeStamp: _now,
            device: _device,
            pointer: _pointer,
            kind: PointerDeviceKind.mouse,
            position: _place.value,
            buttons: kPrimaryButton));
      } else if (e is KeyUpEvent) {
        _release();
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _release() {
    if (_pressed == null) return;
    _pressed = null;
    _send(PointerUpEvent(
        viewId: _view,
        timeStamp: _now,
        device: _device,
        pointer: _pointer,
        kind: PointerDeviceKind.mouse,
        position: _place.value));
  }

  /// The keys are no longer ours: nothing must stay pressed.
  void _letGo() {
    _held.clear();
    _ticker.stop();
    if (_pressed == null) return;
    _pressed = null;
    _send(PointerCancelEvent(
        viewId: _view, device: _device, pointer: _pointer, kind: PointerDeviceKind.mouse, position: _place.value));
  }

  void _tick(Duration t) {
    // A slow frame must not throw the pointer across the screen.
    final dt = math.min((t - _last).inMicroseconds / 1e6, 0.05);
    _quiet += t - _last;
    _last = t;
    if (_quiet > _lostAfter) {
      _held.clear();
      _ticker.stop();
      return;
    }
    if (t < _holdDelay) return;
    var way = Offset.zero;
    for (final k in _held) {
      way += _arrows[k]!;
    }
    if (way == Offset.zero) return;
    final held = (t - _holdDelay).inMicroseconds / 1e6;
    final speed = _slow + (_fast - _slow) * (held / _speedUp).clamp(0.0, 1.0);
    _wake();
    _move(way / way.distance * speed * dt);
  }

  void _move(Offset delta) {
    final size = _size;
    final wanted = _place.value + delta;
    // The arrow is drawn below and right of its tip: some of it must show.
    final place = Offset(wanted.dx.clamp(0.0, size.width - 10), wanted.dy.clamp(0.0, size.height - 12));
    final moved = place - _place.value;
    _place.value = place;
    if (moved != Offset.zero) _hover(moved);
    final beyond = wanted - place;
    if (beyond != Offset.zero && _pressed == null) _scroll(beyond);
  }

  /// Scrolls what is under the pointer; in front of a window that does not
  /// reach the edge, what is in the middle of the screen.
  void _scroll(Offset delta) {
    final position = _scrolls(_place.value) ? _place.value : _size.center(Offset.zero);
    _send(PointerScrollEvent(
        viewId: _view,
        timeStamp: _now,
        device: _device,
        kind: PointerDeviceKind.mouse,
        position: position,
        scrollDelta: delta));
  }

  bool _scrolls(Offset position) {
    final hit = HitTestResult();
    GestureBinding.instance.hitTestInView(hit, position, _view);
    return hit.path.any((e) {
      final target = e.target;
      return target is RenderPointerListener && target.onPointerSignal != null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Stack(
      textDirection: TextDirection.ltr,
      fit: StackFit.expand,
      children: [
        widget.child,
        if (_on)
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: Stack(textDirection: TextDirection.ltr, children: [
                  if (_hint)
                    Align(
                      // At the top: the buttons of the player are at the bottom.
                      alignment: const Alignment(0, -0.68),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: scheme.outline),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                          child: Text(
                            l.tvPointerOn,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                color: scheme.onSurface, decoration: TextDecoration.none),
                          ),
                        ),
                      ),
                    ),
                  AnimatedOpacity(
                    opacity: _visible ? 1 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: RepaintBoundary(
                      child: CustomPaint(size: Size.infinite, painter: _ArrowPainter(_place)),
                    ),
                  ),
                ]),
              ),
            ),
          ),
      ],
    );
  }
}

/// White arrow with a dark edge: readable on any picture, from the sofa.
class _ArrowPainter extends CustomPainter {
  _ArrowPainter(this.place) : super(repaint: place);

  final ValueNotifier<Offset> place;

  static final _shape = Path()
    ..moveTo(0, 0)
    ..lineTo(0, 27)
    ..lineTo(6.4, 21)
    ..lineTo(10.6, 30.5)
    ..lineTo(15.2, 28.5)
    ..lineTo(11, 19.2)
    ..lineTo(19.6, 19.2)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..translate(place.value.dx, place.value.dy)
      ..drawShadow(_shape, Colors.black, 5, false)
      ..drawPath(_shape, Paint()..color = Colors.white)
      ..drawPath(
          _shape,
          Paint()
            ..color = const Color(0xFF10141D)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(_ArrowPainter old) => old.place != place;
}
