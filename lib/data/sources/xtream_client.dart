import 'dart:convert';
import 'dart:isolate';

import 'package:dio/dio.dart';

import 'models.dart';
import '../errors.dart';
import 'xtream_parser.dart';

class XtreamCredentials {
  const XtreamCredentials({required this.server, required this.username, required this.password});

  final String server;
  final String username;
  final String password;

  /// Accepts "host:port", "http://host:port/", ".../player_api.php" and
  /// ".../get.php?..." and returns "scheme://host:port".
  static String normalizeServer(String input) {
    var s = input.trim();
    if (!s.contains('://')) s = 'http://$s';
    final uri = Uri.tryParse(s);
    if (uri == null || uri.host.isEmpty) return s;
    var path = uri.path;
    for (final suffix in ['/player_api.php', '/get.php', '/xmltv.php', '/panel_api.php']) {
      if (path.endsWith(suffix)) path = path.substring(0, path.length - suffix.length);
    }
    path = path.replaceAll(RegExp(r'/+$'), '');
    return Uri(scheme: uri.scheme, host: uri.host, port: uri.hasPort ? uri.port : null, path: path).toString();
  }

  /// Recognises an M3U link served by an Xtream panel (CPT-04).
  static XtreamCredentials? fromM3uUrl(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || !uri.path.endsWith('get.php')) return null;
    final user = uri.queryParameters['username'];
    final pass = uri.queryParameters['password'];
    if (user == null || pass == null || user.isEmpty || pass.isEmpty) return null;
    return XtreamCredentials(server: normalizeServer(url), username: user, password: pass);
  }
}

/// Builds Xtream stream addresses at play time (section 7: they are never stored).
class XtreamUrls {
  const XtreamUrls(this.credentials);

  final XtreamCredentials credentials;

  String get _base => XtreamCredentials.normalizeServer(credentials.server);
  String get _auth => '${Uri.encodeComponent(credentials.username)}/${Uri.encodeComponent(credentials.password)}';

  String live(String streamId, {String extension = 'ts'}) => '$_base/live/$_auth/$streamId.$extension';
  String movie(String streamId, String? extension) => '$_base/movie/$_auth/$streamId.${extension ?? 'mp4'}';
  String episode(String episodeId, String? extension) => '$_base/series/$_auth/$episodeId.${extension ?? 'mp4'}';

  /// Catch-up URL (RPL-02).
  String timeshift(String streamId, DateTime start, Duration duration) {
    final s = start.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    final stamp = '${s.year}-${two(s.month)}-${two(s.day)}:${two(s.hour)}-${two(s.minute)}';
    return '$_base/timeshift/$_auth/${duration.inMinutes}/$stamp/$streamId.ts';
  }
}

