import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'link_merge.dart';
import 'link_protocol.dart';
import 'link_store.dart';

/// Side that shows the QR code: the PC or the TV. Listens on the home network
/// only while a pairing is open or a device is linked.
class LinkHost {
  LinkHost({
    required this.deviceId,
    required this.deviceName,
    required this.linked,
    required this.onPaired,
    required this.onUnlinked,
    required this.readState,
    required this.applyChanges,
    this.port = linkPort,
  });

  final String deviceId;
  final String deviceName;
  final LinkedDevice? Function(String id) linked;
  final Future<void> Function(LinkedDevice device) onPaired;
  final Future<void> Function(LinkedDevice device) onUnlinked;
  final Future<LinkSnapshot> Function() readState;
  final Future<Map<String, int>> Function(LinkChanges changes) applyChanges;
  final int port;

  static const _maxBody = 32 * 1024 * 1024;

  HttpServer? _server;
  RawDatagramSocket? _beacon;
  ({String key, DateTime expiresAt})? _pairing;

  /// One pending exchange per device; its token works once, which makes a
  /// recorded request useless.
  final _tickets = <String, String>{};

  int? get boundPort => _server?.port;

  Future<void> start() async {
    if (_server != null) return;
    HttpServer server;
    try {
      server = await HttpServer.bind(InternetAddress.anyIPv4, port);
    } on SocketException {
      server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
    }
    if (_server != null) return server.close(force: true);
    _server = server;
    server.idleTimeout = const Duration(seconds: 15);
    server.listen((r) => unawaited(_handle(r)), onError: (_) {});
    try {
      _beacon = await RawDatagramSocket.bind(InternetAddress.anyIPv4, port);
      _beacon!.listen((e) {
        if (e == RawSocketEvent.read) _answerBeacon();
      }, onError: (_) {});
    } on SocketException {
      // Only used to find the device again when its address changes.
    }
  }

  Future<void> stop() async {
    _pairing = null;
    _beacon?.close();
    _beacon = null;
    final s = _server;
    _server = null;
    await s?.close(force: true);
  }

  /// Opens a single-use pairing session and returns what the QR code shows.
  Future<(PairingCode, DateTime)> openPairing() async {
    await start();
    final key = randomToken(32);
    final expiresAt = DateTime.now().add(pairingLifetime);
    final addresses = await _lanAddresses();
    if (addresses.isEmpty) throw const LinkFailure(LinkFailureKind.unreachable);
    _pairing = (key: key, expiresAt: expiresAt);
    return (PairingCode(addresses: addresses, port: _server!.port, key: key, name: deviceName), expiresAt);
  }

  void closePairing() => _pairing = null;

  /// Real network cards first; virtual ones (WSL, VirtualBox, VPN) last.
  static Future<List<String>> _lanAddresses() async {
    final virtual = RegExp('vethernet|virtual|vmware|wsl|docker|vpn|tun|tap', caseSensitive: false);
    final found = <(int, String)>[];
    for (final card in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
      for (final a in card.addresses) {
        if (a.isLoopback || !isLanAddress(a)) continue;
        final rank = (virtual.hasMatch(card.name) ? 10 : 0) +
            (a.address.startsWith('192.168.') ? 0 : (a.address.startsWith('169.254.') ? 5 : 1));
        found.add((rank, a.address));
      }
    }
    found.sort((a, b) => a.$1.compareTo(b.$1));
    // Self-assigned addresses only help when there is nothing else.
    final real = found.where((f) => !f.$2.startsWith('169.254.'));
    return [for (final f in (real.isEmpty ? found : real).take(4)) f.$2];
  }

