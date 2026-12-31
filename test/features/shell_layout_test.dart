import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:opliplayer/app/providers.dart';
import 'package:opliplayer/data/accounts/credentials_store.dart';
import 'package:opliplayer/data/db/database.dart';
import 'package:opliplayer/data/kinds.dart';
import 'package:opliplayer/features/common/category_browser.dart';
import 'package:opliplayer/features/shell/shell_screen.dart';
import 'package:opliplayer/l10n/app_localizations.dart';
import 'package:opliplayer/ui/layout.dart';
import 'package:opliplayer/ui/theme.dart';
import 'package:opliplayer/ui/widgets.dart';

Future<AppDatabase> _seed() async {
  final db = AppDatabase(NativeDatabase.memory());
  final id = await db.insertAccount(
      AccountsCompanion.insert(name: 'Maison', kind: AccountKind.m3u.index, credentialsRef: 'x'));
  await db.batch((b) {
    for (final kind in [ContentKind.live, ContentKind.movie, ContentKind.series]) {
      for (var c = 0; c < 30; c++) {
        b.insert(
            db.categories,
            CategoriesCompanion.insert(
                accountId: id, kind: kind.index, externalId: 'c$c', name: '|FR| ${kind.name} $c', sortOrder: c));
      }
    }
    for (var i = 0; i < 12; i++) {
      b.insert(
          db.seriesItems,
          SeriesItemsCompanion.insert(
              accountId: id, externalId: 's$i', title: 'Feuilleton $i', searchName: 'feuilleton $i', categoryId: 'c0',
              sortOrder: i, plot: const Value('Une longue histoire.')));
      b.insert(
          db.movies,
          MoviesCompanion.insert(
              accountId: id, externalId: 'm$i', title: 'Film $i', searchName: 'film $i', categoryId: 'c0',
              sortOrder: i));
      // Two qualities of the same channel: one entry on screen.
      for (final q in [1, 2]) {
        b.insert(
            db.channels,
            ChannelsCompanion.insert(
                accountId: id, externalId: 'ch$i-$q', name: 'Chaine $i', searchName: 'chaine $i', variantKey: 'ch$i',
                categoryId: 'c0', sortOrder: i, qualityRank: Value(q)));
      }
    }
    for (var season = 1; season <= 3; season++) {
      for (var e = 1; e <= 5; e++) {
        b.insert(
            db.episodes,
            EpisodesCompanion.insert(
                accountId: id, seriesId: 's0', externalId: 'e$season-$e', season: season, number: e,
                title: 'Titre $season-$e'));
      }
    }
  });
  return db;
}

