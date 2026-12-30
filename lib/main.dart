import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';

import 'app/app.dart';
import 'app/providers.dart';
import 'data/db/database.dart';
import 'platform/platform_bridge.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();

  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(['Red Hat Font'], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });

  // The cached catalog opens immediately; nothing is downloaded before the
  // first screen (SYN-03, PER-01).
  final db = AppDatabase.open();
  final isTv = await PlatformBridge.isTv();

  runApp(ProviderScope(
    // Errors are shown to the user; providers must not retry on their own.
    retry: (_, _) => null,
    overrides: [
      databaseProvider.overrideWithValue(db),
      isTvProvider.overrideWithValue(isTv),
    ],
    child: const OpliApp(),
  ));
}
