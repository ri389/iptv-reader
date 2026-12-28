import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opliplayer/data/accounts/credentials_store.dart';
import 'package:opliplayer/data/db/database.dart';
import 'package:opliplayer/data/kinds.dart';
import 'package:opliplayer/data/parental/pin_service.dart';

void main() {
  late AppDatabase db;
  late MemoryCredentialsStore store;
  late DateTime now;
  late PinService pins;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    store = MemoryCredentialsStore();
    now = DateTime(2026, 12, 28, 20);
    pins = PinService(db, store, clock: () => now);
  });

  tearDown(() => db.close());

  test('stores only a salted hash (SEC-05)', () async {
    await pins.setPin('1234');
    final all = await db.select(db.settings).get();
    expect(all.map((s) => s.value), isNot(contains('1234')));
    expect(await pins.hasPin(), isTrue);
    expect((await pins.verify('1234')).check, PinCheck.ok);
  });

  test('same PIN gives different hashes with different salts', () {
    expect(PinService.hash('1234', 'a'), isNot(PinService.hash('1234', 'b')));
  });

  test('blocks for 5 minutes after 5 wrong codes (PAR-04)', () async {
    await pins.setPin('1234');
    for (var i = 4; i >= 1; i--) {
      final r = await pins.verify('0000');
      expect(r.check, PinCheck.wrong);
      expect(r.attemptsLeft, i);
    }
    expect((await pins.verify('0000')).check, PinCheck.blocked);
    // Even the right code is refused while blocked.
    expect((await pins.verify('1234')).check, PinCheck.blocked);
    now = now.add(const Duration(minutes: 5, seconds: 1));
    expect((await pins.verify('1234')).check, PinCheck.ok);
  });

  test('a forgotten PIN is reset with the account password (PAR-05)', () async {
    final ref = await store.save(const AccountCredentials(username: 'u', password: 'secret'));
    await db.insertAccount(AccountsCompanion.insert(name: 'A', kind: AccountKind.xtream.index, credentialsRef: ref));
    await pins.setPin('1234');
    expect(await pins.resetWithAccountSecret('wrong'), isFalse);
    expect(await pins.hasPin(), isTrue);
    expect(await pins.resetWithAccountSecret('secret'), isTrue);
    expect(await pins.hasPin(), isFalse);
  });

  test('rejects PINs that are not 4 digits', () {
    expect(PinService.isValidPin('123'), isFalse);
    expect(PinService.isValidPin('12a4'), isFalse);
    expect(PinService.isValidPin('0420'), isTrue);
  });
}
