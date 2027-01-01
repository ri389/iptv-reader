import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// Thin wrapper over the native side (MainActivity on Android, the window on
/// Windows).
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

  /// Calls the native side; [otherwise] where it does not know [method].
  static Future<T?> _ask<T>(String method, [Object? arguments, T? otherwise]) async {
    if (!Platform.isAndroid && !Platform.isWindows) return otherwise;
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on PlatformException {
      return otherwise;
    } on MissingPluginException {
      return otherwise;
    }
  }

  /// [onLink]: an entry of the TV's home screen was chosen. [onFile]: a
  /// playlist was opened from Windows.
  static void listen({required ValueChanged<String> onLink, required ValueChanged<String> onFile}) =>
      _channel.setMethodCallHandler((call) async {
        switch (call.method) {
          case 'pip':
            if (call.arguments == false) pip.value = false;
          case 'link':
            onLink(call.arguments as String);
          case 'openFile':
            onFile(call.arguments as String);
        }
      });

  /// The link that started the app, once.
  static Future<String?> takeLink() async => Platform.isAndroid ? _ask<String>('takeLink') : null;

  // ---- picture in picture (LEC-10) ----------------------------------------------------

  /// The app is reduced to a small window that only shows the video.
  static final pip = ValueNotifier<bool>(false);

  static Future<bool> canPip() async => await _ask<bool>('canPip') ?? false;

  static Future<bool> enterPip(double aspect) async {
    pip.value = true;
    final ok = await _ask<bool>('enterPip', aspect) ?? false;
    if (!ok) pip.value = false;
    return ok;
  }

  /// Windows; on Android the system leaves it by itself.
  static Future<void> exitPip() async {
    await _ask<void>('exitPip');
    // The new size of the window reaches the app a little later.
    await Future<void>.delayed(const Duration(milliseconds: 250));
    pip.value = false;
  }

  /// Windows: the window follows the mouse until its button is released.
  static Future<void> dragWindow() => _ask<void>('dragWindow');

  static Future<void> setAlwaysOnTop(bool on) => _ask<void>('setAlwaysOnTop', on);

  /// TV: pixels the app is drawn with, those Android offers and those of the
  /// panel.
  static Future<Map<String, Object?>?> screen() async {
    if (!Platform.isAndroid) return null;
    try {
      return await _channel.invokeMapMethod<String, Object?>('screen');
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  // ---- phone ---------------------------------------------------------------------------

  static Future<bool> onMobileData() async => Platform.isAndroid && (await _ask<bool>('onMobileData') ?? false);

  /// From 0 to 1.
  static Future<double> brightness() async => await _ask<double>('brightness') ?? 0.5;

  /// Of the app only; null gives it back to the phone.
  static Future<void> setBrightness(double? value) => _ask<void>('setBrightness', value);

  // ---- downloads -----------------------------------------------------------------------

  static Future<int?> freeSpace(String path) => _ask<int>('freeSpace', path);

  /// Android: keeps the app at work in the background, with a notification.
  static Future<void> downloading({required String title, required int? percent, required String channel}) async {
    if (Platform.isAndroid) await _ask<void>('downloading', {'title': title, 'percent': percent, 'channel': channel});
  }

  static Future<void> downloadsDone() async {
    if (Platform.isAndroid) await _ask<void>('downloadsDone');
  }

  /// "Continue watching" on the home screen of the TV (PLT-03).
  static Future<void> watchNext(List<Map<String, Object?>> items) => _ask<void>('watchNext', items);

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
