import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:opliplayer/app/providers.dart';
import 'package:opliplayer/data/accounts/credentials_store.dart';
import 'package:opliplayer/data/catalog/languages.dart';
import 'package:opliplayer/data/db/database.dart';
import 'package:opliplayer/data/downloads/download_service.dart';
import 'package:opliplayer/data/kinds.dart';
import 'package:opliplayer/features/accounts/add_account_screen.dart';
import 'package:opliplayer/features/downloads/downloads_tab.dart';
import 'package:opliplayer/features/live/channel_sheet.dart';
import 'package:opliplayer/features/live/live_screen.dart';
import 'package:opliplayer/features/player/channel_picker.dart';
import 'package:opliplayer/features/player/pip_screen.dart';
import 'package:opliplayer/features/player/play_request.dart';
import 'package:opliplayer/l10n/app_localizations.dart';
import 'package:opliplayer/platform/platform_bridge.dart';

void main() {
  late AppDatabase db;
  late MemoryCredentialsStore store;
  late ProviderContainer container;
  late AccountRow account;
  late Directory folder;

  ChannelsCompanion channel(String key, String name, String category, {int rank = 0}) => ChannelsCompanion.insert(
      accountId: account.id, externalId: key, name: name, searchName: name.toLowerCase(),
      variantKey: name.toLowerCase().split(' hd').first, qualityRank: Value(rank), categoryId: category, sortOrder: 0);

  ProgressRow progress(ContentKind kind, String key, {String? series}) => ProgressRow(
      profileId: 1, accountId: account.id, kind: kind.index, stableKey: key, title: key, seriesKey: series,
      positionMs: 1000, durationMs: 9000, watched: false, updatedAt: DateTime(2026));

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    store = MemoryCredentialsStore();
    final ref = await store.save(const AccountCredentials(username: 'moi', password: 'secret'));
    final id = await db.insertAccount(AccountsCompanion.insert(
        name: 'Maison', kind: AccountKind.xtream.index, server: const Value('http://demo.test'), credentialsRef: ref));
    account = (await db.accountById(id))!;
    for (final (kind, key, adult) in [
      (ContentKind.live, 'news', false),
      (ContentKind.movie, 'action', false),
      (ContentKind.movie, 'adult', true),
      (ContentKind.series, 'drama', false),
    ]) {
      await db.into(db.categories).insert(CategoriesCompanion.insert(
          accountId: id, kind: kind.index, externalId: key, name: key, sortOrder: 0, adult: Value(adult)));
    }
    folder = await Directory.systemTemp.createTemp('downloads');
    container = ProviderContainer(retry: (_, _) => null, overrides: [
      databaseProvider.overrideWithValue(db),
      credentialsStoreProvider.overrideWithValue(store),
      downloadServiceProvider.overrideWith(
          (ref) => DownloadService(db, ref.watch(contentServiceProvider), directory: () async => folder)),
    ]);
  });
  tearDown(() async {
    container.dispose();
    await db.close();
    await folder.delete(recursive: true);
  });

  /// Gives the providers up to 3 s to get there; the check that follows decides.
  Future<void> until(bool Function() done) async {
    for (var i = 0; i < 100 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 30));
    }
  }

  Future<void> settled() => Future<void>.delayed(const Duration(milliseconds: 120));

  Widget app(Widget home) => UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: const Locale('fr'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: home),
        ),
      );

  Future<void> show(WidgetTester tester, Widget home) async {
    await tester.pumpWidget(app(home));
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(settled);
      await tester.pump();
    }
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('the channel list of the player gives every category (DIR-04)', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late List<ChannelRow> recent;
    await tester.runAsync(() async {
      await db.into(db.categories).insert(CategoriesCompanion.insert(
          accountId: account.id, kind: ContentKind.live.index, externalId: 'sport', name: 'sport', sortOrder: 1));
      for (final (key, name, category) in [('1', 'TF1', 'news'), ('2', 'LCI', 'news'), ('3', 'Foot', 'sport'), ('4', 'Tennis', 'sport')]) {
        await db.into(db.channels).insert(channel(key, name, category));
      }
      recent = [(await db.channelByKey(account.id, '3'))!, (await db.channelByKey(account.id, '1'))!];
    });
    LivePlayRequest? picked;
    await show(
      tester,
      Builder(
        builder: (c) => TextButton(
          onPressed: () async => picked = await pickChannel(c,
              accounts: [account], account: account, current: LivePlayRequest(account, channels: recent, index: 1)),
          child: const Text('list'),
        ),
      ),
    );
    Future<void> step() async {
      for (var i = 0; i < 3; i++) {
        await tester.runAsync(settled);
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    await tester.tap(find.text('list'));
    await step();
    // The recent channels first, and nothing else.
    expect(find.text('Liste en cours'), findsOneWidget);
    expect(find.text('Foot'), findsOneWidget);
    expect(find.text('LCI'), findsNothing);

    await tester.tap(find.text('Liste en cours'));
    await step();
    await tester.tap(find.text('sport').last);
    await step();
    expect(find.text('TF1'), findsNothing);
    await tester.tap(find.text('Tennis'));
    await step();
    expect(picked!.channels.map((c) => c.name), ['Foot', 'Tennis']);
    expect(picked!.index, 1);
    await close(tester);
  });

  test('locked entries leave "continue watching" until the PIN is entered (PAR-03)', () async {
    for (final (key, category) in [('ok', 'action'), ('x', 'adult')]) {
      await db.into(db.movies).insert(MoviesCompanion.insert(
          accountId: account.id, externalId: key, title: key, searchName: key, categoryId: category, sortOrder: 0));
    }
    final rows = [
      progress(ContentKind.movie, 'ok'),
      progress(ContentKind.movie, 'x'),
      progress(ContentKind.movie, 'gone'),
      progress(ContentKind.episode, 'e', series: 'gone'),
    ];
    final inApp = FutureProvider((ref) => visibleEntries(ref, account.id, rows));
    final outside = FutureProvider((ref) => visibleEntries(ref, account.id, rows, asLocked: true));
    container
      ..listen(inApp, (_, _) {})
      ..listen(outside, (_, _) {});
    List<String> keys(FutureProvider<List<ProgressRow>> p) =>
        [for (final r in container.read(p).value ?? const <ProgressRow>[]) r.stableKey];
    await until(() => keys(inApp).length == 1);
    expect(keys(inApp), ['ok']);
    container.read(parentalUnlockedProvider.notifier).unlock();
    await until(() => keys(inApp).length == 2);
    expect(keys(inApp), ['ok', 'x']);
    expect(keys(outside), ['ok'], reason: 'the home screen of a TV is seen by everyone');
  });

  test('a hidden channel leaves the lists and the counts, with its qualities (DIR-08)', () async {
    for (final c in [channel('1', 'TF1', 'news'), channel('2', 'TF1 HD', 'news', rank: 2), channel('3', 'M6', 'news')]) {
      await db.into(db.channels).insert(c);
    }
    final list = liveChannelsProvider((accountId: account.id, categoryId: 'news'));
    final counts = categoryCountsProvider((accountId: account.id, kind: ContentKind.live));
    container
      ..listen(list, (_, _) {})
      ..listen(counts, (_, _) {});
    int shown() => container.read(list).value?.length ?? 0;
    await until(() => shown() == 2);
    expect([for (final c in container.read(list).value!) c.name], ['TF1 HD', 'M6']);
    await db.hideChannel(1, (await db.channelByKey(account.id, '2'))!);
    await until(() => shown() == 1 && container.read(counts).value?['news'] == 1);
    expect([for (final c in container.read(list).value!) c.name], ['M6']);
    expect(container.read(counts).value, {'news': 1});
    await db.showChannel(container.read(hiddenChannelsProvider).value!.single);
    await until(() => shown() == 2);
    expect(container.read(list).value, hasLength(2));
  });

  testWidgets('the channel menu hides the channel', (tester) async {
    late ChannelRow tf1;
    await tester.runAsync(() async {
      await db.into(db.channels).insert(channel('1', 'TF1', 'news'));
      tf1 = (await db.channelByKey(account.id, '1'))!;
    });
    await show(tester, Builder(
      builder: (c) => TextButton(onPressed: () => showChannelSheet(c, tf1), child: const Text('menu')),
    ));
    await tester.tap(find.text('menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Masquer la chaîne'));
    await tester.pumpAndSettle();
    await tester.runAsync(settled);
    await tester.pumpAndSettle();
    expect((await tester.runAsync(() => db.watchHiddenChannels(1).first))!.single.name, 'TF1');
    await close(tester);
  });

  testWidgets('downloads show their state, locked ones stay out (TEL-02, PAR-03)', (tester) async {
    Future<void> add(String title, String category, DownloadStatus status, {String? error, int received = 0}) =>
        db.into(db.downloads).insert(DownloadsCompanion.insert(
            accountId: account.id, kind: ContentKind.movie.index, stableKey: title, title: title, categoryId: category,
            fileName: '$title.mp4', status: Value(status.index), error: Value(error), receivedBytes: Value(received),
            totalBytes: const Value(2000000000)));
    await tester.runAsync(() async {
      await add('Dune', 'action', DownloadStatus.done, received: 2000000000);
      await add('Alien', 'action', DownloadStatus.failed, error: 'noSpace');
      await add('Heat', 'action', DownloadStatus.paused, received: 500000000);
      await add('Interdit', 'adult', DownloadStatus.done);
    });
    await show(tester, DownloadsTab(account: account));
    expect(find.text('Dune'), findsOneWidget);
    expect(find.text('Interdit'), findsNothing);
    expect(find.textContaining('Espace insuffisant'), findsOneWidget);
    expect(find.textContaining('500\u00a0Mo / 2,0\u00a0Go'), findsOneWidget);
    await tester.tap(find.byTooltip('Annuler le téléchargement').last);
    await tester.runAsync(settled);
    await tester.pump();
    await tester.pump();
    expect(find.text('Heat'), findsNothing);
    await close(tester);
  });

  testWidgets('editing an account starts from what it holds (CPT-06)', (tester) async {
    await show(tester, AddAccountScreen(edit: account));
    expect(find.text('Modifier le compte'), findsOneWidget);
    for (final text in ['Maison', 'http://demo.test', 'moi']) {
      expect(find.text(text), findsOneWidget);
    }
    expect(find.text('Enregistrer'), findsOneWidget);
    await close(tester);
  });

  testWidgets('screens keep their layout behind the small window (LEC-10)', (tester) async {
    addTearDown(tester.view.reset);
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(1280, 720);
    late double width;
    await tester.pumpWidget(MaterialApp(
      builder: (_, child) => KeepLayoutInPip(child: child!),
      home: Builder(builder: (c) {
        width = MediaQuery.sizeOf(c).width;
        return const SizedBox();
      }),
    ));
    PlatformBridge.pip.value = true;
    tester.view.physicalSize = const Size(480, 270);
    await tester.pump();
    expect(width, 1280);
    PlatformBridge.pip.value = false;
    await tester.pump();
    expect(width, 480);
  });

  test('languages are recognised however files write them (REG-03)', () {
    for (final v in ['fr', 'fre', 'fra', 'FR-ca', 'French', 'Français']) {
      expect(normalizeLanguage(v), 'fr', reason: v);
    }
    expect(normalizeLanguage('und'), isNull);
    expect(normalizeLanguage('off'), 'off');
    expect(normalizeLanguage('wol'), 'wol');
  });
}
