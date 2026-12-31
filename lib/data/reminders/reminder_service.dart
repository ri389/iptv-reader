import 'dart:async';

import 'package:drift/drift.dart';

import '../catalog/content_service.dart';
import '../db/database.dart';

/// System notifications, planned ahead so that they come even with the app
/// closed.
abstract class ReminderNotifier {
  /// Asks for the permissions the system wants. False when refused.
  Future<bool> prepare();

  /// Shows at once that [r] is set, for the first reminder of this device.
  /// Windows drops the planned notifications of an app it never saw notify.
  Future<void> introduce(ReminderRow r);
  Future<void> schedule(ReminderRow r);
  Future<void> cancel(int id);
}

/// Reminders at the start of a programme (EPG-08). While the app is on
/// screen it shows those of its viewer itself; otherwise the system does.
class ReminderService {
  ReminderService(this.db, this.notifier, {DateTime Function()? clock}) : _now = clock ?? DateTime.now;

  final AppDatabase db;
  final ReminderNotifier notifier;
  final DateTime Function() _now;

  /// The profile that has the app on screen, if any.
  int? viewer;

  final _due = StreamController<ReminderRow>.broadcast();

  /// Programmes that start now, for the app to show.
  Stream<ReminderRow> get due => _due.stream;

  StreamSubscription<List<ReminderRow>>? _sub;
  Timer? _timer;
  final _shown = <int>{};

  /// Slightly before the system, whose own notification is then not needed.
  static const _lead = Duration(seconds: 2);

  static const _introducedKey = 'notificationsIntroduced';

  Future<void> start() async {
    final now = _now();
    await (db.delete(db.reminders)..where((r) => r.endAt.isSmallerThanValue(now))).go();
    _sub ??= db.watchReminders().listen(_plan);
  }

  void _plan(List<ReminderRow> all) {
    _timer?.cancel();
    final now = _now();
    final next = all.where((r) => r.startAt.subtract(_lead).isAfter(now) && !_shown.contains(r.id)).toList();
    if (next.isEmpty) return;
    final at = next.first.startAt.subtract(_lead);
    // Long timers drift while a device sleeps: looked at again every hour.
    final wait = at.difference(now);
    _timer = Timer(wait > const Duration(hours: 1) ? const Duration(hours: 1) : wait, () async {
      final now = _now();
      for (final r in next) {
        if (r.startAt.subtract(_lead).isAfter(now)) break;
        // Late by more than a minute: the device was asleep, the system did it.
        if (r.profileId != viewer || now.difference(r.startAt) > const Duration(minutes: 1)) continue;
        _shown.add(r.id);
        await notifier.cancel(r.id);
        if (!_due.isClosed) _due.add(r);
      }
      _plan(await db.watchReminders().first);
    });
  }

  /// Adds a reminder, or removes it. [notified] is false when the system
  /// refuses notifications: it then only shows while the app is open.
  Future<({bool added, bool notified})> toggle(int profileId, ChannelRow channel, Programme programme) async {
    final existing = await find(profileId, channel, programme);
    if (existing != null) {
      await remove(existing);
      return (added: false, notified: false);
    }
    final notified = await notifier.prepare();
    final row = await db.insertReminder(RemindersCompanion.insert(
      profileId: profileId,
      accountId: channel.accountId,
      channelKey: channel.externalId,
      channelName: channel.name,
      title: programme.title,
      startAt: programme.start,
      endAt: programme.end,
    ));
    if (notified) {
      if (await db.setting(_introducedKey) == null) {
        await notifier.introduce(row);
        await db.setSetting(_introducedKey, 'true');
      }
      await notifier.schedule(row);
    }
    return (added: true, notified: notified);
  }

  /// Of a profile or an account about to be deleted.
  Future<void> removeAll({int? profileId, int? accountId}) async {
    for (final r in await db.watchReminders().first) {
      if (r.profileId == profileId || r.accountId == accountId) await remove(r);
    }
  }

  Future<void> remove(ReminderRow r) async {
    await notifier.cancel(r.id);
    await db.deleteReminder(r.id);
  }

  Future<ReminderRow?> find(int profileId, ChannelRow channel, Programme programme) async =>
      (await db.watchReminders().first)
          .where((r) =>
              r.profileId == profileId &&
              r.accountId == channel.accountId &&
              r.channelKey == channel.externalId &&
              r.startAt.difference(programme.start).inSeconds == 0)
          .firstOrNull;

  Future<ReminderRow?> byId(int id) async =>
      (await db.watchReminders().first).where((r) => r.id == id).firstOrNull;

  void dispose() {
    _timer?.cancel();
    unawaited(_sub?.cancel());
    unawaited(_due.close());
  }
}
