import 'dart:async';
import 'dart:io';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../data/accounts/account_service.dart';
import '../data/accounts/credentials_store.dart';
import '../data/catalog/content_service.dart';
import '../data/db/database.dart';
import '../data/downloads/download_service.dart';
import '../data/kinds.dart';
import '../data/link/link_service.dart';
import '../data/link/link_state.dart';
import '../data/link/link_store.dart';
import '../data/playback_settings.dart';
import '../data/profiles/profile_service.dart';
import '../data/reminders/reminder_service.dart';
import '../data/sync/sync_service.dart';
import '../l10n/app_localizations.dart';
import '../platform/notifications.dart';
import '../platform/platform_bridge.dart';

/// Overridden in `main` with the opened database.
final databaseProvider = Provider<AppDatabase>((ref) => throw UnimplementedError('databaseProvider'));

final credentialsStoreProvider = Provider<CredentialsStore>((ref) => SecureCredentialsStore());

final accountServiceProvider = Provider<AccountService>(
  (ref) => AccountService(ref.watch(databaseProvider), ref.watch(credentialsStoreProvider)),
);

final syncServiceProvider = Provider<SyncService>((ref) {
  final s = SyncService(ref.watch(databaseProvider), ref.watch(accountServiceProvider));
  ref.onDispose(s.dispose);
  return s;
});

final contentServiceProvider = Provider<ContentService>(
  (ref) => ContentService(ref.watch(databaseProvider), ref.watch(accountServiceProvider)),
);

/// Texts for what is shown outside the screens, such as notifications.
AppLocalizations currentTexts(Ref ref) => lookupAppLocalizations(basicLocaleListResolution(
      [ref.read(localeProvider).value ?? PlatformDispatcher.instance.locale],
      AppLocalizations.supportedLocales,
    ));

final downloadServiceProvider = Provider<DownloadService>((ref) {
  final content = ref.watch(contentServiceProvider);
  final s = DownloadService(
    ref.watch(databaseProvider),
    content,
    // On Windows, not the roaming folder: it may be copied over a network.
    directory: () async => Directory(p.join(
        (Platform.isWindows ? await getApplicationCacheDirectory() : await getApplicationSupportDirectory()).path,
        'downloads')),
    freeSpace: PlatformBridge.freeSpace,
    onActivity: (d) => unawaited(d == null
        ? PlatformBridge.downloadsDone()
        : PlatformBridge.downloading(
            title: d.title,
            percent: d.fraction == null ? null : (d.fraction! * 100).floor(),
            channel: currentTexts(ref).downloads,
          )),
  );
  content.localFile = s.localFile;
  ref.onDispose(s.dispose);
  return s;
});

final downloadsProvider = StreamProvider<List<DownloadRow>>((ref) => ref.watch(databaseProvider).watchDownloads());

final downloadProgressProvider = StreamProvider<DownloadProgress?>((ref) async* {
  final s = ref.watch(downloadServiceProvider);
  yield s.current;
  yield* s.progress;
});

final downloadOfProvider = Provider.family<DownloadRow?, ({int accountId, ContentKind kind, String key})>((ref, arg) =>
    ref
        .watch(downloadsProvider)
        .value
        ?.where((d) => d.accountId == arg.accountId && d.kind == arg.kind.index && d.stableKey == arg.key)
        .firstOrNull);

final notifierProvider = Provider<SystemNotifier>((ref) => SystemNotifier(() => currentTexts(ref)));

final reminderServiceProvider = Provider<ReminderService>((ref) {
  final s = ReminderService(ref.watch(databaseProvider), ref.watch(notifierProvider));
  ref.onDispose(s.dispose);
  return s;
});

final remindersProvider = StreamProvider<List<ReminderRow>>((ref) => ref.watch(databaseProvider).watchReminders());

