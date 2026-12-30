import 'dart:async';

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Which way up a phone shows the player (PLT-04). Tablets and TVs have room
/// enough as they are held.
abstract final class PhoneOrientation {
  static Timer? _release;

  static bool isPhone(BuildContext context, {required bool tv}) {
    final view = View.of(context);
    return !tv &&
        defaultTargetPlatform == TargetPlatform.android &&
        (view.physicalSize / view.devicePixelRatio).shortestSide < 600;
  }

  static void landscape() {
    _release?.cancel();
    unawaited(
      SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]),
    );
  }

  static void portrait() {
    _release?.cancel();
    unawaited(SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]));
  }

  /// Follows the phone again, once it had time to turn: a phone lying flat
  /// would otherwise keep the side it was on.
  static void release() {
    _release?.cancel();
    _release = Timer(const Duration(seconds: 1), () => unawaited(SystemChrome.setPreferredOrientations(const [])));
  }
}