/// Talks to an Xtream Codes `player_api.php` endpoint.
class XtreamClient {
  XtreamClient(
    this.credentials, {
    Dio? dio,
    String? userAgent,
    this.retryDelays = const [Duration(seconds: 2), Duration(seconds: 6)],
  })
      : _userAgent = userAgent ?? defaultUserAgent,
        _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 120),
              responseType: ResponseType.plain,
            ));

  /// Some panels only answer requests shaped like the mainstream Android
  /// Xtream apps (OkHttp user agent plus a form content type), and reply
  /// HTTP 513 to anything else. Used when the account sets no user agent.
  static const defaultUserAgent = 'okhttp/4.9.3';

  /// A list cut on the way is asked again: starting the whole catalog over
  /// would cost several megabytes.
  final List<Duration> retryDelays;

  final XtreamCredentials credentials;
  final Dio _dio;
  final String _userAgent;
  static const _parser = XtreamParser();

  XtreamUrls get urls => XtreamUrls(credentials);

  Future<String> _getRaw(Map<String, String> params, {CancelToken? cancel}) async {
    final base = XtreamCredentials.normalizeServer(credentials.server);
    final query = {'username': credentials.username, 'password': credentials.password, ...params};
    try {
      final res = await _dio.get<String>(
        '$base/player_api.php',
        queryParameters: query,
        cancelToken: cancel,
        options: Options(
          responseType: ResponseType.plain,
          headers: {'User-Agent': _userAgent, 'Content-Type': Headers.formUrlEncodedContentType},
        ),
      );
      return res.data ?? '';
    } on DioException catch (e) {
      throw _failureFrom(e);
    }
  }

  Future<String> _getAgain(Map<String, String> params, CancelToken? cancel) async {
    for (final delay in retryDelays) {
      try {
        return _whole(await _getRaw(params, cancel: cancel));
      } on SourceFailure catch (f) {
        final passing = f.kind == SourceFailureKind.timeout || f.kind == SourceFailureKind.unreachable;
        if (!passing || (cancel?.isCancelled ?? false)) rethrow;
        await Future<void>.delayed(delay);
      }
    }
    return _whole(await _getRaw(params, cancel: cancel));
  }

  /// A server that does not announce the length can stop in the middle of a
  /// list without any error: only the missing end shows it.
  static String _whole(String body) {
    final text = body.trim();
    final cut = (text.startsWith('[') && !text.endsWith(']')) || (text.startsWith('{') && !text.endsWith('}'));
    if (cut) throw const SourceFailure(SourceFailureKind.unreachable, 'The list was cut on the way');
    return body;
  }

  Future<Object?> _get(Map<String, String> params, {CancelToken? cancel}) async =>
      decodeJson(await _getRaw(params, cancel: cancel));

  static Object? decodeJson(String body) {
    if (body.trim().isEmpty) return null;
    try {
      return jsonDecode(body);
    } on FormatException catch (e) {
      throw SourceFailure(SourceFailureKind.invalidList, e.message);
    }
  }

  /// Checks credentials before an account is saved (CPT-01, CPT-09).
  Future<AccountStatus> authenticate() async {
    final json = await _get(const {});
    if (!_parser.isAuthenticated(json)) {
      throw const SourceFailure(SourceFailureKind.invalidCredentials);
    }
    final status = _parser.parseAccount(json);
    if (status.expiresAt != null && status.expiresAt!.isBefore(DateTime.now().toUtc())) {
      throw const SourceFailure(SourceFailureKind.expired);
    }
    if (!status.active) throw const SourceFailure(SourceFailureKind.expired);
    return status;
  }

  Future<AccountStatus> accountStatus() async => _parser.parseAccount(await _get(const {}));

  /// Downloads and converts the whole catalog. [onProgress] gets a value in 0..1.
  Future<SourceCatalog> fetchCatalog({void Function(double)? onProgress, CancelToken? cancel}) async {
    var step = 0;
    const steps = 6;
    Future<String> next(String action) async {
      final r = await _getAgain({'action': action}, cancel);
      onProgress?.call(++step / steps);
      return r;
    }

    final liveCats = _parser.parseCategories(decodeJson(await next('get_live_categories')), ContentKind.live);
    final vodCats = _parser.parseCategories(decodeJson(await next('get_vod_categories')), ContentKind.movie);
    final seriesCats = _parser.parseCategories(decodeJson(await next('get_series_categories')), ContentKind.series);
    final liveRaw = await next('get_live_streams');
    final vodRaw = await next('get_vod_streams');
    final seriesRaw = await next('get_series');

    // Decoding and converting tens of thousands of entries runs in a
    // background isolate so the interface never freezes (SYN-01).
    return _parseInIsolate([...liveCats, ...vodCats, ...seriesCats], liveRaw, vodRaw, seriesRaw);
  }

  /// The isolate closure is built here, not in [fetchCatalog]: there it would
  /// share that method's context, which holds [onProgress] and its owner,
  /// and such objects cannot be sent to another isolate.
  static Future<SourceCatalog> _parseInIsolate(
          List<SourceCategory> categories, String liveRaw, String vodRaw, String seriesRaw) =>
      Isolate.run(() => _parseCatalog(categories, liveRaw, vodRaw, seriesRaw));

  static SourceCatalog _parseCatalog(List<SourceCategory> categories, String liveRaw, String vodRaw, String seriesRaw) {
    const p = XtreamParser();
    final live = p.parseLiveStreams(decodeJson(liveRaw));
    final vod = p.parseVodStreams(decodeJson(vodRaw));
    final series = p.parseSeries(decodeJson(seriesRaw));
    return SourceCatalog(
      categories: categories,
      channels: live.items,
      movies: vod.items,
      series: series.items,
      skippedEntries: live.skipped + vod.skipped + series.skipped,
    );
  }

  Future<SourceSeriesDetails> seriesInfo(String seriesId) async =>
      _parser.parseSeriesInfo(await _get({'action': 'get_series_info', 'series_id': seriesId}));

  Future<SourceMovieDetails> vodInfo(String vodId) async =>
      _parser.parseVodInfo(await _get({'action': 'get_vod_info', 'vod_id': vodId}));

  /// Current and next programmes for one channel (EPG-01, EPG-02).
  Future<List<SourceProgram>> shortEpg(String streamId, {int limit = 4}) async =>
      _parser.parseShortEpg(await _get({'action': 'get_short_epg', 'stream_id': streamId, 'limit': '$limit'}));

  static SourceFailure _failureFrom(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.sendTimeout:
        return const SourceFailure(SourceFailureKind.timeout);
      case DioExceptionType.connectionError:
        return const SourceFailure(SourceFailureKind.unreachable);
      case DioExceptionType.badResponse:
        final code = e.response?.statusCode ?? 0;
        // Some panels answer 513 to a wrong username or password.
        if (code == 401 || code == 403 || code == 513) return SourceFailure(SourceFailureKind.invalidCredentials, 'HTTP $code');
        if (code == 404) return SourceFailure(SourceFailureKind.unreachable, 'HTTP $code');
        return SourceFailure(SourceFailureKind.unknown, 'HTTP $code');
      default:
        return SourceFailure(SourceFailureKind.unreachable, e.type.name);
    }
  }
}
