import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opliplayer/data/accounts/account_service.dart';
import 'package:opliplayer/data/accounts/credentials_store.dart';
import 'package:opliplayer/data/catalog/content_service.dart';
import 'package:opliplayer/data/db/database.dart';
import 'package:opliplayer/data/kinds.dart';
import 'package:opliplayer/data/downloads/download_service.dart';

/// A server that can cut, ignore ranges, refuse, or drip.
class _Server {
  late HttpServer http;
  final body = List.generate(300000, (i) => i % 251);
  final ranges = <String?>[];
  int? cutAfter;
  bool allowRange = true;
  int status = 200;
  String type = 'video/mp4';
  Duration? drip;

  Future<void> start() async {
    http = await HttpServer.bind('127.0.0.1', 0);
    http.listen((r) async {
      final range = r.headers.value('range');
      ranges.add(range);
      final res = r.response..bufferOutput = false;
      try {
        if (status != 200) {
          res.statusCode = status;
          await res.close();
          return;
        }
        res.headers.set('content-type', type);
        var from = 0;
        if (range != null && allowRange) {
          from = int.parse(RegExp(r'\d+').firstMatch(range)!.group(0)!);
          res.statusCode = 206;
          res.headers.set('content-range', 'bytes $from-${body.length - 1}/${body.length}');
        }
        res.contentLength = body.length - from;
        final cut = cutAfter;
        if (cut != null) {
          cutAfter = null;
          final code = res.statusCode;
          final socket = await res.detachSocket(writeHeaders: false);
          socket
            ..write('HTTP/1.1 $code OK\r\ncontent-type: $type\r\ncontent-length: ${body.length - from}\r\n\r\n')
            ..add(body.sublist(from, from + cut));
          await socket.flush();
          await Future<void>.delayed(const Duration(milliseconds: 100));
          socket.destroy();
          return;
        }
        for (var i = from; i < body.length; i += 20000) {
          res.add(body.sublist(i, (i + 20000).clamp(0, body.length)));
          await res.flush();
          if (drip != null) await Future<void>.delayed(drip!);
        }
        await res.close();
      } catch (_) {
        // The client left.
      }
    });
  }
}

