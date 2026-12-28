import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:opliplayer/app/app.dart';
import 'package:opliplayer/app/providers.dart';
import 'package:opliplayer/data/accounts/credentials_store.dart';
import 'package:opliplayer/data/db/database.dart';

void main() {
  testWidgets('first launch shows the add-account screen', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await tester.pumpWidget(ProviderScope(
      retry: (_, _) => null,
      overrides: [
        databaseProvider.overrideWithValue(db),
        credentialsStoreProvider.overrideWithValue(MemoryCredentialsStore()),
      ],
      child: const OpliApp(),
    ));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pump();

    expect(find.text('Welcome'), findsOneWidget);
    expect(find.text('Xtream Codes'), findsOneWidget);
    expect(find.text('Connect'), findsOneWidget);

    // Empty form: required fields are flagged, nothing is sent.
    await tester.ensureVisible(find.text('Connect'));
    await tester.pump();
    await tester.tap(find.text('Connect'));
    await tester.pump();
    expect(find.text('Required'), findsNWidgets(3));

    // Tear down the tree, then let drift cancel its stream queries.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });
}
