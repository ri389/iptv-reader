import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:dio/dio.dart';

import 'm3u_parser.dart';
import 'models.dart';
import '../errors.dart';

/// Reads an M3U or M3U8 playlist, over HTTP(S) or from a file of this device,
/// and parses it (CPT-02, PLT-08).
class M3uSource {
  M3uSource(this.url, {Dio? dio, String? userAgent})
      : _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 180),
              responseType: ResponseType.bytes,
              followRedirects: true,
              maxRedirects: 8,
              headers: {'User-Agent': ?userAgent},
            ));

  final String url;
  final Dio _dio;

  Future<String> download({void Function(double)? onProgress, CancelToken? cancel}) async {
    if (url.startsWith('file:')) {
      try {
        return utf8.decode(await File.fromUri(Uri.parse(url)).readAsBytes(), allowMalformed: true);
      } on FileSystemException {
        throw const SourceFailure(SourceFailureKind.unreachable, 'file');
      }
    }
    try {
      final res = await _dio.get<List<int>>(
        url,
        cancelToken: cancel,
        onReceiveProgress: (received, total) {
          if (total > 0) onProgress?.call(received / total);
        },
      );
      final bytes = res.data ?? const [];
      return utf8.decode(bytes, allowMalformed: true);
    } on DioException catch (e) {
      switch (e.type) {
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.receiveTimeout:
          throw const SourceFailure(SourceFailureKind.timeout);
        case DioExceptionType.badResponse:
          final code = e.response?.statusCode ?? 0;
          if (code == 401 || code == 403) {
            throw SourceFailure(SourceFailureKind.invalidCredentials, 'HTTP $code');
          }
          throw SourceFailure(SourceFailureKind.unreachable, 'HTTP $code');
        default:
          throw SourceFailure(SourceFailureKind.unreachable, e.type.name);
      }
    }
  }

  /// Downloads then parses in a background isolate.
  Future<SourceCatalog> fetchCatalog({void Function(double)? onProgress, CancelToken? cancel}) async {
    final content = await download(onProgress: onProgress, cancel: cancel);
    return parseContent(content);
  }

  /// Parses playlist text in a background isolate; also used for local files (CPT-03).
  static Future<SourceCatalog> parseContent(String content) async {
    if (!M3uParser.looksLikeM3u(content)) {
      throw const SourceFailure(SourceFailureKind.invalidList);
    }
    final catalog = await Isolate.run(() => const M3uParser().parse(content));
    if (catalog.totalEntries == 0) throw const SourceFailure(SourceFailureKind.invalidList);
    return catalog;
  }
}
