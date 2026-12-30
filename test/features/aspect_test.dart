import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:opliplayer/features/player/aspect.dart';

List<AspectMode> _cycle(Size box, double? video) {
  final seen = <AspectMode>[];
  var mode = AspectMode.fit;
  do {
    seen.add(mode);
    mode = nextAspect(mode, box: box, video: video);
  } while (mode != AspectMode.fit && seen.length < 10);
  return seen;
}

void main() {
  test('a 16:9 video on a long phone', () {
    expect(_cycle(const Size(800, 360), 16 / 9), [
      AspectMode.fit, AspectMode.fill, AspectMode.stretch, AspectMode.ratio43, //
    ]);
  });

  test('a 16:9 video in a 16:9 player only has 4:3 as another picture', () {
    expect(_cycle(const Size(1920, 1080), 16 / 9), [AspectMode.fit, AspectMode.ratio43]);
  });

  test('every format while the shape of the video is unknown', () {
    expect(_cycle(const Size(1920, 1080), null), AspectMode.values);
  });

  test('a format left out starts the cycle again', () {
    expect(nextAspect(AspectMode.ratio169, box: const Size(1920, 1080), video: 16 / 9), AspectMode.fit);
  });
}
