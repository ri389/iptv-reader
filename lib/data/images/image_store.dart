import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

/// Posters and logos kept on the device, so that each one is downloaded once
/// (PER-08).
class ImageStore {
  ImageStore({required this.directory, HttpClient? client, this.maxBytes = 200 * 1024 * 1024, this.maxParallel = 6})
      : _injected = client;

  /// Where the files go; null keeps nothing on disk.
  final Future<Directory?> Function() directory;
  final int maxBytes;

  /// A slow connection shared between too many downloads finishes none.
  final int maxParallel;
  final HttpClient? _injected;

  late final HttpClient _client = _injected ?? (HttpClient()..connectionTimeout = const Duration(seconds: 20));
  late final Future<Directory?> _dir = _openDirectory();
  final _running = <String, Future<Uint8List>>{};
  final _waiting = <void Function()>[];
  final _missing = <String, DateTime>{};
  int _active = 0;

  Future<Directory?> _openDirectory() async {
    try {
      final dir = await directory();
      if (dir == null) return null;
      await dir.create(recursive: true);
      unawaited(trim(dir).catchError((_) {}));
      return dir;
    } catch (_) {
      return null;
    }
  }

  Future<Uint8List> load(String url) =>
      _running[url] ??= _load(url).whenComplete(() {
        _running.remove(url);
      });

  Future<Uint8List> _load(String url) async {
    final dir = await _dir;
    final file = dir == null ? null : File(p.join(dir.path, sha1.convert(utf8.encode(url)).toString()));
    if (file != null) {
      try {
        final bytes = await file.readAsBytes();
        // The date orders the files from least to most recently seen.
        unawaited(file.setLastModified(DateTime.now()).catchError((_) {}));
        return bytes;
      } on FileSystemException {
        // Not kept yet.
      }
    }
    final gone = _missing[url];
    if (gone != null && DateTime.now().difference(gone) < const Duration(minutes: 30)) {
      throw const HttpException('missing image');
    }
    final bytes = await _inTurn(() => _download(url));
    if (file != null) {
      try {
        final part = File('${file.path}.part');
        await part.writeAsBytes(bytes, flush: false);
        await part.rename(file.path);
      } on FileSystemException {
        // Shown all the same; it will be downloaded again.
      }
    }
    return bytes;
  }

  /// The latest request goes first: it is what the screen shows now, while
  /// the older ones may have been scrolled past.
  Future<T> _inTurn<T>(Future<T> Function() job) async {
    if (_active >= maxParallel) {
      final turn = Completer<void>();
      _waiting.add(turn.complete);
      await turn.future;
    }
    _active++;
    try {
      return await job();
    } finally {
      _active--;
      if (_waiting.isNotEmpty) _waiting.removeLast()();
    }
  }

  Future<Uint8List> _download(String url) async {
    final request = await _client.getUrl(Uri.parse(url));
    final response = await request.close().timeout(const Duration(seconds: 30));
    if (response.statusCode != HttpStatus.ok) {
      unawaited(response.drain<void>().catchError((_) {}));
      if (response.statusCode < 500) _missing[url] = DateTime.now();
      throw HttpException('HTTP ${response.statusCode}');
    }
    final out = BytesBuilder(copy: false);
    // Between two pieces, not for the whole file: slow is fine, stuck is not.
    await for (final piece in response.timeout(const Duration(seconds: 30))) {
      out.add(piece);
    }
    if (out.isEmpty) throw const HttpException('empty image');
    return out.takeBytes();
  }

  /// Bytes kept on the device (REG-05).
  Future<int> size() async {
    var total = 0;
    await for (final f in await _files()) {
      total += (await f.stat()).size;
    }
    return total;
  }

  Future<void> clear() async {
    _missing.clear();
    await for (final f in await _files()) {
      try {
        await f.delete();
      } on FileSystemException {
        // Being written: it is seen as recent anyway.
      }
    }
  }

  Future<Stream<File>> _files() async {
    final dir = await _dir;
    return dir == null ? const Stream.empty() : dir.list().where((f) => f is File).cast<File>();
  }

  /// Deletes the images unseen for longest once the limit is passed.
  Future<void> trim(Directory dir) async {
    final files = <(File, FileStat)>[];
    var total = 0;
    await for (final f in dir.list()) {
      if (f is! File) continue;
      final s = await f.stat();
      files.add((f, s));
      total += s.size;
    }
    if (total <= maxBytes) return;
    files.sort((a, b) => a.$2.modified.compareTo(b.$2.modified));
    for (final (f, s) in files) {
      if (total <= maxBytes * 0.8) break;
      try {
        await f.delete();
        total -= s.size;
      } on FileSystemException {
        // In use: next time.
      }
    }
  }
}

final _tmdb = RegExp(r'^(https?://image\.tmdb\.org/t/p/)([^/]+)(/.+)$');

/// The same picture at the size it is shown at. Most catalogs link posters of
/// The Movie Database, which serves every width; the others are left alone.
/// [light] trades sharpness for data.
String sizedImageUrl(String url, {required int pixels, bool light = false}) {
  final m = _tmdb.firstMatch(url);
  if (m == null) return url;
  final original = int.tryParse(RegExp(r'^w(\d+)').firstMatch(m[2]!)?[1] ?? '') ?? 100000;
  final wanted = pixels * (light ? 0.4 : 0.75);
  final width = const [92, 154, 185, 342, 500, 780, 1280].where((w) => w >= wanted).firstOrNull;
  if (width == null || width >= original) return url;
  return '${m[1]}w$width${m[3]}';
}
