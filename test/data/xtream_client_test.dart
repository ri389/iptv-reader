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
}
