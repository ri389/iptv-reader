import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';

import 'app/app.dart';
import 'app/providers.dart';
import 'data/db/database.dart';
import 'features/shell/app_events.dart';
import 'platform/platform_bridge.dart';

/// [arguments]: the playlist opened with the app, on Windows (PLT-08).
Future<void> main(List<String> arguments) async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();

  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(['Red Hat Font'], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });

  // The cached catalog opens immediately; nothing is downloaded before the
  // first screen (SYN-03, PER-01).
  final db = AppDatabase.open();
  final isTv = await PlatformBridge.isTv();

  // A remote never touches the screen: what is selected always shows (ERG-01).
  if (isTv) FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;

  runApp(ProviderScope(
    // Errors are shown to the user; providers must not retry on their own.
    retry: (_, _) => null,
    overrides: [
      databaseProvider.overrideWithValue(db),
      isTvProvider.overrideWithValue(isTv),
      if (Platform.isWindows && arguments.isNotEmpty) startFileProvider.overrideWithValue(arguments.first),
    ],
    child: const OpliApp(),
  ));
}