  void _answerBeacon() {
    final d = _beacon?.receive();
    if (d == null || _server == null || !isLanAddress(d.address)) return;
    if (utf8.decode(d.data, allowMalformed: true) == 'OPLI?$deviceId') {
      _beacon!.send(utf8.encode('OPLI!$deviceId:${_server!.port}'), d.address, d.port);
    }
  }

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    try {
      if (!isLanAddress(request.connectionInfo!.remoteAddress)) {
        response.statusCode = HttpStatus.forbidden;
      } else if (request.method == 'GET' && request.uri.path == '/') {
        // Scanned with the phone's own camera app instead of OPLI Player.
        response.headers.contentType = ContentType.html;
        response.write(_landingPage);
      } else if (request.method == 'POST' && request.uri.path == '/pair') {
        response.add(await _pair(await _body(request)));
      } else if (request.method == 'POST' && request.uri.path == '/link') {
        response.add(await _link(request.uri.queryParameters['d'] ?? '', await _body(request)));
      } else {
        response.statusCode = HttpStatus.notFound;
      }
    } on LinkFailure catch (f) {
      response.statusCode = switch (f.kind) {
        LinkFailureKind.expired => HttpStatus.gone,
        LinkFailureKind.unlinked => HttpStatus.unauthorized,
        _ => HttpStatus.badRequest,
      };
    } catch (_) {
      response.statusCode = HttpStatus.internalServerError;
    } finally {
      try {
        await response.close();
      } catch (_) {}
    }
  }

  static Future<List<int>> _body(HttpRequest request) async {
    final out = BytesBuilder(copy: false);
    await for (final chunk in request.timeout(const Duration(seconds: 20))) {
      out.add(chunk);
      if (out.length > _maxBody) throw const LinkFailure(LinkFailureKind.invalid);
    }
    return out.takeBytes();
  }

  Future<List<int>> _pair(List<int> body) async {
    final session = _pairing;
    if (session == null || DateTime.now().isAfter(session.expiresAt)) {
      throw const LinkFailure(LinkFailureKind.expired);
    }
    final cipher = LinkCipher(session.key);
    final message = await cipher.open(body, 'pair');
    // Single use: a second phone reading the same code is refused.
    if (!identical(_pairing?.key, session.key)) throw const LinkFailure(LinkFailureKind.expired);
    _pairing = null;
    final key = message['key'] as String;
    if (decodeToken(key).length != 32) throw const LinkFailure(LinkFailureKind.invalid);
    await onPaired(LinkedDevice(id: message['id'] as String, name: message['name'] as String, key: key));
    return cipher.seal({'id': deviceId, 'name': deviceName}, 'paired');
  }

  Future<List<int>> _link(String id, List<int> body) async {
    final device = linked(id);
    if (device == null) throw const LinkFailure(LinkFailureKind.unlinked);
    final cipher = LinkCipher(device.key);
    final message = await cipher.open(body, 'request');
    final reply = 'reply:${message['nonce']}';
    if (message['op'] == 'state') {
      final ticket = randomToken(16);
      final state = await readState();
      _tickets[id] = ticket;
      return cipher.seal({'state': state.toJson(), 'ticket': ticket}, reply);
    }
    final ticket = _tickets.remove(id);
    if (ticket == null || ticket != message['ticket']) throw const LinkFailure(LinkFailureKind.invalid);
    switch (message['op']) {
      case 'apply':
        return cipher.seal({'ids': await applyChanges(LinkChanges.fromJson(message['changes'] as Json))}, reply);
      case 'unlink':
        await onUnlinked(device);
        return cipher.seal({}, reply);
    }
    throw const LinkFailure(LinkFailureKind.invalid);
  }
}

const _landingPage = '''
<!doctype html><html lang="fr"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>OPLI Player</title>
<style>body{background:#0f1218;color:#e3e5ec;font:18px/1.5 system-ui;max-width:28em;margin:15vh auto;padding:0 1.5em}</style>
</head><body><h1>OPLI Player</h1>
<p>Ouvrez OPLI Player sur ce téléphone, puis Réglages &gt; Appareils liés &gt; Scanner un QR code.</p>
<p lang="en">Open OPLI Player on this phone, then Settings &gt; Linked devices &gt; Scan a QR code.</p>
</body></html>''';
