import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../data/images/image_store.dart';

/// Posters and logos kept on the device.
final imageStore = ImageStore(
  directory: () async => Directory(p.join((await getApplicationCacheDirectory()).path, 'images')),
);

/// A network picture kept on the device. [fallback] is tried when [url] does
/// not exist.
@immutable
class CachedImage extends ImageProvider<CachedImage> {
  const CachedImage(this.url, {this.fallback});

  final String url;
  final String? fallback;

  @override
  Future<CachedImage> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(CachedImage key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(codec: _load(decode), scale: 1, debugLabel: 'poster');

  Future<ui.Codec> _load(ImageDecoderCallback decode) async {
    try {
      Uint8List bytes;
      try {
        bytes = await imageStore.load(url);
      } on HttpException {
        if (fallback == null || fallback == url) rethrow;
        bytes = await imageStore.load(fallback!);
      }
      return await decode(await ui.ImmutableBuffer.fromUint8List(bytes));
    } catch (_) {
      // Not remembered as broken: the network may be back at the next look.
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(this));
      rethrow;
    }
  }

  @override
  bool operator ==(Object other) => other is CachedImage && other.url == url;

  @override
  int get hashCode => url.hashCode;
}
