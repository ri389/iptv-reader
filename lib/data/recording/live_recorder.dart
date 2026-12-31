import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import '../catalog/content_service.dart';

enum RecordingError { unsupported, network, disk }

class RecordingFailure implements Exception {
  const RecordingFailure(this.error);
  final RecordingError error;

  @override
  String toString() => 'RecordingFailure(${error.name})';
}

/// Records a live channel (ENR-01). The channel is received once: written to
/// [file] and handed to the player through a private local address, so that
/// recording takes no second connection of the account.
class LiveRecorder {
  LiveRecorder({required this.stream, required this.file, this.onEnded, HttpClient? client})
      : _client = client ?? (HttpClient()..connectionTimeout = const Duration(seconds: 15));

  final PlayableStream stream;
  final File file;

  /// The recording ended by itself: the channel stopped, or the disk is full.
  final void Function(RecordingError)? onEnded;
  final HttpClient _client;

  static const _retryDelays = [1, 2, 4, 8, 10];

  /// Sent first to a player that connects, so that the picture comes at once.
  static const _backlogSize = 2 * 1024 * 1024;

  /// What a paused player may leave waiting before it is let go.
  static const _maxPending = 48 * 1024 * 1024;

  HttpServer? _server;
  final _path = '/${base64Url.encode(List.generate(18, (_) => Random.secure().nextInt(256)))}.ts';
  final _players = <_Player>{};
  final _backlog = <List<int>>[];
  int _backlogBytes = 0;
  RandomAccessFile? _out;
  final _ready = Completer<void>();
  final startedAt = DateTime.now();
  int bytes = 0;
  bool _stopped = false;
  Future<void>? _receiving;

  /// Address for the player, once [start] is done.
  String get url => 'http://127.0.0.1:${_server!.port}$_path';

  /// Completes with the first pictures; throws a [RecordingFailure] when the
  /// channel cannot be recorded.
  Future<void> start() async {
    try {
      await file.parent.create(recursive: true);
      _out = await file.open(mode: FileMode.write);
      _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    } on FileSystemException {
      await stop();
      throw const RecordingFailure(RecordingError.disk);
    }
    _server!.listen(_onRequest, onError: (_) {});
    _receiving = _receive();
    try {
      await _ready.future;
    } catch (_) {
      await stop();
      rethrow;
    }
  }

  Future<void> stop() async {
    if (_stopped) return;
    _stopped = true;
    _client.close(force: true);
    for (final p in _players.toList()) {
      p.close();
    }
    await _server?.close(force: true);
    await _receiving?.catchError((_) {});
    try {
      await _out?.close();
      // Nothing worth keeping.
      if (bytes == 0 && await file.exists()) await file.delete();
    } on FileSystemException {
      // The disk refused the last write; what was written stays.
    }
  }

  // ---- players ---------------------------------------------------------------------------

  void _onRequest(HttpRequest request) {
    if (request.uri.path != _path || _stopped) {
      request.response.statusCode = HttpStatus.notFound;
      unawaited(request.response.close().catchError((_) => null));
      return;
    }
    request.response
      ..headers.contentType = ContentType('video', 'mp2t')
      ..bufferOutput = false;
    final player = _Player();
    _backlog.forEach(player.add);
    _players.add(player);
    unawaited(request.response
        .addStream(player.stream)
        .then((_) => request.response.close())
        .catchError((_) => null)
        .whenComplete(() {
      _players.remove(player);
      player.close();
    }));
  }

  Future<void> _write(List<int> data) async {
    if (_stopped || data.isEmpty) return;
    try {
      await _out!.writeFrom(data);
    } on FileSystemException {
      throw const RecordingFailure(RecordingError.disk);
    }
    bytes += data.length;
    _backlog.add(data);
    _backlogBytes += data.length;
    while (_backlogBytes > _backlogSize && _backlog.length > 1) {
      _backlogBytes -= _backlog.removeAt(0).length;
    }
    for (final p in _players.toList()) {
      p.add(data);
      // It comes back by itself once playing again.
      if (p.pending > _maxPending) p.close();
    }
    if (!_ready.isCompleted) _ready.complete();
  }

  // ---- source ----------------------------------------------------------------------------

  Future<void> _receive() async {
    var attempt = 0;
    while (!_stopped) {
      final before = bytes;
      try {
        await _receiveOnce();
      } on RecordingFailure catch (f) {
        return _end(f.error);
      } catch (_) {
        // A cut: tried again below.
      }
      if (_stopped) return;
      if (bytes > before) attempt = 0;
      if (attempt >= _retryDelays.length) return _end(RecordingError.network);
      await Future<void>.delayed(Duration(seconds: _retryDelays[attempt++]));
    }
  }

  void _end(RecordingError e) {
    if (_stopped) return;
    if (!_ready.isCompleted) {
      _ready.completeError(RecordingFailure(e));
    } else {
      onEnded?.call(e);
    }
  }

  Future<HttpClientResponse> _get(Uri uri) async {
    final request = await _client.getUrl(uri);
    stream.headers.forEach(request.headers.set);
    final response = await request.close().timeout(const Duration(seconds: 20));
    if (response.statusCode != HttpStatus.ok) {
      unawaited(response.drain<void>().catchError((_) {}));
      throw HttpException('HTTP ${response.statusCode}');
    }
    return response;
  }