void main() {
  setUpAll(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    // Real glyph widths: the test font is far wider and overflows for nothing.
    for (final (family, prefix) in [(titleFont, 'RedHatDisplay'), (textFont, 'RedHatText')]) {
      final loader = FontLoader(family);
      for (final weight in [500, 600, 700]) {
        loader.addFont(rootBundle.load('assets/fonts/$prefix-$weight.ttf'));
      }
      await loader.load();
    }
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  Future<void> open(WidgetTester tester, Size size,
      {bool tv = false, Brightness look = Brightness.dark, double text = 1}) async {
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final db = (await tester.runAsync(_seed))!;
    await tester.pumpWidget(ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        credentialsStoreProvider.overrideWithValue(MemoryCredentialsStore()),
        isTvProvider.overrideWithValue(tv),
      ],
      child: MaterialApp(
        theme: buildTheme(look, tv: tv),
        locale: const Locale('fr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const ShellScreen(),
      ),
    ));
    await settle(tester);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  }

  for (final (name, size, tv, text) in [
    ('PC', const Size(1600, 900), false, 1.0),
    ('small PC window', const Size(1000, 600), false, 1.0),
    ('TV', const Size(960, 540), true, 1.0),
    ('phone', const Size(360, 760), false, 1.0),
    ('phone with large text', const Size(360, 760), false, 1.3),
  ]) {
    testWidgets('every section opens without overflow on $name', (tester) async {
      await open(tester, size, tv: tv, text: text);
      for (final icon in [
        Icons.live_tv_outlined,
        Icons.movie_outlined,
        Icons.video_library_outlined,
        Icons.favorite_outline_rounded,
        Icons.settings_outlined,
      ]) {
        await tester.tap(find.byIcon(icon).first);
        await settle(tester);
        expect(tester.takeException(), isNull, reason: '$icon');
      }
      expect(Theme.of(tester.element(find.byType(Scaffold).first)).appBarTheme.titleTextStyle!.fontSize,
          greaterThanOrEqualTo(22));
      await close(tester);
    });
  }

  testWidgets('on a TV the arrows go from the content to the menu and to the top bar', (tester) async {
    await open(tester, const Size(960, 540), tv: true);
    // Settings are a page inside a panel, which used to hold the focus.
    await tester.tap(find.byIcon(Icons.settings_outlined).first);
    await settle(tester);
    Rect selected() => FocusManager.instance.primaryFocus!.rect;
    Future<void> press(LogicalKeyboardKey key, int times) async {
      for (var i = 0; i < times; i++) {
        await tester.sendKeyEvent(key);
        await tester.pump(const Duration(milliseconds: 250));
      }
    }

    await press(LogicalKeyboardKey.arrowRight, 2);
    await press(LogicalKeyboardKey.arrowDown, 3);
    expect(selected().left, greaterThan(96));
    await press(LogicalKeyboardKey.arrowLeft, 5);
    expect(selected().right, lessThan(97));
    // Down stops on the last entry of the menu.
    await press(LogicalKeyboardKey.arrowDown, 8);
    expect(selected().right, lessThan(97));
    expect(selected().top, greaterThan(400));

    await press(LogicalKeyboardKey.arrowRight, 1);
    expect(selected().left, greaterThan(90));
    await press(LogicalKeyboardKey.arrowUp, 12);
    expect(selected().bottom, lessThan(77));
    await close(tester);
  });

  testWidgets('a series opens next to its categories, and back closes it', (tester) async {
    await open(tester, const Size(1600, 900));
    await tester.tap(find.byIcon(Icons.video_library_outlined));
    await settle(tester);
    expect(find.text('Catégories de séries'), findsOneWidget);
    expect(find.widgetWithText(CountBadge, '12'), findsOneWidget);

    await tester.tap(find.widgetWithText(PosterTile, 'Feuilleton 0'));
    await settle(tester);
    expect(find.text('13 épisodes'), findsNothing);
    expect(find.text('5 épisodes'), findsOneWidget);
    expect(find.text('Catégories de séries'), findsOneWidget);
    expect(find.text('Titre 1-1'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.grid_view_rounded));
    await settle(tester);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Saison 2'));
    await settle(tester);
    expect(find.text('Titre 2-1'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await settle(tester);
    expect(find.text('Titre 2-1'), findsNothing);
    expect(find.widgetWithText(PosterTile, 'Feuilleton 0'), findsOneWidget);
    await close(tester);
  });

  testWidgets('channels count once whatever their qualities', (tester) async {
    await open(tester, const Size(1600, 900));
    await tester.tap(find.byIcon(Icons.live_tv_outlined).first);
    await settle(tester);
    expect(find.widgetWithText(CountBadge, '12'), findsOneWidget);
    await close(tester);
  });

  testWidgets('Ctrl+K searches the section, then everywhere', (tester) async {
    await open(tester, const Size(1600, 900));
    await tester.tap(find.byIcon(Icons.movie_outlined).first);
    await settle(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus, isTrue);

    await tester.enterText(find.byType(TextField), 'feuilleton');
    await settle(tester);
    expect(find.text('Aucun résultat'), findsOneWidget, reason: 'no film has that name');
    await tester.tap(find.byTooltip('Tout'));
    await settle(tester);
    expect(find.widgetWithText(PosterTile, 'Feuilleton 0'), findsOneWidget);

    await tester.tap(find.byTooltip('Fermer'));
    await settle(tester);
    expect(find.byType(CategoryBrowser), findsOneWidget);
    await close(tester);
  });

  testWidgets('a phone searches from the bar at the top', (tester) async {
    await open(tester, const Size(360, 760));
    expect(find.descendant(of: find.byType(NavigationBar), matching: find.byIcon(Icons.search)), findsNothing);
    await tester.tap(find.byIcon(Icons.movie_outlined).first);
    await settle(tester);

    await tester.enterText(find.byType(TextField), 'feuilleton');
    await settle(tester);
    expect(find.text('Aucun résultat'), findsOneWidget, reason: 'no film has that name');
    await tester.tap(find.byType(InputChip));
    await settle(tester);
    expect(find.widgetWithText(PosterTile, 'Feuilleton 0'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Back leaves the search, not the section.
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byType(CategoryBrowser), findsOneWidget);
    expect(find.widgetWithText(PosterTile, 'Film 0'), findsOneWidget);

    // Favorites are in the bar at the bottom, settings next to the search.
    final bar = find.byType(NavigationBar);
    expect(find.descendant(of: bar, matching: find.byIcon(Icons.settings_outlined)), findsNothing);
    await tester.tap(find.descendant(of: bar, matching: find.byIcon(Icons.favorite_outline_rounded)));
    await settle(tester);
    expect(find.text('Historique'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await settle(tester);
    expect(find.widgetWithText(AppBar, 'Réglages'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('Historique'), findsOneWidget);
    await close(tester);
  });

  testWidgets('back closes the player before leaving the section', (tester) async {
    await open(tester, const Size(360, 760));
    await tester.tap(find.byIcon(Icons.live_tv_outlined).first);
    await settle(tester);
    final slot = ProviderScope.containerOf(tester.element(find.byType(ShellScreen))).read(playerSlotProvider);
    var closed = 0;
    slot.close = () {
      closed++;
      slot.close = null;
    };
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(closed, 1);
    expect(find.byIcon(Icons.live_tv_rounded), findsOneWidget, reason: 'still in the live section');
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byIcon(Icons.space_dashboard_rounded), findsOneWidget);
    await close(tester);
  });

  testWidgets('the light theme works too', (tester) async {
    await open(tester, const Size(1600, 900), look: Brightness.light);
    await tester.tap(find.byIcon(Icons.video_library_outlined));
    await settle(tester);
    expect(tester.takeException(), isNull);
    await close(tester);
  });
}
