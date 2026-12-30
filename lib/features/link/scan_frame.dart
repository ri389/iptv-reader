import 'dart:math';

import 'package:material_ui/material_ui.dart';

/// Places the corners of a code, given in camera pixels, on a preview of size
/// [view] that covers its area. Null when there is nothing to place.
List<Offset>? cornersOnView(List<Offset> corners, Size camera, Size view) {
  if (corners.length != 4 || camera.isEmpty || view.isEmpty) return null;
  // The size may come in sensor orientation, the corners never do: they are
  // upright, like the screen.
  final upright = (view.width > view.height) == (camera.width > camera.height) ? camera : camera.flipped;
  final scale = max(view.width / upright.width, view.height / upright.height);
  final shift = Offset(view.width - upright.width * scale, view.height - upright.height * scale) / 2;
  return [for (final c in corners) c * scale + shift];
}

enum ScanFrameState { searching, found, rejected }

/// Viewfinder of the scanner: four brackets at rest, which close in on the
/// code as soon as the camera sees one and then follow it.
class ScanFrame extends StatefulWidget {
  const ScanFrame({super.key, required this.state, this.corners});

  final ScanFrameState state;

  /// Corners of the detected code, in this widget's coordinates.
  final List<Offset>? corners;

  @override
  State<ScanFrame> createState() => _ScanFrameState();
}

class _ScanFrameState extends State<ScanFrame> with SingleTickerProviderStateMixin {
  late final _move = AnimationController(vsync: this, duration: const Duration(milliseconds: 180), value: 1);
  List<Offset>? _from;
  List<Offset>? _to;

  @override
  void dispose() {
    _move.dispose();
    super.dispose();
  }

  static List<Offset> _resting(Size size) {
    final side = min(size.shortestSide * 0.64, 320.0);
    // A little above the middle: the instructions sit at the bottom.
    final r = Rect.fromCenter(center: Offset(size.width / 2, size.height * 0.42), width: side, height: side);
    return [r.topLeft, r.topRight, r.bottomRight, r.bottomLeft];
  }

  /// Slightly larger than the code, so the frame goes around it.
  static List<Offset> _around(List<Offset> corners) {
    final center = corners.reduce((a, b) => a + b) / 4;
    return [for (final c in corners) center + (c - center) * 1.14];
  }

  List<Offset> _shown() {
    final t = Curves.easeOutCubic.transform(_move.value);
    return [for (var i = 0; i < 4; i++) Offset.lerp(_from![i], _to![i], t)!];
  }

  void _aim(List<Offset> target) {
    if (_to == null) {
      _from = _to = target;
      return;
    }
    final now = _shown();
    // Codes read sideways list their corners from another one: start from the
    // nearest, so the frame does not spin.
    double distance(int shift) =>
        [for (var i = 0; i < 4; i++) (target[(i + shift) % 4] - now[i]).distanceSquared].reduce((a, b) => a + b);
    final shift = [0, 1, 2, 3].reduce((a, b) => distance(a) <= distance(b) ? a : b);
    final next = [for (var i = 0; i < 4; i++) target[(i + shift) % 4]];
    if ([for (var i = 0; i < 4; i++) (next[i] - _to![i]).distance].every((d) => d < 0.5)) return;
    _from = now;
    _to = next;
    if (MediaQuery.disableAnimationsOf(context)) {
      _move.value = 1; // ERG-07
    } else {
      _move.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = switch (widget.state) {
      ScanFrameState.searching => Colors.white,
      ScanFrameState.found => scheme.primary,
      ScanFrameState.rejected => scheme.error,
    };
    return IgnorePointer(
      child: LayoutBuilder(builder: (context, c) {
        final corners = widget.corners;
        _aim(corners == null ? _resting(c.biggest) : _around(corners));
        return AnimatedBuilder(
          animation: _move,
          builder: (_, _) => CustomPaint(
            size: Size.infinite,
            painter: _FramePainter(_shown(), color, locked: widget.state != ScanFrameState.searching),
          ),
        );
      }),
    );
  }
}

class _FramePainter extends CustomPainter {
  _FramePainter(this.quad, this.color, {required this.locked});

  final List<Offset> quad;
  final Color color;
  final bool locked;

  @override
  void paint(Canvas canvas, Size size) {
    final inside = Path()..addPolygon(quad, true);
    canvas.drawPath(
      Path.combine(PathOperation.difference, Path()..addRect(Offset.zero & size), inside),
      Paint()..color = Colors.black.withValues(alpha: 0.45),
    );
    if (locked) {
      canvas.drawPath(inside, Paint()..color = color.withValues(alpha: 0.16));
      canvas.drawPath(
          inside,
          Paint()
            ..color = color.withValues(alpha: 0.7)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2);
    }
    final brackets = Path();
    for (var i = 0; i < 4; i++) {
      final corner = quad[i];
      final before = Offset.lerp(corner, quad[(i + 3) % 4], 0.22)!;
      final after = Offset.lerp(corner, quad[(i + 1) % 4], 0.22)!;
      final turnIn = Offset.lerp(corner, before, 0.35)!;
      final turnOut = Offset.lerp(corner, after, 0.35)!;
      brackets
        ..moveTo(before.dx, before.dy)
        ..lineTo(turnIn.dx, turnIn.dy)
        ..quadraticBezierTo(corner.dx, corner.dy, turnOut.dx, turnOut.dy)
        ..lineTo(after.dx, after.dy);
    }
    canvas.drawPath(
        brackets,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 6);
  }

  @override
  bool shouldRepaint(_FramePainter old) => old.quad != quad || old.color != color || old.locked != locked;
}