  Future<void> _receiveOnce() async {
    final uri = Uri.parse(stream.url);
    final response = await _get(uri);
    final head = BytesBuilder();
    var known = false;
    await for (final chunk in response.timeout(const Duration(seconds: 20))) {
      if (_stopped) return;
      if (known) {
        await _write(chunk);
        continue;
      }
      head.add(chunk);
      if (head.length < 1024) continue;
      if (_isPlaylist(head.toBytes())) break;
      if (!looksLikeTransportStream(head.toBytes())) throw const RecordingFailure(RecordingError.unsupported);
      known = true;
      await _write(head.takeBytes());
    }
    if (known) return;
    if (!_isPlaylist(head.toBytes())) {
      if (head.isEmpty) return;
      throw const RecordingFailure(RecordingError.unsupported);
    }
    var base = uri;
    if (response.redirects.isNotEmpty) base = uri.resolveUri(response.redirects.last.location);
    await _receiveSegments(base);
  }

  static bool _isPlaylist(List<int> b) => latin1.decode(b.take(64).toList()).trimLeft().contains('#EXTM3U');

  /// HLS: the segments of the playlist, put end to end.
  Future<void> _receiveSegments(Uri playlist) async {
    var uri = playlist;
    int? last;
    while (!_stopped) {
      final text = await (await _get(uri)).transform(utf8.decoder).join().timeout(const Duration(seconds: 20));
      final list = HlsPlaylist.parse(text, uri);
      if (list.best != null) {
        uri = list.best!;
        continue;
      }
      if (list.unsupported) throw const RecordingFailure(RecordingError.unsupported);
      // The first time, starts close to the live edge.
      final from = last ?? max(list.sequence, list.sequence + list.segments.length - 3) - 1;
      // The numbering went back: the channel was restarted.
      final restarted = last != null && list.sequence + list.segments.length <= last - 20;
      for (final (i, s) in list.segments.indexed) {
        final n = list.sequence + i;
        if (!restarted && n <= from) continue;
        final data = BytesBuilder(copy: false);
        await for (final chunk in (await _get(s)).timeout(const Duration(seconds: 20))) {
          data.add(chunk);
        }
        if (_stopped) return;
        final segment = data.takeBytes();
        if (bytes == 0 && !looksLikeTransportStream(segment)) {
          throw const RecordingFailure(RecordingError.unsupported);
        }
        await _write(segment);
        last = n;
      }
      last ??= from;
      if (list.ended) throw const RecordingFailure(RecordingError.network);
      await Future<void>.delayed(Duration(milliseconds: (list.target * 500).clamp(1000, 6000)));
    }
  }
}

/// MPEG-TS: a 0x47 byte every 188 bytes, once the start of a packet is found.
bool looksLikeTransportStream(List<int> b) {
  for (var i = 0; i < 188 && i + 376 < b.length; i++) {
    if (b[i] == 0x47 && b[i + 188] == 0x47 && b[i + 376] == 0x47) return true;
  }
  return false;
}

/// The little of an HLS playlist that a recording needs.
class HlsPlaylist {
  const HlsPlaylist._(this.segments, this.sequence, this.target, this.best, this.unsupported, this.ended);

  factory HlsPlaylist.parse(String text, Uri base) {
    final segments = <Uri>[];
    var sequence = 0;
    var target = 6;
    var unsupported = false;
    var ended = false;
    Uri? best;
    var bestRate = -1;
    int? rate;
    for (final raw in const LineSplitter().convert(text)) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      if (line.startsWith('#EXT-X-STREAM-INF')) {
        rate = int.tryParse(RegExp(r'[:,]BANDWIDTH=(\d+)').firstMatch(line)?.group(1) ?? '') ?? 0;
      } else if (line.startsWith('#EXT-X-MEDIA-SEQUENCE:')) {
        sequence = int.tryParse(line.split(':').last.trim()) ?? 0;
      } else if (line.startsWith('#EXT-X-TARGETDURATION:')) {
        target = int.tryParse(line.split(':').last.trim()) ?? 6;
      } else if (line.startsWith('#EXT-X-KEY')) {
        // Protected or encrypted: never worked around (section 2).
        if (!line.contains('METHOD=NONE')) unsupported = true;
      } else if (line.startsWith('#EXT-X-MAP') || line.startsWith('#EXT-X-BYTERANGE')) {
        unsupported = true;
      } else if (line.startsWith('#EXT-X-ENDLIST')) {
        ended = true;
      } else if (!line.startsWith('#')) {
        if (rate != null) {
          if (rate > bestRate) {
            bestRate = rate;
            best = base.resolve(line);
          }
          rate = null;
        } else {
          segments.add(base.resolve(line));
        }
      }
    }
    return HlsPlaylist._(segments, sequence, target, best, unsupported, ended);
  }

  final List<Uri> segments;
  final int sequence;
  final int target;

  /// Master playlist: its best quality.
  final Uri? best;
  final bool unsupported;
  final bool ended;
}

class _Player {
  final _controller = StreamController<List<int>>();
  int pending = 0;

  Stream<List<int>> get stream => _controller.stream.map((c) {
        pending -= c.length;
        return c;
      });

  void add(List<int> data) {
    if (_controller.isClosed) return;
    pending += data.length;
    _controller.add(data);
  }

  void close() {
    if (!_controller.isClosed) unawaited(_controller.close());
  }
}

/// "TF1 HD 2026-12-31 20h55.ts", without what file systems refuse.
String recordingFileName(String channel, DateTime at) {
  String two(int v) => v.toString().padLeft(2, '0');
  final name = channel.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  final short = name.length > 80 ? name.substring(0, 80).trim() : name;
  return '${short.isEmpty ? 'IPTV' : short} '
      '${at.year}-${two(at.month)}-${two(at.day)} ${two(at.hour)}h${two(at.minute)}.${two(at.second)}.ts';
}
