import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'link_merge.dart';
import 'link_protocol.dart';
import 'link_store.dart';

/// Side that scans the QR code: the phone. It always starts the exchange.
class LinkClient {
  LinkClient({required this.deviceId, required this.deviceName, this.discoveryPort = linkPort});

  final String deviceId;
  final String deviceName;
  final int discoveryPort;

  static const _connectTimeout = Duration(seconds: 3);

  Future<LinkedDevice> pair(PairingCode code) async {
    final key = randomToken(32);
    final cipher = LinkCipher(code.key);
    final body = await cipher.seal({'id': deviceId, 'name': deviceName, 'key': key}, 'pair');
    LinkFailure failure = const LinkFailure(LinkFailureKind.unreachable);
    for (final address in await _answering(code.addresses, code.port)) {
      final List<int> bytes;
      try {
        bytes = await _post(address, code.port, '/pair', body);
      } on LinkFailure catch (f) {
        // Another machine may answer on that address: try the next ones.
        if (f.kind != LinkFailureKind.unreachable || failure.kind == LinkFailureKind.unreachable) failure = f;
        continue;
      }
      final reply = await cipher.open(bytes, 'paired');
      return LinkedDevice(
        id: reply['id'] as String,
        name: reply['name'] as String,
        key: key,
        addresses: [address, ...code.addresses.where((a) => a != address)],
        port: code.port,
      );
    }
    throw failure;
  }

  /// Finds where [device] answers now, then opens an exchange with it.
  Future<LinkExchange> open(LinkedDevice device) async {
    LinkFailure failure = const LinkFailure(LinkFailureKind.unreachable);
    Future<LinkExchange?> attempt(String address, int port) async {
      try {
        final reply = await _ask(device, address, port, {'op': 'state'});
        return LinkExchange._(
          this,
          device.at(address, port),
          LinkSnapshot.fromJson(reply['state'] as Json),
          reply['ticket'] as String,
        );
      } on LinkFailure catch (f) {
        if (f.kind != LinkFailureKind.unreachable) failure = f;
        return null;
      }
    }

    for (final address in await _answering(device.addresses, device.port)) {
      final found = await attempt(address, device.port);
      if (found != null) return found;
    }
    // The router may have given it another address.
    final moved = await _discover(device.id);
    if (moved != null) {
      final found = await attempt(moved.$1, moved.$2);
      if (found != null) return found;
    }
    throw failure;
  }

  /// A PC often has virtual network cards the phone cannot reach. All its
  /// addresses are tried at once; the first to answer comes first, the ones
  /// that failed before it are dropped.
  static Future<List<String>> _answering(List<String> addresses, int port) async {
    final failed = <String>{};
    final first = Completer<String?>();
    for (final a in addresses) {
      unawaited(Socket.connect(a, port, timeout: _connectTimeout).then((s) {
        s.destroy();
        if (!first.isCompleted) first.complete(a);
      }, onError: (_) {
        failed.add(a);
        if (failed.length == addresses.length && !first.isCompleted) first.complete(null);
      }));
    }
    if (addresses.isEmpty) return const [];
    final best = await first.future;
    if (best == null) return const [];
    return [best, ...addresses.where((a) => a != best && !failed.contains(a))];
  }

  Future<Json> _ask(LinkedDevice device, String address, int port, Json message) async {
    final cipher = LinkCipher(device.key);
    final nonce = randomToken(16);
    final body = await cipher.seal({...message, 'nonce': nonce}, 'request');
    return cipher.open(await _post(address, port, '/link?d=$deviceId', body), 'reply:$nonce');
  }

  Future<List<int>> _post(String address, int port, String path, List<int> body) async {
    final http = HttpClient()
      ..connectionTimeout = _connectTimeout
      // A system proxy cannot reach the home network.
      ..findProxy = (_) => 'DIRECT';
    try {
      final request = await http.postUrl(Uri.parse('http://$address:$port$path'));
      request.add(body);
      final response = await request.close().timeout(const Duration(seconds: 30));
      switch (response.statusCode) {
        case HttpStatus.ok:
          final out = BytesBuilder(copy: false);
          await response.timeout(const Duration(seconds: 20)).forEach(out.add);
          return out.takeBytes();
        case HttpStatus.gone:
          throw const LinkFailure(LinkFailureKind.expired);
        case HttpStatus.unauthorized:
          throw const LinkFailure(LinkFailureKind.unlinked);
        default:
          throw const LinkFailure(LinkFailureKind.invalid);
      }
    } on IOException {
      throw const LinkFailure(LinkFailureKind.unreachable);
    } on TimeoutException {
      throw const LinkFailure(LinkFailureKind.unreachable);
    } finally {
      http.close(force: true);
    }
  }

  Future<(String, int)?> _discover(String id) async {
    RawDatagramSocket? socket;
    try {
      final s = socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      s.broadcastEnabled = true;
      final found = Completer<(String, int)?>();
      s.listen((e) {
        if (e != RawSocketEvent.read) return;
        final d = s.receive();
        if (d == null || !isLanAddress(d.address)) return;
        final text = utf8.decode(d.data, allowMalformed: true);
        final port = text.startsWith('OPLI!$id:') ? int.tryParse(text.substring(id.length + 6)) : null;
        if (port != null && !found.isCompleted) found.complete((d.address.address, port));
      }, onError: (_) {});
      // The general broadcast only leaves through the main connection. When the
      // phone shares its own, the PC sits on another network: ask there too.
      final targets = {'255.255.255.255'};
      for (final card in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
        for (final a in card.addresses.where(isLanAddress)) {
          targets.add('${a.address.substring(0, a.address.lastIndexOf('.'))}.255');
        }
      }
      for (final t in targets) {
        try {
          s.send(utf8.encode('OPLI?$id'), InternetAddress(t), discoveryPort);
        } on SocketException {
          // This network does not take broadcasts; the others may.
        }
      }
      return await found.future.timeout(const Duration(milliseconds: 1500), onTimeout: () => null);
    } on SocketException {
      return null;
    } finally {
      socket?.close();
    }
  }
}

/// An exchange in progress: the other side's state is known, and one answer
/// can be sent back.
class LinkExchange {
  LinkExchange._(this._client, this.device, this.remote, this._ticket);

  final LinkClient _client;

  /// The device, with the address that worked first.
  final LinkedDevice device;
  final LinkSnapshot remote;
  final String _ticket;

  Future<Map<String, int>> apply(LinkChanges changes) async {
    final reply = await _send({'op': 'apply', 'changes': changes.toJson()});
    return (reply['ids'] as Json).cast<String, int>();
  }

  Future<void> unlink() => _send({'op': 'unlink'});

  Future<Json> _send(Json message) =>
      _client._ask(device, device.addresses.first, device.port, {...message, 'ticket': _ticket});
}
