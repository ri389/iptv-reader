import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:opliplayer/data/images/image_store.dart';

void main() {
  late Directory dir;
  late HttpServer server;
  var hits = 0;
  var status = 200;

  setUp(() async {
    hits = 0;
    status = 200;
    dir = await Directory.systemTemp.createTemp('opli_images');
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((r) async {
      hits++;
      r.response.statusCode = status;
      r.response.add(Uint8List(1000));
      await r.response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
    // Windows may hold a file just written for a moment.
    for (var i = 0; ; i++) {
      try {
        await dir.delete(recursive: true);
        break;
      } on FileSystemException {
        if (i >= 20) rethrow;
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    }
  });

  String url(int i) => 'http://127.0.0.1:${server.port}/$i.jpg';
  ImageStore store({int maxBytes = 1 << 20}) => ImageStore(directory: () async => dir, maxBytes: maxBytes);

  test('an image is downloaded once, even after a restart', () async {
    final first = store();
    await Future.wait([first.load(url(1)), first.load(url(1))]);
    await first.load(url(1));
    expect((await store().load(url(1))).length, 1000);
    expect(hits, 1);
  });

  test('a missing image is not asked for again and again', () async {
    status = 404;
    final s = store();
    for (var i = 0; i < 3; i++) {
      await expectLater(s.load(url(1)), throwsA(isA<HttpException>()));
    }
    expect(hits, 1);
  });

  test('more images than parallel downloads all arrive', () async {
    final s = store();
    final all = await Future.wait([for (var i = 0; i < 30; i++) s.load(url(i))]);
    expect(all, hasLength(30));
    expect(hits, 30);
  });

  test('the oldest images leave when the limit is passed', () async {
    final s = store();
    for (var i = 0; i < 10; i++) {
      await s.load(url(i));
    }
    final files = dir.listSync().whereType<File>().toList();
    await files.first.setLastModified(DateTime(2020));
    await store(maxBytes: 5000).trim(dir);
    expect(dir.listSync(), hasLength(4));
    expect(files.first.existsSync(), isFalse);
  });

  test('posters are asked for at the size they are shown at', () {
    const poster = 'https://image.tmdb.org/t/p/w600_and_h900_bestv2/a.jpg';
    expect(sizedImageUrl(poster, pixels: 442), 'https://image.tmdb.org/t/p/w342/a.jpg');
    expect(sizedImageUrl(poster, pixels: 442, light: true), 'https://image.tmdb.org/t/p/w185/a.jpg');
    // Never larger than what the catalog links.
    expect(sizedImageUrl('https://image.tmdb.org/t/p/w154/a.jpg', pixels: 442), contains('/w154/'));
    expect(sizedImageUrl('http://logo.example/a.png', pixels: 100), 'http://logo.example/a.png');
  });
}
