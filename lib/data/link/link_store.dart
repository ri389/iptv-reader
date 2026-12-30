import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// A device linked to this one.
class LinkedDevice {
  const LinkedDevice({
    required this.id,
    required this.name,
    required this.key,
    this.addresses = const [],
    this.port = 0,
  });

  final String id;
  final String name;

  /// Secret shared by the two devices only.
  final String key;

  /// Last known addresses; only the phone needs them.
  final List<String> addresses;
  final int port;

  LinkedDevice at(String address, int port) => LinkedDevice(
        id: id,
        name: name,
        key: key,
        addresses: [address, ...addresses.where((a) => a != address)].take(5).toList(),
        port: port,
      );

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'key': key, 'addresses': addresses, 'port': port};

  factory LinkedDevice.fromJson(Map<String, dynamic> j) => LinkedDevice(
        id: j['id'] as String,
        name: j['name'] as String,
        key: j['key'] as String,
        addresses: (j['addresses'] as List).cast<String>(),
        port: j['port'] as int,
      );
}

/// Link keys open the accounts, so they live in the system keystore (SEC-01).
abstract class LinkStore {
  Future<List<LinkedDevice>> read();
  Future<void> write(List<LinkedDevice> devices);
}

class SecureLinkStore implements LinkStore {
  static const _key = 'linkedDevices';
  final _storage = const FlutterSecureStorage();

  @override
  Future<List<LinkedDevice>> read() async {
    final raw = await _storage.read(key: _key);
    if (raw == null) return [];
    return [for (final d in jsonDecode(raw) as List) LinkedDevice.fromJson(d as Map<String, dynamic>)];
  }

  @override
  Future<void> write(List<LinkedDevice> devices) => devices.isEmpty
      ? _storage.delete(key: _key)
      : _storage.write(key: _key, value: jsonEncode([for (final d in devices) d.toJson()]));
}

/// In-memory store for tests.
class MemoryLinkStore implements LinkStore {
  List<LinkedDevice> devices = [];

  @override
  Future<List<LinkedDevice>> read() async => [...devices];

  @override
  Future<void> write(List<LinkedDevice> value) async => devices = [...value];
}
