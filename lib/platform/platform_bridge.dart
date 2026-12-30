import 'dart:io';

import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// Thin wrapper over the native side (MainActivity on Android).
class PlatformBridge {
  static const _channel = MethodChannel('opliplayer/platform');

  static Future<bool> isTv() async {
    if (!Platform.isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('isTv') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Android: landscape, either way up as the phone is held.
  static Future<void> sensorLandscape() => _channel.invokeMethod<void>('sensorLandscape');

  /// Name shown on the other linked devices.
  static Future<String> deviceName() async {
    if (Platform.isAndroid) {
      try {
        return await _channel.invokeMethod<String>('deviceName') ?? 'Android';
      } on PlatformException {
        return 'Android';
      } on MissingPluginException {
        return 'Android';
      }
    }
    return Platform.localHostname;
  }

  /// Opens a stream in an external player (LEC-19).
  static Future<bool> openExternal(String url, {String? title}) async {
    if (Platform.isAndroid) {
      try {
        return await _channel.invokeMethod<bool>('openExternal', {'url': url, 'title': title}) ?? false;
      } on PlatformException {
        return false;
      }
    }
    if (Platform.isWindows) {
      // VLC registers itself for these URLs; otherwise the default handler opens it.
      final vlc = File(r'C:\Program Files\VideoLAN\VLC\vlc.exe');
      if (vlc.existsSync()) {
        await Process.start(vlc.path, [url], mode: ProcessStartMode.detached);
        return true;
      }
      return launchUrl(Uri.parse(url));
    }
    return false;
  }
}
