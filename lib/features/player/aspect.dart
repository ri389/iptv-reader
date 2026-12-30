import 'dart:math';
import 'dart:ui';

/// How the picture fits the player (LEC-04).
enum AspectMode { fit, fill, stretch, ratio169, ratio43 }

/// Size of the picture in a player of size [box] for a video of shape [video]
/// (width / height).
Size _pictureSize(AspectMode mode, Size box, double video) {
  Size within(double r) => Size(min(box.width, box.height * r), min(box.height, box.width / r));
  return switch (mode) {
    AspectMode.fit => within(video),
    AspectMode.fill => Size(max(box.width, box.height * video), max(box.height, box.width / video)),
    AspectMode.stretch => box,
    AspectMode.ratio169 => within(16 / 9),
    AspectMode.ratio43 => within(4 / 3),
  };
}

/// The mode after [current], leaving out those that would show the same
/// picture as another one: every press must change something on screen.
AspectMode nextAspect(AspectMode current, {required Size box, double? video}) {
  var modes = AspectMode.values;
  if (video != null && video > 0 && !box.isEmpty) {
    final sizes = <AspectMode, Size>{};
    for (final m in AspectMode.values) {
      final s = _pictureSize(m, box, video);
      bool same(Size o) =>
          (o.width - s.width).abs() < box.width * 0.02 && (o.height - s.height).abs() < box.height * 0.02;
      if (!sizes.values.any(same)) sizes[m] = s;
    }
    modes = sizes.keys.toList();
  }
  // -1 for a mode left out: starts again from the first.
  return modes[(modes.indexOf(current) + 1) % modes.length];
}
