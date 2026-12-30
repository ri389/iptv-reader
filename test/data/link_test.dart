import 'dart:io';

import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opliplayer/data/accounts/account_service.dart';
import 'package:opliplayer/data/accounts/credentials_store.dart';
import 'package:opliplayer/data/db/database.dart';
import 'package:opliplayer/data/kinds.dart';
import 'package:opliplayer/data/link/link_client.dart';
import 'package:opliplayer/data/link/link_protocol.dart';
import 'package:opliplayer/data/link/link_service.dart';
import 'package:opliplayer/data/link/link_state.dart';
import 'package:opliplayer/data/link/link_store.dart';
import 'package:opliplayer/data/profiles/profile_service.dart';

/// One simulated device: own database, own keystore, real sockets.
class Device {
  Device(String name, {required bool host, int port = 0}) : db = AppDatabase(NativeDatabase.memory()) {
    accounts = AccountService(db, credentials);
    link = LinkService(
      db: db,
      store: links,
      state: LinkState(db, accounts, onAccountAdded: added.add),
      isHost: host,
      deviceName: () async => name,
      port: port,
    );
  }

  final AppDatabase db;
  final credentials = MemoryCredentialsStore();
  final links = MemoryLinkStore();
  final added = <int>[];
  late final AccountService accounts;
  late final LinkService link;

  Future<int> addAccount([String user = 'user']) => accounts.importAccount(
        name: 'Maison',
        kind: AccountKind.xtream,
        server: 'http://tv.example',
        credentials: AccountCredentials(username: user, password: 'secret'),
      );

  Future<void> watch(int account, String key, {int position = 1000, required DateTime at, int profile = 1}) =>
      db.saveProgress(WatchProgressCompanion.insert(
        profileId: profile,
        accountId: account,
        kind: ContentKind.movie.index,
        stableKey: key,
        title: 'Film $key',
        positionMs: Value(position),
        updatedAt: at,
      ));

  Future<Set<String>> favorites([int profile = 1]) async => {
        for (final f in await db.select(db.favorites).get())
          if (f.profileId == profile) f.stableKey,
      };

  Future<void> close() async {
    await link.dispose();
    await db.close();
  }
}

