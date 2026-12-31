import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:path/path.dart' as p;

import '../catalog/content_service.dart';
import '../db/database.dart';
import '../errors.dart';
import '../kinds.dart';

/// Stored by index in the database: only append.
enum DownloadStatus { queued, running, paused, done, failed }

enum DownloadError { network, accessDenied, tooManyConnections, noSpace, notAFile, missing }

/// Where the download under way stands.
class DownloadProgress {
  const DownloadProgress({required this.id, required this.title, required this.received, this.total});

  final int id;
  final String title;
  final int received;
  final int? total;

  double? get fraction => total == null || total! <= 0 ? null : (received / total!).clamp(0.0, 1.0);
}

class _Failure implements Exception {
  const _Failure(this.error);
  final DownloadError error;
}

/// The download was stopped on purpose.
class _Stopped implements Exception {
  const _Stopped();
}

/// Downloads films and episodes one after the other, and gives them back to
/// the player (TEL-01..03).
class DownloadService {
  DownloadService(
    this.db,
    this.content, {
    required this.directory,
    this.freeSpace,
    this.onActivity,
    HttpClient Function()? client,
    this.retryDelays = const [2, 5, 10, 20, 30],
  }) : _newClient = client ?? HttpClient.new;

  final AppDatabase db;
  final ContentService content;
  final Future<Directory> Function() directory;

  /// Bytes left on the disk that holds a folder, when known.
  final Future<int?> Function(String path)? freeSpace;

  /// Told about the download under way, then null once nothing is left to do.
  /// Android needs it to let the app work in the background.
  final void Function(DownloadProgress?)? onActivity;
  final HttpClient Function() _newClient;

  /// Seconds between two attempts after a cut.
  final List<int> retryDelays;

  /// Always left free, for the system and the other apps.
  static const reserve = 200 * 1024 * 1024;

  final _progress = StreamController<DownloadProgress?>.broadcast();
  DownloadProgress? _current;
  DownloadProgress? get current => _current;
  Stream<DownloadProgress?> get progress => _progress.stream;

  late final Future<Directory> _dir = () async {
    final d = await directory();
    return d.create(recursive: true);
  }();

  Future<void>? _loop;
  bool _again = false;
  int? _runningId;
  HttpClient? _client;
  Completer<void>? _stop;
  int _playing = 0;
  bool _disposed = false;

  // ---- queue --------------------------------------------------------------------------

  Future<void> addMovie(AccountRow account, MovieRow m) => _add(DownloadsCompanion.insert(
        accountId: account.id,
        kind: ContentKind.movie.index,
        stableKey: m.externalId,
        title: m.title,
        image: Value(m.poster),
        categoryId: m.categoryId,
        extension: Value(m.extension),
        fileName: '',
      ));

  Future<void> addEpisode(AccountRow account, SeriesRow s, EpisodeItem e) => _add(DownloadsCompanion.insert(
        accountId: account.id,
        kind: ContentKind.episode.index,
        stableKey: e.key,
        title: e.title,
        image: Value(e.image ?? s.poster),
        categoryId: s.categoryId,
        seriesKey: Value(s.externalId),
        seriesTitle: Value(s.title),
        season: Value(e.season),
        episode: Value(e.number),
        extension: Value(e.extension),
        fileName: '',
      ));

  Future<void> _add(DownloadsCompanion row) async {
    final kind = ContentKind.values[row.kind.value];
    if (await db.downloadOf(row.accountId.value, kind, row.stableKey.value) != null) return;
    final id = await db.into(db.downloads).insert(row);
    // Never named after the content: a title can hold anything.
    final ext = RegExp(r'^[a-zA-Z0-9]{1,5}$').hasMatch(row.extension.value ?? '') ? row.extension.value! : 'mp4';
    await db.updateDownload(id, DownloadsCompanion(fileName: Value('$id.$ext')));
    _pump();
  }

  /// Takes up again what the last session left.
  Future<void> start() async {
    for (final d in await db.allDownloads()) {
      if (d.status == DownloadStatus.running.index) await _setStatus(d.id, DownloadStatus.queued);
      // The user may have emptied the folder.
      if (d.status == DownloadStatus.done.index && !await File(await _path(d)).exists()) {
        await db.updateDownload(d.id, const DownloadsCompanion(receivedBytes: Value(0)));
        await _setStatus(d.id, DownloadStatus.failed, error: DownloadError.missing);
      }
    }
    await _removeStrays();
    _pump();
  }

  Future<void> pause(int id) async {
    await _setStatus(id, DownloadStatus.paused);
    if (_runningId == id) await _interrupt();
  }

  Future<void> resume(int id) async {
    await _setStatus(id, DownloadStatus.queued);
    _pump();
  }

  /// Cancels a download or deletes a finished one, file included.
  Future<void> remove(DownloadRow d) async {
    await (db.delete(db.downloads)..where((t) => t.id.equals(d.id))).go();
    if (_runningId == d.id) await _interrupt();
    await _deleteFiles(d);
  }

