import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opliplayer/data/errors.dart';
import 'package:opliplayer/data/sources/xtream_client.dart';

class _Recorder implements HttpClientAdapter {
  _Recorder([this.status = 200]);

  final int status;
  RequestOptions? last;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    last = options;
    final action = options.uri.queryParameters['action'];
    if (action != null) {
      final body = switch (action) {
        'get_live_categories' => [{'category_id': '1', 'category_name': 'News'}],
        'get_live_streams' => [{'stream_id': 10, 'name': 'Channel', 'category_id': '1'}],
        _ => <Object>[],
      };
      return ResponseBody.fromString(jsonEncode(body), status);
    }
    return ResponseBody.fromString(
      jsonEncode({
        'user_info': {'auth': 1, 'status': 'Active', 'exp_date': null, 'max_connections': '1', 'active_cons': '0'},
        'server_info': {},
      }),
      status,
      headers: {Headers.contentTypeHeader: ['application/json']},
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  const creds = XtreamCredentials(server: 'http://example.test', username: 'u', password: 'p');

  Dio dioWith(_Recorder r) => Dio()..httpClientAdapter = r;

  test('sends an Android-app user agent and form content type by default', () async {
    final rec = _Recorder();
    await XtreamClient(creds, dio: dioWith(rec)).authenticate();
    expect(rec.last!.headers['User-Agent'], XtreamClient.defaultUserAgent);
    expect(rec.last!.headers['content-type'] ?? rec.last!.contentType, Headers.formUrlEncodedContentType);
    expect(rec.last!.method, 'GET');
    expect(rec.last!.uri.path, '/player_api.php');
  });

  test('a user agent set on the account wins', () async {
    final rec = _Recorder();
    await XtreamClient(creds, dio: dioWith(rec), userAgent: 'Custom/1.0').authenticate();
    expect(rec.last!.headers['User-Agent'], 'Custom/1.0');
  });

  test('HTTP 513 is reported as invalid credentials', () async {
    final call = XtreamClient(creds, dio: dioWith(_Recorder(513))).authenticate();
    await expectLater(
      call,
      throwsA(isA<SourceFailure>().having((f) => f.kind, 'kind', SourceFailureKind.invalidCredentials)),
    );
  });

  test('fetchCatalog works when progress is reported to an object holding a timer', () async {
    final owner = _ProgressOwner();
    final catalog = await XtreamClient(creds, dio: dioWith(_Recorder())).fetchCatalog(onProgress: owner.report);
    owner.dispose();
    expect(catalog.channels.single.name, 'Channel');
    expect(owner.last, 1);
  });
}

/// Mimics SyncService: an object that cannot cross isolates (it holds a Timer).
class _ProgressOwner {
  final _timer = Timer.periodic(const Duration(hours: 1), (_) {});
  double last = 0;
  void report(double p) => last = p;
  void dispose() => _timer.cancel();
}