void main() {
  late Device phone;
  late Device pc;
  final noon = DateTime(2026, 12, 30, 12);

  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  setUp(() {
    phone = Device('Telephone', host: false);
    pc = Device('PC', host: true);
  });

  tearDown(() async {
    await phone.close();
    await pc.close();
  });

  Future<PairingCode> show() async {
    final (code, _) = await pc.link.openPairing();
    // Through the text of the QR code, then on the loopback address.
    final read = PairingCode.parse(code.encode())!;
    expect(read.name, 'PC');
    return PairingCode(addresses: ['127.0.0.1'], port: read.port, key: read.key, name: read.name);
  }

  test('scanning the code brings the account, profile, favorites and resume points to the PC', () async {
    final id = await phone.addAccount();
    await ProfileService(phone.db).update(1, name: 'Daril', avatar: 3);
    await phone.db.toggleFavorite(1, id, ContentKind.live, 'chaine|1');
    await phone.db.setCategoryPref(
        profileId: 1, accountId: id, kind: ContentKind.movie, categoryKey: '42', hidden: true);
    await phone.watch(id, 'f1', position: 90000, at: noon);

    await phone.link.pair(await show());

    final account = (await pc.db.allAccounts()).single;
    expect(account.server, 'http://tv.example');
    expect((await pc.accounts.credentials(account))!.password, 'secret');
    expect(pc.added, [account.id], reason: 'its catalog must be downloaded');
    final profile = (await pc.db.select(pc.db.profiles).get()).single;
    expect((profile.name, profile.avatar), ('Daril', 3));
    expect(await pc.favorites(), {'chaine|1'});
    expect((await pc.db.categoryPrefsFor(1)).single.hidden, isTrue);
    final p = await pc.db.progressFor(1, account.id, ContentKind.movie, 'f1');
    expect((p!.positionMs, p.updatedAt), (90000, noon));
    expect(pc.links.devices.single.name, 'Telephone');
    expect(pc.links.devices.single.key, phone.links.devices.single.key);
  });

  test('a new phone receives everything from the PC', () async {
    final id = await pc.addAccount();
    await pc.db.toggleFavorite(1, id, ContentKind.movie, 'm');
    await phone.link.pair(await show());
    expect(await phone.db.allAccounts(), hasLength(1));
    expect(phone.added, hasLength(1));
    expect(await phone.favorites(), {'m'});
  });

  test('later changes travel both ways, deletions included', () async {
    final a = await phone.addAccount();
    for (final k in ['a', 'b', 'c']) {
      await phone.db.toggleFavorite(1, a, ContentKind.movie, k);
    }
    await phone.watch(a, 'f1', position: 1000, at: noon);
    await phone.watch(a, 'f2', position: 1000, at: noon);
    await phone.link.pair(await show());
    final b = (await pc.db.allAccounts()).single.id;

    await phone.db.toggleFavorite(1, a, ContentKind.movie, 'a');
    await pc.db.toggleFavorite(1, b, ContentKind.movie, 'b');
    await pc.db.toggleFavorite(1, b, ContentKind.movie, 'd');
    await phone.watch(a, 'f1', position: 2000, at: noon.add(const Duration(minutes: 1)));
    await pc.watch(b, 'f1', position: 5000, at: noon.add(const Duration(minutes: 2)));
    await pc.db.deleteProgress(1, b, ContentKind.movie.index, 'f2');
    await phone.link.syncNow();

    expect(await phone.favorites(), {'c', 'd'});
    expect(await pc.favorites(), {'c', 'd'});
    expect((await phone.db.progressFor(1, a, ContentKind.movie, 'f1'))!.positionMs, 5000);
    expect(await phone.db.progressFor(1, a, ContentKind.movie, 'f2'), isNull);
  });

  test('profiles match by name, extra ones are created with their data', () async {
    final a = await phone.addAccount();
    await ProfileService(phone.db).update(1, name: 'Daril');
    final kid = await ProfileService(phone.db).create('Enfants');
    await phone.db.toggleFavorite(kid, a, ContentKind.series, 'dessin');
    await pc.addAccount();
    final salon = await ProfileService(pc.db).create('Salon');
    await ProfileService(pc.db).create('daril ');
    await phone.link.pair(await show());

    Future<Set<String>> names(Device d) async =>
        {for (final p in await d.db.select(d.db.profiles).get()) p.name.trim().toLowerCase()};
    expect(await names(phone), {'daril', 'enfants', 'salon', 'profil 1'});
    expect(await names(pc), {'daril', 'enfants', 'salon', 'profil 1'});
    final pcKid = (await pc.db.select(pc.db.profiles).get()).firstWhere((p) => p.name == 'Enfants').id;
    expect(await pc.favorites(pcKid), {'dessin'});
    expect(await pc.db.allAccounts(), hasLength(1), reason: 'same account on both sides');

    // A rename follows; a deletion stays local and does not come back.
    await ProfileService(pc.db).update(pcKid, name: 'Petits');
    await ProfileService(pc.db).delete(salon);
    await phone.link.syncNow();
    expect(await names(phone), {'daril', 'petits', 'salon', 'profil 1'});
    expect(await names(pc), {'daril', 'petits', 'profil 1'});
  });

  test('an account removed on one device is neither restored nor removed elsewhere', () async {
    final a = await phone.addAccount();
    await phone.db.toggleFavorite(1, a, ContentKind.movie, 'm');
    await phone.link.pair(await show());
    await pc.accounts.delete((await pc.db.allAccounts()).single);
    await phone.link.syncNow();
    expect(await pc.db.allAccounts(), isEmpty);
    expect(await phone.db.allAccounts(), hasLength(1));
    expect(await phone.favorites(), {'m'});
  });

  test('a code works once, and a wrong key is refused', () async {
    await phone.addAccount();
    final code = await show();
    final forged = PairingCode(addresses: code.addresses, port: code.port, key: randomToken(32), name: '');
    final kind = isA<LinkFailure>().having((f) => f.kind, 'kind', LinkFailureKind.invalid);
    await expectLater(phone.link.pair(forged), throwsA(kind));
    await phone.link.pair(code);
    final other = Device('Autre', host: false);
    addTearDown(other.close);
    await expectLater(other.link.pair(code),
        throwsA(isA<LinkFailure>().having((f) => f.kind, 'kind', LinkFailureKind.expired)));
    expect(pc.links.devices, hasLength(1));
  });

  test('credentials never travel in clear', () async {
    await phone.addAccount('mon-identifiant');
    final code = await show();
    // A relay between the two devices records everything.
    final seen = <int>[];
    final relay = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(relay.close);
    relay.listen((client) async {
      final server = await Socket.connect('127.0.0.1', code.port);
      client.listen((d) {
        seen.addAll(d);
        server.add(d);
      }, onDone: server.destroy, onError: (_) {});
      server.listen((d) {
        seen.addAll(d);
        client.add(d);
      }, onDone: client.destroy, onError: (_) {});
    });
    await phone.link.pair(PairingCode(addresses: code.addresses, port: relay.port, key: code.key, name: ''));
    expect(await pc.db.allAccounts(), hasLength(1));
    final text = String.fromCharCodes(seen);
    expect(text, contains('POST /link'));
    for (final secret in ['mon-identifiant', 'secret', 'tv.example', code.key]) {
      expect(text, isNot(contains(secret)));
    }
  });

  test('unlinking stops the sync on both sides and keeps the data', () async {
    await phone.addAccount();
    await phone.link.pair(await show());
    await phone.link.unlink(phone.links.devices.single);
    expect(phone.links.devices, isEmpty);
    expect(pc.links.devices, isEmpty);
    expect(await pc.db.allAccounts(), hasLength(1));
  });

  test('unreachable addresses of the PC do not slow the pairing down', () async {
    await phone.addAccount();
    final code = await show();
    final watch = Stopwatch()..start();
    // Reserved, silent addresses first: one by one they would cost 3 s each.
    await phone.link.pair(PairingCode(
        addresses: ['10.255.255.1', '10.255.255.2', '127.0.0.1'], port: code.port, key: code.key, name: ''));
    expect(watch.elapsed, lessThan(const Duration(seconds: 3)));
    expect(phone.links.devices.single.addresses.first, '127.0.0.1');
  });

  test('finds the PC again when its address changed', () async {
    // A fixed port is needed for the discovery message.
    final free = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = free.port;
    await free.close();
    final tv = Device('Tele', host: true, port: port);
    addTearDown(tv.close);
    final (code, _) = await tv.link.openPairing();
    final client = LinkClient(deviceId: 'phone', deviceName: 'P', discoveryPort: port);
    final paired = await client.pair(PairingCode(addresses: ['127.0.0.1'], port: code.port, key: code.key, name: ''));
    final lost = LinkedDevice(id: paired.id, name: paired.name, key: paired.key, addresses: const ['127.0.0.9'], port: 1);
    final found = await client.open(lost);
    expect(found.device.port, code.port);
  });

  test('only accepts codes pointing to the home network', () {
    String code(String ip) => PairingCode(addresses: [ip], port: 1, key: randomToken(32), name: 'x').encode();
    expect(PairingCode.parse(code('192.168.1.20')), isNotNull);
    expect(PairingCode.parse(code('10.0.0.4')), isNotNull);
    expect(PairingCode.parse(code('8.8.8.8')), isNull);
    expect(PairingCode.parse(code('172.32.0.1')), isNull);
    expect(PairingCode.parse('https://example.com/#a'), isNull);
    expect(PairingCode.parse('WIFI:S:maison;;'), isNull);
  });
}
