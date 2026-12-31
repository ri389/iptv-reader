import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:opliplayer/data/catalog/content_service.dart';
import 'package:opliplayer/data/recording/live_recorder.dart';

/// [n] transport stream packets, all marked with [mark].
List<int> _ts(int n, int mark) => [for (var i = 0; i < n; i++) ...[0x47, ...List.filled(187, mark)]];

void main() {
  late Directory dir;
  late HttpServer server;
  var connections = 0;
  setUp(() async {
    connections = 0;
    dir = Directory.systemTemp.createTempSync('rec');
    server = await HttpServer.bind('127.0.0.1', 0);
  });
  tearDown(() async {
    await server.close(force: true);
    dir.deleteSync(recursive: true);
  });
  LiveRecorder recorder(String path, {void Function(RecordingError)? onEnded}) => LiveRecorder(
      stream: PlayableStream('http://127.0.0.1:${server.port}$path'),
      file: File('${dir.path}/sub/a.ts'),
      onEnded: onEnded);

  test('one connection feeds the file and the player, cuts included (ENR-01)', () async {
    server.listen((r) async {
      connections++;
      final mark = connections;
      r.response.bufferOutput = false;
      try {
        for (var i = 0; i < 5; i++) {
          r.response.add(_ts(20, mark));
          await r.response.flush();
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        if (connections > 1) await Future<void>.delayed(const Duration(seconds: 5));
        await r.response.close();
      } catch (_) {}
    });
    final rec = recorder('/live.ts');
    await rec.start();
    final got = <int>[];
    final client = HttpClient();
    final res = await (await client.getUrl(Uri.parse(rec.url))).close();
    final sub = res.listen(got.addAll, onError: (_) {});
    while (rec.bytes < 200 * 188) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(connections, 2); // the first ended, the second took over
    await rec.stop();
    await sub.cancel();
    client.close(force: true);
    final bytes = await rec.file.readAsBytes();
    expect(bytes, [..._ts(100, 1), ..._ts(100, 2)]);
    expect(got, bytes);
  });

  test('other programs cannot read the channel', () async {
    server.listen((r) async {
      r.response.bufferOutput = false;
      r.response.add(_ts(20, 1));
      await r.response.flush();
    });
    final rec = recorder('/live.ts');
    await rec.start();
    final res = await (await HttpClient().getUrl(Uri.parse(rec.url).replace(path: '/live.ts'))).close();
    expect(res.statusCode, 404);
    await rec.stop();
  });

  test('HLS: best quality, segments once each and in order', () async {
    var polls = 0;
    server.listen((r) async {
      final path = r.uri.path;
      if (path == '/master.m3u8') {
        r.response.write('#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=100\nlow.m3u8\n'
            '#EXT-X-STREAM-INF:AVERAGE-BANDWIDTH=9,BANDWIDTH=900\nhigh/index.m3u8\n');
      } else if (path == '/high/index.m3u8') {
        final first = 10 + polls++;
        r.response.write('#EXTM3U\n#EXT-X-TARGETDURATION:1\n#EXT-X-MEDIA-SEQUENCE:$first\n'
            '${[for (var i = first; i < first + 5; i++) '#EXTINF:1,\n$i.ts'].join('\n')}\n');
      } else if (path.startsWith('/high/')) {
        r.response.add(_ts(4, int.parse(RegExp(r'\d+').firstMatch(path)!.group(0)!)));
      }
      await r.response.close();
    });
    final rec = recorder('/master.m3u8');
    await rec.start();
    while (rec.bytes < 5 * 4 * 188) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    await rec.stop();
    final b = await rec.file.readAsBytes();
    final marks = [for (var i = 1; i < b.length; i += 188 * 4) b[i]];
    expect(marks.take(5), [12, 13, 14, 15, 16]);
  });

  test('protected or unknown streams are refused, and leave no file', () async {
    server.listen((r) async {
      r.response.write(r.uri.path == '/drm.m3u8'
          ? '#EXTM3U\n#EXT-X-KEY:METHOD=AES-128,URI="k"\n#EXTINF:1,\na.ts\n'
          : '<html>${'x' * 3000}</html>');
      await r.response.close();
    });
    for (final path in ['/drm.m3u8', '/page.ts']) {
      final rec = recorder(path);
      await expectLater(
          rec.start(), throwsA(isA<RecordingFailure>().having((f) => f.error, 'error', RecordingError.unsupported)));
      expect(await rec.file.exists(), isFalse);
    }
  });

  test('file names are accepted by Windows', () {
    expect(recordingFileName('FR| TF1: "HD" ?', DateTime(2026, 12, 31, 20, 5, 9)), 'FR TF1 HD 2026-12-31 20h05.09.ts');
    expect(recordingFileName('???', DateTime(2026)), startsWith('IPTV 2026'));
  });
}
