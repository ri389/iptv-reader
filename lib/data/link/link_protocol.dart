import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// Port the PC or the TV listens on. Another one is used when it is taken.
const linkPort = 47810;

/// How long a pairing QR code stays valid (SEC-06).
const pairingLifetime = Duration(minutes: 5);

/// Why linking or syncing with a device failed.
enum LinkFailureKind { unreachable, expired, unlinked, invalid }

class LinkFailure implements Exception {
  const LinkFailure(this.kind);

  final LinkFailureKind kind;

  @override
  String toString() => 'LinkFailure($kind)';
}

String randomToken(int bytes) {
  final r = Random.secure();
  return base64Url.encode(List<int>.generate(bytes, (_) => r.nextInt(256))).replaceAll('=', '');
}

Uint8List decodeToken(String token) => base64Url.decode(base64Url.normalize(token));

/// True for addresses that only exist on a home network (SEC-06).
bool isLanAddress(InternetAddress address) {
  if (address.isLoopback) return true;
  if (address.type != InternetAddressType.IPv4) return false;
  final b = address.rawAddress;
  return b[0] == 10 ||
      (b[0] == 172 && b[1] >= 16 && b[1] < 32) ||
      (b[0] == 192 && b[1] == 168) ||
      (b[0] == 169 && b[1] == 254);
}

/// What the QR code carries. The key sits in the URL fragment, which no
/// browser ever sends over the network.
class PairingCode {
  const PairingCode({required this.addresses, required this.port, required this.key, required this.name});

  final List<String> addresses;
  final int port;
  final String key;
  final String name;

  String encode() => Uri(
        scheme: 'http',
        host: addresses.first,
        port: port,
        path: '/',
        fragment: Uri(queryParameters: {'opli': '1', 'k': key, 'n': name, 'a': addresses.join(',')}).query,
      ).toString();

  /// Null when [text] is not one of our codes, or points outside the LAN.
  static PairingCode? parse(String text) {
    try {
      final uri = Uri.parse(text.trim());
      if (!uri.isScheme('http') || !uri.hasFragment) return null;
      final q = Uri.splitQueryString(uri.fragment);
      if (q['opli'] != '1' || decodeToken(q['k']!).length != 32) return null;
      final addresses = q['a']!.split(',');
      for (final a in addresses) {
        final ip = InternetAddress.tryParse(a);
        if (ip == null || !isLanAddress(ip)) return null;
      }
      return PairingCode(addresses: addresses, port: uri.port, key: q['k']!, name: q['n'] ?? '');
    } catch (_) {
      return null;
    }
  }
}

/// Encrypts and authenticates messages (AES-256-GCM). [context] ties a message
/// to its role, so an answer cannot be passed off as a request or replayed for
/// another one.
class LinkCipher {
  LinkCipher(String key) : _key = SecretKey(decodeToken(key));

  static final _algorithm = AesGcm.with256bits();
  final SecretKey _key;

  Future<Uint8List> seal(Map<String, dynamic> message, String context) async {
    final box = await _algorithm.encrypt(
      utf8.encode(jsonEncode(message)),
      secretKey: _key,
      aad: utf8.encode(context),
    );
    return box.concatenation();
  }

  /// Throws when the message was not sealed with this key and context.
  Future<Map<String, dynamic>> open(List<int> bytes, String context) async {
    try {
      final box = SecretBox.fromConcatenation(bytes, nonceLength: 12, macLength: 16);
      final clear = await _algorithm.decrypt(box, secretKey: _key, aad: utf8.encode(context));
      return jsonDecode(utf8.decode(clear)) as Map<String, dynamic>;
    } catch (_) {
      throw const LinkFailure(LinkFailureKind.invalid);
    }
  }
}
