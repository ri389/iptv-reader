import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/accounts/account_service.dart';
import '../data/accounts/credentials_store.dart';
import '../data/catalog/content_service.dart';
import '../data/db/database.dart';
import '../data/kinds.dart';
import '../data/link/link_service.dart';
import '../data/link/link_state.dart';
import '../data/link/link_store.dart';
import '../data/profiles/profile_service.dart';
import '../data/sync/sync_service.dart';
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
  return ref.watch(databaseProvider).categoryCounts(arg.accountId, arg.kind);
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
final excludedCategoriesProvider = Provider.family<Set<String>?, CategoryScope>((ref, arg) {
  final cats = ref.watch(categoriesProvider(arg)).value;
  final prefs = ref.watch(categoryPrefsProvider).value;
  if (cats == null || prefs == null) return null;
  final unlocked = ref.watch(parentalUnlockedProvider);
  final byKey = {
    for (final p in prefs.where((p) => p.accountId == arg.accountId && p.kind == arg.kind.index)) p.categoryKey: p,
  };
  final out = <String>{};
  for (final c in cats) {
    final s = categoryState(c, byKey[c.externalId]);
    if (s.hidden || (s.locked && !unlocked)) out.add(c.externalId);
  }
  return out;
});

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
