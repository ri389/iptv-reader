import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// A surface of the app that the decoder of the device fills itself (Android).
class DirectVideo {
  DirectVideo._(this.texture, int surface) : surface = ValueNotifier(surface);

  /// For the Texture widget.
  final int texture;

  /// What the player needs to draw into it, 0 while Android has taken it away.
  final ValueNotifier<int> surface;

  static const _channel = MethodChannel('opliplayer/video');
  static final _open = <int, DirectVideo>{};

  /// Null where the device cannot do it.
  static Future<DirectVideo?> open() async {
    _channel.setMethodCallHandler((call) async {
      final args = call.arguments as Map<Object?, Object?>;
      _open[args['id']]?.surface.value = args['surface']! as int;
    });
    try {
      final made = await _channel.invokeMapMethod<String, int>('open');
      final video = DirectVideo._(made!['id']!, made['surface']!);
      return _open[video.texture] = video;
    } on PlatformException catch (e) {
      debugPrint('Direct video unavailable: ${e.message}');
    } on MissingPluginException {
      debugPrint('Direct video unavailable');
    }
    return null;
  }

  Future<void> close() async {
    if (_open.remove(texture) == null) return;
    await _channel.invokeMethod<void>('close', texture);
  }
}
