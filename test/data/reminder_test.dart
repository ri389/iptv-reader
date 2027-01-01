import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opliplayer/data/catalog/content_service.dart';
import 'package:opliplayer/data/db/database.dart';
import 'package:opliplayer/data/reminders/reminder_service.dart';

class _Notifier implements ReminderNotifier {
  bool allowed = true;
  final planned = <int>{};
  final introduced = <int>[];
  @override
  Future<bool> prepare() async => allowed;
  @override
  Future<void> introduce(ReminderRow r) async {
    // Before the first planned one, which Windows would drop.
    expect(planned, isEmpty);
    introduced.add(r.id);
  }

  @override
  Future<void> schedule(ReminderRow r) async => planned.add(r.id);
  @override
  Future<void> cancel(int id) async => planned.remove(id);
}

void main() {
  late AppDatabase db;
  late _Notifier notifier;
  late ReminderService service;
  const channel = ChannelRow(
      id: 1, accountId: 1, externalId: 'c', name: 'TF1', searchName: 'tf1', variantKey: 'tf1', qualityRank: 0,
      categoryId: 'x', archiveDays: 0, sortOrder: 0);
  Programme at(Duration d) => Programme(
      title: 'JT', start: DateTime.now().add(d), end: DateTime.now().add(d + const Duration(hours: 1)));

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    notifier = _Notifier();
    service = ReminderService(db, notifier);
    await service.start();
  });
  tearDown(() async {
    service.dispose();
    await db.close();
  });

  test('only the first reminder of a device shows a notification at once', () async {
    await service.toggle(1, channel, at(const Duration(hours: 2)));
    await service.toggle(1, channel, at(const Duration(hours: 4)));
    expect(notifier.introduced, hasLength(1));
    expect(notifier.planned, hasLength(2));
  });

  test('set then removed, notification included', () async {
    final p = at(const Duration(hours: 2));
    expect(await service.toggle(1, channel, p), (added: true, notified: true));
    expect(notifier.planned, hasLength(1));
    expect(await service.toggle(1, channel, p), (added: false, notified: false));
    expect(notifier.planned, isEmpty);
    expect(await db.watchReminders().first, isEmpty);
  });

  test('on screen, the app tells it itself instead of the system (EPG-08)', () async {
    service.viewer = 1;
    final due = service.due.first;
    // Told two seconds ahead, and stored without the milliseconds: a slow
    // machine needs the rest to get there in time.
    await service.toggle(1, channel, at(const Duration(seconds: 6)));
    expect((await due.timeout(const Duration(seconds: 12))).title, 'JT');
    expect(notifier.planned, isEmpty);
  });

  test('in the background or for another profile, the system tells it', () async {
    service.viewer = 2;
    var shown = false;
    service.due.listen((_) => shown = true);
    await service.toggle(1, channel, at(const Duration(seconds: 3)));
    await Future<void>.delayed(const Duration(seconds: 3));
    expect(shown, isFalse);
    expect(notifier.planned, hasLength(1));
  });
}