/// Programmes the current profile wants to be reminded of.
final reminderKeysProvider = Provider<Set<String>>((ref) {
  final profile = ref.watch(activeProfileIdProvider);
  return {
    for (final r in ref.watch(remindersProvider).value ?? const <ReminderRow>[])
      if (r.profileId == profile) reminderKey(r.accountId, r.channelKey, r.startAt),
  };
});

String reminderKey(int accountId, String channelKey, DateTime start) =>
    '$accountId|$channelKey|${start.millisecondsSinceEpoch ~/ 1000}';

/// A stream of an account opened or closed: refreshes and downloads leave it
/// the connection.
Future<void> streamActivity(SyncService sync, DownloadService downloads, bool active) async {
  sync.setPlaying(active);
  await downloads.setPlaying(active);
}

/// Deletes an account with all that depends on it (CPT-06).
Future<void> deleteAccount(WidgetRef ref, AccountRow account) async {
  final (reminders, accounts, downloads) =
      (ref.read(reminderServiceProvider), ref.read(accountServiceProvider), ref.read(downloadServiceProvider));
  await reminders.removeAll(accountId: account.id);
  await accounts.delete(account);
  await downloads.accountDeleted();
}

/// Set by `main` from the platform channel; true on Android TV.
final isTvProvider = Provider<bool>((ref) => false);

/// True where the QR code is shown (PC, TV); the phone scans it.
final isLinkHostProvider = Provider<bool>((ref) => !Platform.isAndroid || ref.watch(isTvProvider));

final linkStoreProvider = Provider<LinkStore>((ref) => SecureLinkStore());

final linkServiceProvider = Provider<LinkService>((ref) {
  final db = ref.watch(databaseProvider);
  final s = LinkService(
    db: db,
    store: ref.watch(linkStoreProvider),
    state: LinkState(
      db,
      ref.watch(accountServiceProvider),
      onAccountAdded: (id) => unawaited(ref.read(syncServiceProvider).sync(id)),
    ),
    isHost: ref.watch(isLinkHostProvider),
    deviceName: PlatformBridge.deviceName,
  );
  ref.onDispose(s.dispose);
  return s;
});

final linkedDevicesProvider = StreamProvider<List<LinkedDevice>>((ref) => ref.watch(linkServiceProvider).watchDevices());

/// When a linked device last synced; null on the PC, which only answers.
final linkLastSyncProvider = StreamProvider.family<DateTime?, String>((ref, id) => ref
    .watch(databaseProvider)
    .watchSetting(LinkService.lastSyncKey(id))
    .map((v) => v == null ? null : DateTime.fromMillisecondsSinceEpoch(int.parse(v))));

final profileServiceProvider = Provider<ProfileService>((ref) => ProfileService(ref.watch(databaseProvider)));

final profilesProvider = StreamProvider<List<ProfileRow>>((ref) => ref.watch(profileServiceProvider).watchProfiles());

final _savedProfileIdProvider = StreamProvider<int?>((ref) => ref.watch(profileServiceProvider).watchActiveId());

/// The profile in use: the saved one, else the first (PRO-01).
final activeProfileProvider = Provider<ProfileRow?>((ref) {
  final list = ref.watch(profilesProvider).value;
  if (list == null || list.isEmpty) return null;
  final saved = ref.watch(_savedProfileIdProvider).value;
  return list.where((p) => p.id == saved).firstOrNull ?? list.first;
});

/// Every usage row (favorites, progress, prefs, settings) is keyed by it.
final activeProfileIdProvider = Provider<int>((ref) => ref.watch(activeProfileProvider)?.id ?? defaultProfileId);

/// True once a profile was picked in this session (PRO-02).
final profileChosenProvider = NotifierProvider<ProfileChosen, bool>(ProfileChosen.new);

class ProfileChosen extends Notifier<bool> {
  @override
  bool build() => false;

  void set() => state = true;
}

/// Switches profile; locked content locks again for the new viewer.
Future<void> switchProfile(WidgetRef ref, int profileId) async {
  await ref.read(profileServiceProvider).setActive(profileId);
  ref.read(parentalUnlockedProvider.notifier).lock();
  ref.read(profileChosenProvider.notifier).set();
}

