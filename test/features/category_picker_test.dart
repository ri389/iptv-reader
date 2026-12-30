import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:opliplayer/features/common/category_browser.dart';
import 'package:opliplayer/l10n/app_localizations.dart';

void main() {
  final entries = [
    for (var i = 0; i < 60; i++) CategoryEntry('fr$i', '|FR| Groupe $i'),
    for (var i = 0; i < 20; i++) CategoryEntry('en$i', '|EN| Bundle $i'),
    const CategoryEntry('kids', '|EN| Comédie'),
  ];

  Future<List<String>> pumpBrowser(WidgetTester tester, {String selected = 'fr0'}) async {
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final picked = <String>[];
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        locale: const Locale('fr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CategoryBrowser(
            entries: entries,
            selected: selected,
            onSelect: picked.add,
            child: const SizedBox(),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.expand_more));
    await tester.pumpAndSettle();
    return picked;
  }

  testWidgets('typing, accents aside, reaches a distant category', (tester) async {
    final picked = await pumpBrowser(tester);
    expect(find.text('Comédie'), findsNothing);
    await tester.enterText(find.byType(TextField), 'comedie');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Comédie'));
    await tester.pumpAndSettle();
    expect(picked, ['kids']);
  });

  testWidgets('a language button narrows the list', (tester) async {
    await pumpBrowser(tester);
    await tester.tap(find.widgetWithText(ChoiceChip, 'EN'));
    await tester.pumpAndSettle();
    expect(find.text('Bundle 0'), findsOneWidget);
    expect(find.text('Groupe 1'), findsNothing);
  });

  testWidgets('opens on the current category', (tester) async {
    await pumpBrowser(tester, selected: 'fr40');
    // Once in the selector behind the sheet, once in the list.
    expect(find.text('Groupe 40'), findsNWidgets(2));
  });
}
