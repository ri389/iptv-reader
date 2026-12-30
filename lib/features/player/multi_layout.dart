import 'dart:math';
import 'dart:ui';

/// Videos on screen at once, at most (LEC-20).
const maxScreens = 4;

/// Streams an account can still open. Null when the server gives no limit.
int? freeConnections(int? allowed, int used) => allowed == null || allowed <= 0 ? null : max(0, allowed - used);

/// Where each of [count] screens goes: halves, one large beside two small,
/// then quarters.
List<Rect> multiLayout(int count, Size size, {double gap = 4}) {
  final (w, h) = (size.width, size.height);
  final tall = h > w;
  final halfW = (w - gap) / 2;
  final halfH = (h - gap) / 2;
  switch (count) {
    case <= 1:
      return [Offset.zero & size];
    case 2:
      return tall
          ? [Rect.fromLTWH(0, 0, w, halfH), Rect.fromLTWH(0, halfH + gap, w, halfH)]
          : [Rect.fromLTWH(0, 0, halfW, h), Rect.fromLTWH(halfW + gap, 0, halfW, h)];
    case 3:
      if (tall) {
        return [
          Rect.fromLTWH(0, 0, w, halfH),
          Rect.fromLTWH(0, halfH + gap, halfW, halfH),
          Rect.fromLTWH(halfW + gap, halfH + gap, halfW, halfH),
        ];
      }
      final large = (w - gap) * 0.64;
      final small = w - gap - large;
      return [
        Rect.fromLTWH(0, 0, large, h),
        Rect.fromLTWH(large + gap, 0, small, halfH),
        Rect.fromLTWH(large + gap, halfH + gap, small, halfH),
      ];
    default:
      return [
        for (var i = 0; i < maxScreens; i++)
          Rect.fromLTWH(i.isOdd ? halfW + gap : 0, i > 1 ? halfH + gap : 0, halfW, halfH),
      ];
  }
}
