import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:opliplayer/features/player/multi_layout.dart';

void main() {
  test('an account never opens more streams than it allows', () {
    expect(freeConnections(1, 1), 0);
    expect(freeConnections(4, 1), 3);
    expect(freeConnections(2, 3), 0, reason: 'never negative');
    expect(freeConnections(null, 9), isNull, reason: 'M3U lists give no limit');
    expect(freeConnections(0, 9), isNull, reason: 'Xtream servers answer 0 for "unlimited"');
  });

  for (final size in const [Size(1920, 1080), Size(914, 411), Size(500, 900)]) {
    for (var n = 1; n <= maxScreens; n++) {
      test('$n screens on $size stay inside and apart', () {
        final spots = multiLayout(n, size);
        expect(spots, hasLength(n));
        for (final (i, a) in spots.indexed) {
          expect(a.left >= 0 && a.top >= 0 && a.right <= size.width + 0.01 && a.bottom <= size.height + 0.01, isTrue);
          expect(a.shortestSide, greaterThan(100));
          for (final b in spots.skip(i + 1)) {
            expect(a.overlaps(b), isFalse);
          }
        }
      });
    }
  }
}