final accountsProvider = StreamProvider<List<AccountRow>>((ref) => ref.watch(databaseProvider).watchAccounts());

const _activeAccountKey = 'activeAccount';

final activeAccountProvider = StreamProvider<AccountRow?>((ref) async* {
  final db = ref.watch(databaseProvider);
  final accounts = await ref.watch(accountsProvider.future);
  await for (final id in db.watchSetting(_activeAccountKey)) {
    if (accounts.isEmpty) {
      yield null;
      continue;
    }
    final wanted = int.tryParse(id ?? '');
    yield accounts.firstWhere((a) => a.id == wanted, orElse: () => accounts.first);
  }
});

Future<void> setActiveAccount(WidgetRef ref, int accountId) =>
    ref.read(databaseProvider).setSetting(_activeAccountKey, '$accountId');

// ---- app settings -------------------------------------------------------------

final localeProvider = StreamProvider<Locale?>((ref) => ref
    .watch(databaseProvider)
    .watchSetting('locale')
    .map((v) => v == null || v.isEmpty ? null : Locale(v)));

final themeModeProvider = StreamProvider<ThemeMode>((ref) => ref
    .watch(databaseProvider)
    .watchSetting('theme')
    .map((v) => v == 'light' ? ThemeMode.light : ThemeMode.dark));

/// For slow or metered connections: lighter posters and channel qualities.
final dataSaverProvider = StreamProvider<bool>(
    (ref) => ref.watch(databaseProvider).watchSetting('dataSaver').map((v) => v == 'true'));

final hardwareDecodingProvider = StreamProvider<bool>(
    (ref) => ref.watch(databaseProvider).watchSetting('hwdec').map((v) => v != 'false'));

/// TV: the decoder puts its pictures on screen itself, see PlayerSession.
final directVideoProvider = StreamProvider<bool>(
    (ref) => ref.watch(databaseProvider).watchSetting('directVideo').map((v) => v != 'false'));

final bufferModeProvider = StreamProvider<BufferMode>((ref) => ref
    .watch(databaseProvider)
    .watchSetting('buffer')
    .map((v) => BufferMode.values.asNameMap()[v] ?? BufferMode.normal));

/// Warns before using mobile data (REG-04).
final warnMobileDataProvider = StreamProvider<bool>(
    (ref) => ref.watch(databaseProvider).watchSetting('warnMobileData').map((v) => v != 'false'));

/// Windows: the window stays above the others (PLT-07).
final alwaysOnTopProvider = StreamProvider<bool>(
    (ref) => ref.watch(databaseProvider).watchSetting('alwaysOnTop').map((v) => v == 'true'));

/// Whether the device has a small window for the video (LEC-10).
final canPipProvider = FutureProvider<bool>((_) => PlatformBridge.canPip());

/// TV: what the app is drawn with, see [PlatformBridge.screen].
final screenProvider = FutureProvider.autoDispose<Map<String, Object?>?>((_) => PlatformBridge.screen());

/// Mouse moved with the arrows of the remote, on TV.
final tvPointerProvider = StreamProvider<bool>(
    (ref) => ref.watch(databaseProvider).watchSetting('tvPointer').map((v) => v == 'true'));

Future<void> setTvPointer(WidgetRef ref, bool on) => ref.read(databaseProvider).setSetting('tvPointer', '$on');

/// Where recordings go (ENR-01).
final recordFolderProvider = StreamProvider<String>((ref) => ref
    .watch(databaseProvider)
    .watchSetting('recordFolder')
    .map((v) => v ?? p.join(Platform.environment['USERPROFILE'] ?? '.', 'Videos', 'IPTV Reader')));

/// Settings that are only read when something starts, such as playback. A
/// provider nobody listens to is paused: read alone, it would never answer.
final settingsReadOnce = [
  dataSaverProvider,
  hardwareDecodingProvider,
  directVideoProvider,
  bufferModeProvider,
  recordFolderProvider,
];