void main() {
  late Directory dir;
  late AppDatabase db;
  late _Server server;
  late ContentService content;
  late DownloadService service;
  late AccountRow account;
  int? free;

  setUp(() async {
    free = null;
    dir = Directory.systemTemp.createTempSync('dl');
    db = AppDatabase(NativeDatabase.memory());
    server = _Server();
    await server.start();
    final store = MemoryCredentialsStore();
    final ref = await store.save(const AccountCredentials(username: 'u', password: 'p'));
    final id = await db.insertAccount(AccountsCompanion.insert(
      name: 'A',
      kind: AccountKind.xtream.index,
      server: Value('http://127.0.0.1:${server.http.port}'),
      credentialsRef: ref,
      maxConnections: const Value(1),
    ));
    account = (await db.accountById(id))!;
    content = ContentService(db, AccountService(db, store));
    service = DownloadService(db, content,
        directory: () async => Directory('${dir.path}/downloads'),
        freeSpace: (_) async => free,
        retryDelays: const [0, 0, 0]);
    content.localFile = service.localFile;
  });

  tearDown(() async {
    await service.dispose();
    await server.http.close(force: true);
    await db.close();
    dir.deleteSync(recursive: true);
  });

  MovieRow movie(String key) => MovieRow(
      id: 1, accountId: account.id, externalId: key, title: 'Film: $key?', searchName: key, categoryId: 'c',
      extension: 'mkv', sortOrder: 0);

  Future<DownloadRow> until(DownloadStatus s, [String key = '7']) => db
      .watchDownloads()
      .map((l) => l.where((d) => d.stableKey == key).firstOrNull)
      .firstWhere((d) => d?.status == s.index)
      .then((d) => d!)
      .timeout(const Duration(seconds: 10));

  Future<File> fileOf(String key) async =>
      File((await service.localFile(account.id, ContentKind.movie, key))!);

  test('a film is downloaded, then plays from the device (TEL-01, TEL-03)', () async {
    expect((await content.movieStream(account, movie('7'))).local, isFalse);
    await service.addMovie(account, movie('7'));
    await until(DownloadStatus.done);
    expect(await (await fileOf('7')).readAsBytes(), server.body);
    final s = await content.movieStream(account, movie('7'));
    expect(s.local, isTrue);
    expect((await content.movieStream(account, movie('7'), remote: true)).url, startsWith('http'));
  });

  test('a cut resumes where it stopped', () async {
    server.cutAfter = 100000;
    await service.addMovie(account, movie('7'));
    await until(DownloadStatus.done);
    expect(server.ranges, [null, 'bytes=100000-']);
    expect(await (await fileOf('7')).readAsBytes(), server.body);
  });

  test('a server without ranges starts again without spoiling the file', () async {
    server
      ..cutAfter = 100000
      ..allowRange = false;
    await service.addMovie(account, movie('7'));
    await until(DownloadStatus.done);
    expect(await (await fileOf('7')).readAsBytes(), server.body);
  });

  test('pause, resume and cancel (TEL-02)', () async {
    server.drip = const Duration(milliseconds: 40);
    await service.addMovie(account, movie('7'));
    await service.addMovie(account, movie('8'));
    final first = await until(DownloadStatus.running);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    await service.pause(first.id);
    expect((await until(DownloadStatus.paused)).receivedBytes, greaterThan(0));
    // The next one takes its turn.
    await until(DownloadStatus.running, '8');
    server.drip = null;
    await service.resume(first.id);
    await until(DownloadStatus.done);
    await until(DownloadStatus.done, '8');
    expect(server.ranges.last, isNotNull);
    expect(await (await fileOf('7')).readAsBytes(), server.body);

    final file = await fileOf('7');
    await service.remove((await db.allDownloads()).first);
    expect(await file.exists(), isFalse);
    expect(await service.localFile(account.id, ContentKind.movie, '7'), isNull);
  });

  test('the only connection of the account goes to the video', () async {
    server.drip = const Duration(milliseconds: 40);
    await service.addMovie(account, movie('7'));
    await until(DownloadStatus.running);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await service.setPlaying(true);
    expect((await until(DownloadStatus.queued)).id, isNotNull);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(server.http.connectionsInfo().total, 0);
    server.drip = null;
    await service.setPlaying(false);
    await until(DownloadStatus.done);
    expect(await (await fileOf('7')).readAsBytes(), server.body);
  });

  test('causes of failure are told apart', () async {
    Future<String?> failure() async {
      await service.addMovie(account, movie('7'));
      final d = await until(DownloadStatus.failed);
      await service.remove(d);
      return d.error;
    }

    server.status = 403;
    expect(await failure(), 'accessDenied');
    server.status = 458;
    expect(await failure(), 'tooManyConnections');
    server.status = 404;
    expect(await failure(), 'missing');
    server.status = 500;
    expect(await failure(), 'network');
    server
      ..status = 200
      ..type = 'text/html';
    expect(await failure(), 'notAFile');
    server.type = 'video/mp4';
    free = 1000;
    expect(await failure(), 'noSpace');
    expect(Directory('${dir.path}/downloads').listSync(), isEmpty);
  });

  test('what the last session left is taken up again, strays are deleted', () async {
    await service.addMovie(account, movie('7'));
    final d = await until(DownloadStatus.done);
    await db.updateDownload(d.id, DownloadsCompanion(status: Value(DownloadStatus.running.index)));
    final stray = File('${dir.path}/downloads/99.mkv')..writeAsStringSync('x');
    await service.start();
    await until(DownloadStatus.done);
    expect(stray.existsSync(), isFalse);
  });
}
