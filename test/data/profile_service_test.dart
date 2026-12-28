import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opliplayer/data/db/database.dart';
import 'package:opliplayer/data/kinds.dart';
import 'package:opliplayer/data/profiles/profile_service.dart';

void main() {
  late AppDatabase db;
  late ProfileService profiles;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    profiles = ProfileService(db);
  });

  tearDown(() => db.close());

  test('creates profiles and falls back to the first one as active', () async {
    final kid = await profiles.create('  Léa ', avatar: 11);
    final list = await profiles.profiles();
    expect(list.map((p) => p.name), ['Profil 1', 'Léa']);
    expect(list.last.avatar, 11 % ProfileService.avatarCount);
    expect((await profiles.watchActive().first)!.id, defaultProfileId);
    await profiles.setActive(kid);
    expect((await profiles.watchActive().first)!.id, kid);
  });

  test('usage data is separated per profile (PRO-01)', () async {
    final other = await profiles.create('Autre');
    final acc = await db.insertAccount(AccountsCompanion.insert(name: 'A', kind: 0, credentialsRef: 'r'));
    await db.toggleFavorite(defaultProfileId, acc, ContentKind.live, 'tf1');
    expect(await db.watchFavorites(other, acc).first, isEmpty);
    expect(await db.watchFavorites(defaultProfileId, acc).first, hasLength(1));
  });

  test('deleting a profile removes its data and moves the active one', () async {
    final other = await profiles.create('Autre');
    final acc = await db.insertAccount(AccountsCompanion.insert(name: 'A', kind: 0, credentialsRef: 'r'));
    await db.toggleFavorite(other, acc, ContentKind.movie, 'm1');
    await db.setSetting('audioLang', 'fre', profileId: other);
    await profiles.setActive(other);

    expect(await profiles.delete(other), isTrue);
    expect(await db.select(db.favorites).get(), isEmpty);
    expect(await db.setting('audioLang', profileId: other), isNull);
    expect((await profiles.watchActive().first)!.id, defaultProfileId);
  });

  test('the last profile cannot be deleted', () async {
    expect(await profiles.delete(defaultProfileId), isFalse);
    expect(await profiles.profiles(), hasLength(1));
  });
}
