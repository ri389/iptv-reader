import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opliplayer/data/accounts/account_service.dart';
import 'package:opliplayer/data/accounts/credentials_store.dart';
import 'package:opliplayer/data/accounts/url_vault.dart';
import 'package:opliplayer/data/catalog/content_service.dart';
import 'package:opliplayer/data/db/database.dart';
import 'package:opliplayer/data/kinds.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

const _playlist = '''
#EXTM3U
#EXTINF:-1 group-title="Info",Chaine 1
http://tv.example/live/jean/SECRET-PASS/1.ts
#EXTINF:-1 group-title="Films",Un film
http://tv.example/movie/jean/SECRET-PASS/2.mp4
#EXTINF:-1 group-title="Series",Une serie S01E01
http://tv.example/series/jean/SECRET-PASS/3.mkv
''';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('vault'));
  tearDown(() => dir.deleteSync(recursive: true));

  Future<bool> onDisk(String text) async {
    for (final f in dir.listSync().whereType<File>()) {
      if (f.path.contains('db.sqlite') && String.fromCharCodes(await f.readAsBytes()).contains(text)) return true;
    }
    return false;
  }

  test('M3U addresses never reach the disk in clear, and still play (SEC-01, PLT-08)', () async {
    final db = AppDatabase(NativeDatabase(File('${dir.path}/db.sqlite')));
    final accounts = AccountService(db, MemoryCredentialsStore());
    final file = File('${dir.path}/ma liste.m3u')..writeAsStringSync(_playlist);
    final id = await accounts.addM3uFile(file.path);
    final account = (await db.accountById(id))!;
    expect(account.name, 'ma liste');
    final content = ContentService(db, accounts);
    final channel = (await db.select(db.channels).get()).single;
    expect((await content.channelStream(account, channel)).url, 'http://tv.example/live/jean/SECRET-PASS/1.ts');
    final movie = (await db.select(db.movies).get()).single;
    expect((await content.movieStream(account, movie)).url, endsWith('/2.mp4'));

    // Opened again: read again, not added twice.
    expect(await accounts.addM3uFile(file.path), id);
    expect(await accounts.isLocalFile(account), isTrue);
    await db.close();
    expect(await onDisk('SECRET-PASS'), isFalse);
  });

  test('an old database keeps its data and loses its readable addresses (FIA-06)', () async {
    final path = '${dir.path}/db.sqlite';
    // A database as version 1.0.0 left it.
    var db = AppDatabase(NativeDatabase(File(path)));
    final id = await db.insertAccount(AccountsCompanion.insert(name: 'Maison', kind: 1, credentialsRef: 'r'));
    await db.toggleFavorite(1, id, ContentKind.live, 'c1');
    for (var i = 0; i < 2500; i++) {
      await db.into(db.channels).insert(ChannelsCompanion.insert(
            accountId: id,
            externalId: 'c$i',
            name: 'C$i',
            searchName: 'c$i',
            variantKey: 'c$i',
            categoryId: 'x',
            sortOrder: i,
            streamUrl: Value('http://tv.example/live/jean/SECRET-PASS/$i.ts'),
          ));
    }
    await db.close();
    final raw = sqlite.sqlite3.open(path);
    for (final t in ['hidden_channels', 'reminders', 'downloads']) {
      raw.execute('DROP TABLE $t');
    }
    raw
      ..execute('PRAGMA user_version = 1')
      ..close();
    expect(await onDisk('SECRET-PASS'), isTrue);

    db = AppDatabase(NativeDatabase(File(path)));
    final vault = UrlVault(MemoryCredentialsStore());
    await vault.sealOldAddresses(db);
    expect((await db.allAccounts()).single.name, 'Maison');
    expect((await db.watchFavorites(1, id).first).single.stableKey, 'c1');
    expect(await db.allDownloads(), isEmpty);
    final c = (await db.channelByKey(id, 'c2499'))!;
    expect(await vault.open(c.streamUrl!), 'http://tv.example/live/jean/SECRET-PASS/2499.ts');
    await db.close();
    expect(await onDisk('SECRET-PASS'), isFalse);
  });

  test('a lost key gives no address rather than a wrong one', () async {
    final sealed = (await UrlVault(MemoryCredentialsStore()).sealAll(['http://a/b.ts', null]));
    expect(sealed.last, isNull);
    expect(await UrlVault(MemoryCredentialsStore()).open(sealed.first!), isNull);
  });
}
