import 'package:material_ui/material_ui.dart';

/// The app logo: an R whose bowl is a play triangle. Same drawing as docs/logo.svg, without its tile.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 34});

  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: 'IPTV Reader',
    child: CustomPaint(size: Size.square(size), painter: _LogoPainter(Theme.of(context).brightness)),
  );
}

class _LogoPainter extends CustomPainter {
  const _LogoPainter(this.brightness);

  final Brightness brightness;

  // The drawing, without margins, in the 1024 units of the SVG.
  static const _bounds = Rect.fromLTRB(280, 218, 806, 806);

  @override
  void paint(Canvas canvas, Size size) {
    final dark = brightness == Brightness.dark;
    final scale = size.shortestSide / _bounds.longestSide;
    canvas
      ..translate(size.width / 2, size.height / 2)
      ..scale(scale)
      ..translate(-_bounds.center.dx, -_bounds.center.dy);

    void shape(List<Offset> points, List<Color> colors, Offset from, Offset to) {
      final path = Path()..addPolygon(points, true);
      final paint = Paint()
        ..isAntiAlias = true
        ..shader = LinearGradient(colors: colors).createShader(Rect.fromPoints(from, to));
      canvas.drawPath(path, paint);
      canvas.drawPath(
        path,
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = 40
          ..strokeJoin = StrokeJoin.round,
      );
    }

    shape(
      const [Offset(520, 560), Offset(640, 560), Offset(770, 786), Offset(640, 786)],
      const [Color(0xFF1B46B0), Color(0xFF3F7DFF)],
      const Offset(480, 560),
      const Offset(770, 800),
    );
    shape(
      const [Offset(300, 238), Offset(372, 238), Offset(372, 786), Offset(300, 786)],
      dark ? const [Color(0xFFCFE0FF), Color(0xFF7FABFF)] : const [Color(0xFF7FABFF), Color(0xFF3F7DFF)],
      const Offset(280, 218),
      const Offset(392, 806),
    );
    final play = dark ? Colors.white : const Color(0xFF0D2D6B);
    shape(
      const [Offset(478, 238), Offset(786, 424), Offset(478, 610)],
      [play, play],
      const Offset(478, 238),
      const Offset(786, 610),
    );
  }

  @override
  bool shouldRepaint(_LogoPainter old) => old.brightness != brightness;
}
