import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:opliplayer/app/providers.dart';
import 'package:opliplayer/data/accounts/account_service.dart';
import 'package:opliplayer/data/accounts/credentials_store.dart';
import 'package:opliplayer/data/db/database.dart';
import 'package:opliplayer/data/link/link_protocol.dart';
import 'package:opliplayer/data/link/link_service.dart';
import 'package:opliplayer/data/link/link_state.dart';
import 'package:opliplayer/data/link/link_store.dart';
import 'package:opliplayer/features/link/link_screens.dart';
import 'package:opliplayer/l10n/app_localizations.dart';

class _FakeService extends LinkService {
  _FakeService(AppDatabase db, LinkState state)
      : super(db: db, store: MemoryLinkStore(), state: state, isHost: true, deviceName: () async => 'PC');

  Duration life = const Duration(minutes: 5);
  var closed = false;

  @override
  Future<(PairingCode, DateTime)> openPairing() async => (
        PairingCode(addresses: ['192.168.1.2'], port: linkPort, key: randomToken(32), name: 'PC'),
        DateTime.now().add(life),
      );

  @override
  Future<void> closePairing() async => closed = true;
}

void main() {
  for (final (name, size) in [('PC', const Size(1280, 720)), ('narrow window', const Size(420, 800))]) {
    testWidgets('an expired code is replaced by a new one ($name)', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final db = AppDatabase(NativeDatabase.memory());
      final accounts = AccountService(db, MemoryCredentialsStore());
      final service = _FakeService(db, LinkState(db, accounts))..life = const Duration(seconds: -1);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          linkServiceProvider.overrideWithValue(service),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: LinkCodeScreen(),
        ),
      ));
      await tester.pump();
      expect(find.text('This code has expired.'), findsOneWidget);
      expect(find.byType(QrView), findsNothing);

      // Not a round number: 5:00 shows when the clock has not moved yet.
      service.life = const Duration(minutes: 4, seconds: 55);
      await tester.tap(find.text('New code'));
      await tester.pump();
      expect(find.byType(QrView), findsOneWidget);
      expect(find.textContaining('Code valid for 4:5'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      expect(service.closed, isTrue, reason: 'leaving the screen cancels the code');
      await tester.pump(const Duration(seconds: 1));
    });
  }
}