  /// Deletes files that no longer belong to anything, such as those of a
  /// deleted account.
  Future<void> _removeStrays() async {
    final known = {for (final d in await db.allDownloads()) ...[d.fileName, '${d.fileName}.part']};
    try {
      await for (final f in (await _dir).list()) {
        if (f is File && !known.contains(p.basename(f.path))) await f.delete();
      }
    } on FileSystemException catch (e) {
      debugPrint('Stray downloads: ${e.osError?.errorCode}');
    }
  }

  /// To call after an account is deleted, once its rows are gone.
  Future<void> accountDeleted() async {
    if (_runningId != null && (await db.allDownloads()).every((d) => d.id != _runningId)) await _interrupt();
    await _removeStrays();
  }

  Future<void> _deleteFiles(DownloadRow d) async {
    final path = await _path(d);
    for (final f in [File(path), File('$path.part')]) {
      try {
        if (await f.exists()) await f.delete();
      } on FileSystemException {
        // Being played on Windows: removed at the next start.
      }
    }
  }

  Future<String> _path(DownloadRow d) async => p.join((await _dir).path, d.fileName);

  /// The file of a finished download, to play it without the network (TEL-03).
  Future<String?> localFile(int accountId, ContentKind kind, String key) async {
    final d = await db.downloadOf(accountId, kind, key);
    if (d == null || d.status != DownloadStatus.done.index) return null;
    final path = await _path(d);
    return await File(path).exists() ? path : null;
  }

  Future<int?> spaceLeft() async => freeSpace?.call((await _dir).path);

  // ---- sharing the connection with the player -----------------------------------------

  /// A stream opened or closed. Accounts limit their connections: the video
  /// goes first, the download waits.
  Future<void> setPlaying(bool playing) async {
    _playing += playing ? 1 : -1;
    if (_playing < 0) _playing = 0;
    final id = _runningId;
    if (playing && id != null) {
      final d = await (db.select(db.downloads)..where((t) => t.id.equals(id))).getSingleOrNull();
      if (d == null || _runningId != id || await _mayRun(d)) return;
      await _setStatus(id, DownloadStatus.queued);
      await _interrupt();
    } else if (!playing) {
      _pump();
    }
  }

  /// Waiting for the video to end rather than for its turn.
  bool get heldByPlayer => _playing > 0;

  Future<bool> _mayRun(DownloadRow d) async {
    if (_playing == 0) return true;
    final max = (await db.accountById(d.accountId))?.maxConnections;
    return max != null && _playing + 1 <= max;
  }

  // ---- work ------------------------------------------------------------------------------

  void _pump() {
    if (_disposed) return;
    _again = true;
    _loop ??= _work().whenComplete(() {
      _loop = null;
      if (_again) _pump();
    });
  }

  Future<void> _work() async {
    while (_again && !_disposed) {
      _again = false;
      while (!_disposed) {
        DownloadRow? next;
        for (final d in await db.allDownloads()) {
          if (d.status == DownloadStatus.queued.index && await _mayRun(d)) {
            next = d;
            break;
          }
        }
        if (next == null) break;
        await _run(next);
      }
    }
    _show(null);
  }

  void _show(DownloadProgress? value) {
    _current = value;
    if (_disposed) return;
    _progress.add(value);
    onActivity?.call(value);
  }

  Future<void> _setStatus(int id, DownloadStatus status, {DownloadError? error}) =>
      db.updateDownload(id, DownloadsCompanion(status: Value(status.index), error: Value(error?.name)));

  /// Stops the download under way and waits until its connection is closed.
  Future<void> _interrupt() async {
    final stop = _stop;
    if (stop == null) return;
    if (!stop.isCompleted) stop.complete();
    _client?.close(force: true);
    while (identical(_stop, stop)) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }

  Future<void> _run(DownloadRow d) async {
    final stop = _stop = Completer<void>();
    _runningId = d.id;
    try {
      await _setStatus(d.id, DownloadStatus.running);
      _show(DownloadProgress(id: d.id, title: _title(d), received: d.receivedBytes, total: d.totalBytes));
      var attempt = 0;
      while (true) {
        final before = await _partLength(d);
        try {
          await _fetch(d, stop);
          await _setStatus(d.id, DownloadStatus.done);
          return;
        } on _Stopped {
          return; // whoever stopped it wrote the new status
        } on _Failure catch (f) {
          if (stop.isCompleted) return;
          await _setStatus(d.id, DownloadStatus.failed, error: f.error);
          return;
        } on FileSystemException catch (e) {
          if (stop.isCompleted) return;
          // 28: Linux and Android; 39 and 112: Windows.
          final full = const {28, 39, 112}.contains(e.osError?.errorCode);
          debugPrint('Download file error: ${e.osError?.errorCode}');
          await _setStatus(d.id, DownloadStatus.failed, error: full ? DownloadError.noSpace : DownloadError.missing);
          return;
        } catch (e) {
          if (stop.isCompleted) return;
          debugPrint('Download cut: ${describeError(e)}');
          // As long as it moves forward, a poor network is not a failure.
          if (await _partLength(d) > before) attempt = 0;
          if (attempt >= retryDelays.length) {
            await _setStatus(d.id, DownloadStatus.failed, error: DownloadError.network);
            return;
          }
          await Future.any([Future<void>.delayed(Duration(seconds: retryDelays[attempt++])), stop.future]);
          if (stop.isCompleted) return;
        }
      }
    } finally {
      _runningId = null;
      if (identical(_stop, stop)) _stop = null;
    }
  }