/// A setting of the current profile, such as its languages.
final profileSettingProvider = StreamProvider.family<String?, String>((ref, key) =>
    ref.watch(databaseProvider).watchSetting(key, profileId: ref.watch(activeProfileIdProvider)));

// ---- sync progress -------------------------------------------------------------

final syncProgressProvider = StreamProvider.family<SyncProgress?, int>((ref, accountId) async* {
  final sync = ref.watch(syncServiceProvider);
  yield sync.current(accountId);
  yield* sync.progress.where((p) => p.accountId == accountId);
});

// ---- catalog views ---------------------------------------------------------------

typedef CategoryScope = ({int accountId, ContentKind kind});

final categoriesProvider = StreamProvider.family<List<CategoryRow>, CategoryScope>(
  (ref, arg) => ref.watch(databaseProvider).watchCategories(arg.accountId, arg.kind),
);

/// Number of entries per category, recounted when the catalog changes.
final categoryCountsProvider = FutureProvider.family<Map<String, int>, CategoryScope>((ref, arg) {
  ref
    ..watch(categoriesProvider(arg))
    ..watch(syncProgressProvider(arg.accountId).select((p) => p.value?.done));
  final hidden = arg.kind == ContentKind.live ? ref.watch(hiddenKeysProvider(arg.accountId)) : const <String>{};
  return ref.watch(databaseProvider).categoryCounts(arg.accountId, arg.kind, hidden: hidden);
});

final categoryPrefsProvider = StreamProvider<List<CategoryPrefRow>>(
  (ref) => ref.watch(databaseProvider).watchCategoryPrefs(ref.watch(activeProfileIdProvider)),
);

/// Effective state of one category for the current profile.
({bool hidden, bool locked}) categoryState(CategoryRow c, CategoryPrefRow? pref) =>
    (hidden: pref?.hidden ?? false, locked: pref?.locked ?? c.adult);

/// Category keys the current profile must not see: hidden ones, and locked
/// ones (adult by default, PAR-02) until the PIN is entered (PAR-03).
/// Null while loading, so nothing locked can flash on screen.
final excludedCategoriesProvider = Provider.family<Set<String>?, CategoryScope>(
    (ref, arg) => _excluded(ref, arg, unlocked: ref.watch(parentalUnlockedProvider)));

/// The same as if the PIN had not been entered, for what is seen outside the
/// app, such as the home screen of a TV.
final alwaysExcludedCategoriesProvider =
    Provider.family<Set<String>?, CategoryScope>((ref, arg) => _excluded(ref, arg, unlocked: false));

Set<String>? _excluded(Ref ref, CategoryScope arg, {required bool unlocked}) {
  final cats = ref.watch(categoriesProvider(arg)).value;
  final prefs = ref.watch(categoryPrefsProvider).value;
  if (cats == null || prefs == null) return null;
  final byKey = {
    for (final p in prefs.where((p) => p.accountId == arg.accountId && p.kind == arg.kind.index)) p.categoryKey: p,
  };
  final out = <String>{};
  for (final c in cats) {
    final s = categoryState(c, byKey[c.externalId]);
    if (s.hidden || (s.locked && !unlocked)) out.add(c.externalId);
  }
  return out;
}

final hiddenChannelsProvider = StreamProvider<List<HiddenChannelRow>>(
    (ref) => ref.watch(databaseProvider).watchHiddenChannels(ref.watch(activeProfileIdProvider)));

/// Channels hidden one by one, with all their qualities (DIR-08).
final hiddenKeysProvider = Provider.family<Set<String>, int>((ref, accountId) => {
      for (final h in ref.watch(hiddenChannelsProvider).value ?? const <HiddenChannelRow>[])
        if (h.accountId == accountId) h.variantKey,
    });

