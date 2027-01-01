import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:opliplayer/app/app.dart';
import 'package:opliplayer/app/providers.dart';
import 'package:opliplayer/data/accounts/credentials_store.dart';
import 'package:opliplayer/data/db/database.dart';
import 'package:opliplayer/features/settings/settings_screen.dart';
import 'package:opliplayer/l10n/app_localizations.dart';
import 'package:opliplayer/ui/remote_field.dart';
import 'package:opliplayer/ui/tv_pointer.dart';

/// The app on a television: arrows, OK, and the mouse moved with them.
void main() {
  setUp(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional);
  tearDown(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic);

  Future<void> show(WidgetTester tester, Widget home, {required bool pointer}) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        isTvProvider.overrideWithValue(true),
        tvPointerProvider.overrideWith((_) => Stream.value(pointer)),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (_, child) => TvPointer(child: child!),
        home: Scaffold(body: home),
      ),
    ));
    await tester.pump();
    await tester.pump();
  }

  Future<void> tapKey(WidgetTester tester, LogicalKeyboardKey key, [int times = 1]) async {
    for (var i = 0; i < times; i++) {
      await tester.sendKeyEvent(key);
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  testWidgets('short presses move the pointer step by step and OK clicks', (tester) async {
    final clicks = <String>[];
    // The pointer starts in the middle, at (400, 300).
    await show(
      tester,
      Stack(children: [
        Positioned(
          left: 472,
          top: 252,
          width: 48,
          height: 30,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => clicks.add('tap'),
            onLongPress: () => clicks.add('long'),
          ),
        ),
      ]),
      pointer: true,
    );
    await tapKey(tester, LogicalKeyboardKey.select);
    expect(clicks, isEmpty);

    await tapKey(tester, LogicalKeyboardKey.arrowRight, 4);
    await tapKey(tester, LogicalKeyboardKey.arrowUp);
    await tapKey(tester, LogicalKeyboardKey.select);
    expect(clicks, ['tap']);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
    await tester.pump(const Duration(milliseconds: 700));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
    await tester.pump();
    expect(clicks, ['tap', 'long']);
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets('a held arrow scrolls the page once at the edge, and stops when its release is lost', (tester) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await show(
      tester,
      ListView.builder(controller: scroll, itemCount: 300, itemBuilder: (_, i) => SizedBox(height: 50, child: Text('$i'))),
      pointer: true,
    );
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowDown);
    for (var i = 0; i < 100; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      if (i % 5 == 0) await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowDown);
    }
    final reached = scroll.offset;
    expect(reached, greaterThan(200));

    // No more news from the key.
    for (var i = 0; i < 80; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final stopped = scroll.offset;
    await tester.pump(const Duration(milliseconds: 300));
    expect(scroll.offset, stopped);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets('without the pointer, the arrows keep moving the selection', (tester) async {
    final pressed = <String>[];
    await show(
      tester,
      Column(children: [
        TextButton(autofocus: true, onPressed: () => pressed.add('a'), child: const Text('a')),
        TextButton(onPressed: () => pressed.add('b'), child: const Text('b')),
      ]),
      pointer: false,
    );
    await tapKey(tester, LogicalKeyboardKey.arrowDown);
    await tapKey(tester, LogicalKeyboardKey.enter);
    expect(pressed, ['b']);
  });

  testWidgets('the arrows pass over a text field, only OK opens the keyboard', (tester) async {
    final node = FocusNode();
    addTearDown(node.dispose);
    await show(
      tester,
      Column(children: [
        TextButton(autofocus: true, onPressed: () {}, child: const Text('above')),
        RemoteField(
          focusNode: node,
          builder: (n, _) => TextField(
            focusNode: n,
            decoration: InputDecoration(
              suffixIcon: IconButton(icon: const Icon(Icons.close), onPressed: () {}),
            ),
          ),
        ),
        TextButton(onPressed: () {}, child: const Text('below')),
      ]),
      pointer: false,
    );
    bool on(String label) => Focus.of(tester.element(find.text(label))).hasPrimaryFocus;

    await tapKey(tester, LogicalKeyboardKey.arrowDown);
    expect(on('above'), isFalse);
    expect(node.hasFocus, isFalse);
    expect(tester.testTextInput.isVisible, isFalse);
    // The button inside the field stays within reach.
    await tapKey(tester, LogicalKeyboardKey.arrowRight);
    expect(Focus.of(tester.element(find.byIcon(Icons.close))).hasPrimaryFocus, isTrue);
    await tapKey(tester, LogicalKeyboardKey.arrowLeft);
    await tapKey(tester, LogicalKeyboardKey.arrowDown);
    expect(on('below'), isTrue);

    await tapKey(tester, LogicalKeyboardKey.arrowUp);
    await tapKey(tester, LogicalKeyboardKey.select);
    expect(node.hasFocus, isTrue);
    expect(tester.testTextInput.isVisible, isTrue);

    // The keyboard is closed with Back, then the arrows go on from there.
    await tapKey(tester, LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(node.hasFocus, isFalse);
    expect(on('below'), isTrue);
  });

  testWidgets('a click elsewhere ends the typing, and the remote keeps a selection', (tester) async {
    final text = FocusNode();
    addTearDown(text.dispose);
    await show(
      tester,
      Column(children: [
        RemoteField(focusNode: text, builder: (n, _) => TextField(focusNode: n)),
        const SizedBox(height: 200, width: 200, child: Text('elsewhere')),
      ]),
      pointer: false,
    );
    text.requestFocus();
    await tester.pump();
    expect(text.hasFocus, isTrue);

    await tester.tap(find.text('elsewhere'));
    await tester.pump();
    await tester.pump();
    expect(text.hasFocus, isFalse);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'field for the remote');
  });

  testWidgets('on a TV the welcome screen has a selected button, and Menu turns the mouse on', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    late WidgetRef ref;
    await tester.pumpWidget(ProviderScope(
      retry: (_, _) => null,
      overrides: [
        databaseProvider.overrideWithValue(db),
        credentialsStoreProvider.overrideWithValue(MemoryCredentialsStore()),
        isTvProvider.overrideWithValue(true),
      ],
      child: Consumer(builder: (_, r, _) {
        ref = r;
        return const OpliApp();
      }),
    ));
    Future<void> settle() async {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 250)));
      await tester.pump();
      await tester.pump();
    }

    await settle();
    final l = AppLocalizations.of(tester.element(find.byType(Form)));
    expect(Focus.of(tester.element(find.text(l.linkWithPhone))).hasPrimaryFocus, isTrue);

    await tapKey(tester, LogicalKeyboardKey.contextMenu);
    await settle();
    expect(ref.read(tvPointerProvider).value, isTrue);
    expect(find.text(l.tvPointerOn), findsOneWidget);
    expect(find.text(l.tvPointerStop), findsOneWidget);

    await tapKey(tester, LogicalKeyboardKey.contextMenu);
    await settle();
    expect(find.text(l.tvPointerOn), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets('the direct display is on, and can be turned off on a TV', (tester) async {
    tester.view.physicalSize = const Size(1280, 6000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final db = AppDatabase(NativeDatabase.memory());
    await tester.pumpWidget(ProviderScope(
      retry: (_, _) => null,
      overrides: [
        databaseProvider.overrideWithValue(db),
        credentialsStoreProvider.overrideWithValue(MemoryCredentialsStore()),
        isTvProvider.overrideWithValue(true),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: SettingsScreen()),
      ),
    ));
    Future<void> settle() async {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 250)));
      await tester.pump();
      await tester.pump();
    }

    await settle();
    final l = AppLocalizations.of(tester.element(find.byType(SettingsScreen)));
    final tile = find.widgetWithText(SwitchListTile, l.directVideo);
    expect(tester.widget<SwitchListTile>(tile).value, isTrue);
    await tester.tap(tile);
    await settle();
    expect(tester.widget<SwitchListTile>(tile).value, isFalse);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 8));
  });
}