  static String _title(DownloadRow d) =>
      d.seriesTitle == null ? d.title : '${d.seriesTitle} · S${d.season}E${d.episode}';

  Future<int> _partLength(DownloadRow d) async {
    final f = File('${await _path(d)}.part');
    return await f.exists() ? await f.length() : 0;
  }

  Future<void> _fetch(DownloadRow d, Completer<void> stop) async {
    final account = await db.accountById(d.accountId);
    if (account == null) throw const _Failure(DownloadError.missing);
    final stream = await content.downloadStream(account, d);
    if (stream == null) throw const _Failure(DownloadError.missing);
    if (stop.isCompleted) throw const _Stopped();

    final path = await _path(d);
    final part = File('$path.part');
    var received = await _partLength(d);

    final client = _client = _newClient()
      ..connectionTimeout = const Duration(seconds: 20)
      ..autoUncompress = false;
    RandomAccessFile? out;
    try {
      final request = await client.getUrl(Uri.parse(stream.url));
      stream.headers.forEach(request.headers.set);
      if (received > 0) request.headers.set(HttpHeaders.rangeHeader, 'bytes=$received-');
      final response = await request.close().timeout(const Duration(seconds: 30));
      if (stop.isCompleted) throw const _Stopped();

      int? total;
      switch (response.statusCode) {
        case HttpStatus.partialContent:
          final m = RegExp(r'bytes (\d+)-\d+/(\d+|\*)').firstMatch(response.headers.value('content-range') ?? '');
          if (m == null || int.parse(m.group(1)!) != received) {
            // The answer does not follow what is already there.
            await part.delete();
            throw const HttpException('unexpected range');
          }
          total = int.tryParse(m.group(2)!);
        case HttpStatus.ok:
          received = 0; // no resuming on this server
          total = response.contentLength > 0 ? response.contentLength : null;
        case HttpStatus.requestedRangeNotSatisfiable:
          if (d.totalBytes != null && received == d.totalBytes) {
            await part.rename(path);
            return;
          }
          await part.delete();
          throw const HttpException('range refused');
        case HttpStatus.unauthorized || HttpStatus.forbidden:
          throw const _Failure(DownloadError.accessDenied);
        case HttpStatus.notFound || HttpStatus.gone:
          throw const _Failure(DownloadError.missing);
        case 429 || 458 || 509:
          throw const _Failure(DownloadError.tooManyConnections);
        default:
          throw HttpException('HTTP ${response.statusCode}');
      }
      // A web page or a playlist instead of a video.
      final type = response.headers.contentType?.mimeType ?? '';
      if (type.startsWith('text/') || type.contains('mpegurl') || type == 'application/json') {
        throw const _Failure(DownloadError.notAFile);
      }
      if (total != null) {
        final free = await spaceLeft();
        if (free != null && total - received > free - reserve) throw const _Failure(DownloadError.noSpace);
      }
      await db.updateDownload(d.id, DownloadsCompanion(totalBytes: Value(total), receivedBytes: Value(received)));

      out = await part.open(mode: received == 0 ? FileMode.write : FileMode.append);
      final shown = Stopwatch()..start();
      final saved = Stopwatch()..start();
      await for (final chunk in response.timeout(const Duration(seconds: 30))) {
        if (stop.isCompleted) throw const _Stopped();
        await out.writeFrom(chunk);
        received += chunk.length;
        if (shown.elapsedMilliseconds >= 700) {
          shown.reset();
          _show(DownloadProgress(id: d.id, title: _title(d), received: received, total: total));
        }
        if (saved.elapsedMilliseconds >= 5000) {
          saved.reset();
          await db.updateDownload(d.id, DownloadsCompanion(receivedBytes: Value(received)));
        }
      }
      if (stop.isCompleted) throw const _Stopped();
      if (total != null && received < total) throw const HttpException('cut before the end');
      if (received == 0) throw const _Failure(DownloadError.notAFile);
      await out.close();
      out = null;
      await part.rename(path);
      await db.updateDownload(d.id, DownloadsCompanion(receivedBytes: Value(received), totalBytes: Value(received)));
    } finally {
      try {
        await out?.close();
      } on FileSystemException {
        // Already reported by the write that failed.
      }
      client.close(force: true);
      _client = null;
      if (await part.exists()) {
        await db.updateDownload(d.id, DownloadsCompanion(receivedBytes: Value(await part.length())));
      }
    }
  }

  Future<void> dispose() async {
    _disposed = true;
    await _interrupt();
    await _loop;
    await _progress.close();
  }
}