/// Keeps of [rows] what may be shown: neither locked nor hidden (PAR-03). An
/// entry whose category is unknown stays out, as it might be locked; those
/// kept on the device say theirs.
Future<List<ProgressRow>> visibleEntries(Ref ref, int accountId, List<ProgressRow> rows, {bool asLocked = false}) async {
  final provider = asLocked ? alwaysExcludedCategoriesProvider : excludedCategoriesProvider;
  Set<String>? excluded(ContentKind k) => ref.watch(provider((accountId: accountId, kind: k)));
  final live = excluded(ContentKind.live);
  final movies = excluded(ContentKind.movie);
  final series = excluded(ContentKind.series);
  if (live == null || movies == null || series == null) return const [];
  final db = ref.read(databaseProvider);

  Iterable<String> keys(ContentKind k) => rows.where((r) => r.kind == k.index).map((r) => r.stableKey);
  final channels = await db.categoriesOf(accountId, ContentKind.live, keys(ContentKind.live));
  final films = await db.categoriesOf(accountId, ContentKind.movie, keys(ContentKind.movie));
  final shows = await db.categoriesOf(accountId, ContentKind.series,
      rows.where((r) => r.kind == ContentKind.episode.index).map((r) => r.seriesKey).nonNulls);
  final kept = {
    for (final d in await db.allDownloads())
      if (d.accountId == accountId) '${d.kind}|${d.stableKey}': d.categoryId,
  };
  return [
    for (final r in rows)
      if (switch (ContentKind.values[r.kind]) {
        ContentKind.live => (channels[r.stableKey], live),
        ContentKind.movie => (films[r.stableKey] ?? kept['${r.kind}|${r.stableKey}'], movies),
        _ => (shows[r.seriesKey] ?? kept['${r.kind}|${r.stableKey}'], series),
      }
          case (final String category, final Set<String> out) when !out.contains(category))
        r,
  ];
}

/// Categories shown in a browser, in provider order, without hidden ones.
/// Locked ones stay listed with a padlock and ask for the PIN when opened.
final visibleCategoriesProvider =
    Provider.family<AsyncValue<List<({CategoryRow category, bool locked})>>, CategoryScope>((ref, arg) {
  final cats = ref.watch(categoriesProvider(arg));
  final prefs = ref.watch(categoryPrefsProvider);
  if (prefs.value == null) return cats.hasError ? AsyncError(cats.error!, cats.stackTrace!) : const AsyncLoading();
  final unlocked = ref.watch(parentalUnlockedProvider);
  final byKey = {
    for (final p in prefs.value!.where((p) => p.accountId == arg.accountId && p.kind == arg.kind.index))
      p.categoryKey: p,
  };
  return cats.whenData((list) => [
        for (final c in list)
          if (!categoryState(c, byKey[c.externalId]).hidden)
            (category: c, locked: categoryState(c, byKey[c.externalId]).locked && !unlocked),
      ]);
});

/// True for the rest of the session once the PIN has been entered.
final parentalUnlockedProvider = NotifierProvider<ParentalUnlock, bool>(ParentalUnlock.new);

class ParentalUnlock extends Notifier<bool> {
  @override
  bool build() => false;

  void unlock() => state = true;
  void lock() => state = false;
}

final favoritesProvider = StreamProvider.family<List<FavoriteRow>, int>((ref, accountId) {
  final profile = ref.watch(activeProfileIdProvider);
  return ref.watch(databaseProvider).watchFavorites(profile, accountId);
});

/// Favorite keys for quick "is favorite" checks.
final favoriteKeysProvider = Provider.family<Set<String>, int>((ref, accountId) {
  final favs = ref.watch(favoritesProvider(accountId)).value ?? const [];
  return {for (final f in favs) '${f.kind}|${f.stableKey}'};
});

String favoriteKey(ContentKind kind, String stableKey) => '${kind.index}|$stableKey';

Future<bool> toggleFavorite(WidgetRef ref, int accountId, ContentKind kind, String key) =>
    ref.read(databaseProvider).toggleFavorite(ref.read(activeProfileIdProvider), accountId, kind, key);
