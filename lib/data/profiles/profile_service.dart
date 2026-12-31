import 'package:drift/drift.dart';

import '../db/database.dart';

/// Profiles of the household (PRO-01). Favorites, history, resume points,
/// hidden categories and settings are kept per profile.
class ProfileService {
  ProfileService(this.db);

  final AppDatabase db;

  static const activeKey = 'activeProfile';
  static const avatarCount = 8;

  Stream<List<ProfileRow>> watchProfiles() =>
      (db.select(db.profiles)..orderBy([(p) => OrderingTerm.asc(p.id)])).watch();

  Future<List<ProfileRow>> profiles() => (db.select(db.profiles)..orderBy([(p) => OrderingTerm.asc(p.id)])).get();

  /// The saved active profile, or the first one.
  Stream<ProfileRow?> watchActive() async* {
    await for (final list in watchProfiles()) {
      final id = int.tryParse(await db.setting(activeKey) ?? '');
      yield list.where((p) => p.id == id).firstOrNull ?? list.firstOrNull;
    }
  }

  Stream<int?> watchActiveId() => db.watchSetting(activeKey).map((v) => int.tryParse(v ?? ''));

  Future<void> setActive(int id) => db.setSetting(activeKey, '$id');

  Future<int> create(String name, {int avatar = 0}) => db.into(db.profiles).insert(
        ProfilesCompanion.insert(name: name.trim(), avatar: Value(avatar % avatarCount)),
      );

  Future<void> update(int id, {String? name, int? avatar}) =>
      (db.update(db.profiles)..where((p) => p.id.equals(id))).write(ProfilesCompanion(
        name: name == null ? const Value.absent() : Value(name.trim()),
        avatar: avatar == null ? const Value.absent() : Value(avatar % avatarCount),
      ));

  /// Deletes a profile and everything it owns. The last profile cannot go.
  Future<bool> delete(int id) async {
    final all = await profiles();
    if (all.length <= 1 || all.every((p) => p.id != id)) return false;
    await db.transaction(() async {
      await (db.delete(db.favorites)..where((t) => t.profileId.equals(id))).go();
      await (db.delete(db.watchProgress)..where((t) => t.profileId.equals(id))).go();
      await (db.delete(db.categoryPrefs)..where((t) => t.profileId.equals(id))).go();
      await (db.delete(db.hiddenChannels)..where((t) => t.profileId.equals(id))).go();
      await (db.delete(db.reminders)..where((t) => t.profileId.equals(id))).go();
      await (db.delete(db.settings)..where((t) => t.profileId.equals(id))).go();
      await (db.delete(db.profiles)..where((t) => t.id.equals(id))).go();
    });
    final active = int.tryParse(await db.setting(activeKey) ?? '');
    if (active == id) await setActive(all.firstWhere((p) => p.id != id).id);
    return true;
  }
}
