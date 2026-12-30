import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../db/database.dart';
import '../errors.dart';
import 'link_client.dart';
import 'link_host.dart';
import 'link_merge.dart';
import 'link_protocol.dart';
import 'link_state.dart';
import 'link_store.dart';

/// Links the devices of one household over the home network, without any
/// server (CPT-10, REG-08). The PC and the TV wait; the phone, which goes
/// everywhere, connects to each of them and carries the changes around.
class LinkService {
  LinkService({
    required this.db,
    required this.store,
    required this.state,
    required this.isHost,
    required this.deviceName,
    this.port = linkPort,
  });

  final AppDatabase db;
  final LinkStore store;
  final LinkState state;

  /// True on the PC and the TV.
  final bool isHost;
  final Future<String> Function() deviceName;
  final int port;

  static const _deviceIdKey = 'link.deviceId';
  static String _baseKey(String id) => 'link.base.$id';
  static String lastSyncKey(String id) => 'link.last.$id';

  static const _interval = Duration(seconds: 30);
  static const _maxInterval = Duration(minutes: 5);
  static const _minGap = Duration(seconds: 12);

  final _devices = StreamController<List<LinkedDevice>>.broadcast();
  final _paired = StreamController<LinkedDevice>.broadcast();
  List<LinkedDevice> _links = [];
  Future<void>? _loading;
  LinkHost? _host;
  LinkClient? _client;
  Timer? _timer;
  StreamSubscription<void>? _changes;
  Future<void>? _running;
  DateTime _lastRun = DateTime.fromMillisecondsSinceEpoch(0);
  Duration _wait = _interval;
  bool _foreground = true;
  bool _disposed = false;

  /// Devices linked by a phone while the QR code was shown.
  Stream<LinkedDevice> get paired => _paired.stream;

  Stream<List<LinkedDevice>> watchDevices() async* {
    await _load();
    yield _links;
    yield* _devices.stream;
  }

  Future<void> _load() => _loading ??= () async {
        _links = await store.read();
        var id = await db.setting(_deviceIdKey);
        if (id == null) await db.setSetting(_deviceIdKey, id = randomToken(12));
        final name = await deviceName();
        if (isHost) {
          _host = LinkHost(
            deviceId: id,
            deviceName: name,
            port: port,
            linked: (id) => _links.where((d) => d.id == id).firstOrNull,
            onPaired: (d) async {
              await _save(d);
              _paired.add(d);
            },
            onUnlinked: _forget,
            readState: state.read,
            applyChanges: (c) async => state.apply(c),
          );
        } else {
          _client = LinkClient(deviceId: id, deviceName: name, discoveryPort: port);
        }
      }();

  /// Starts syncing in the background if a device is linked. Never throws.
  Future<void> start() async {
    try {
      await _load();
      if (_links.isNotEmpty && !_disposed) await _activate();
    } catch (e) {
      _loading = null;
      debugPrint('Device link not started: ${describeError(e)}');
    }
  }

  Future<void> _activate() async {
    if (isHost) return _host!.start();
    _changes ??= db
        .tableUpdates(TableUpdateQuery.onAllTables([db.favorites, db.watchProgress, db.categoryPrefs, db.profiles]))
        .listen((_) => _schedule(const Duration(seconds: 3)));
    unawaited(syncNow());
  }

  /// Syncing pauses while the app is in the background.
  set foreground(bool value) {
    if (_foreground == value) return;
    _foreground = value;
    _timer?.cancel();
    if (value && !isHost && _links.isNotEmpty) {
      _wait = _interval;
      unawaited(syncNow());
    }
  }

  void _schedule(Duration delay) {
    if (_disposed || !_foreground || _links.isEmpty) return;
    final gap = _minGap - DateTime.now().difference(_lastRun);
    _timer?.cancel();
    _timer = Timer(delay > gap ? delay : gap, () => unawaited(syncNow()));
  }

  // ---- PC and TV ----------------------------------------------------------

  Future<(PairingCode, DateTime)> openPairing() async {
    await _load();
    return _host!.openPairing();
  }

  Future<void> closePairing() async {
    _host?.closePairing();
    if (_links.isEmpty) await _host?.stop();
  }

  // ---- phone --------------------------------------------------------------

  /// Links the device whose QR code was read, then runs the first sync.
  Future<LinkedDevice> pair(PairingCode code) async {
    await _load();
    final device = await _client!.pair(code);
    await db.setSetting(_baseKey(device.id), null);
    await _save(device);
    await _syncWith(device);
    unawaited(_activate());
    return device;
  }

  /// Syncs with every linked device that answers.
  Future<void> syncNow() => _running ??= _syncAll().whenComplete(() => _running = null);

  Future<void> _syncAll() async {
    await _load();
    if (isHost) return;
    _timer?.cancel();
    _lastRun = DateTime.now();
    var reached = false;
    for (final d in [..._links]) {
      try {
        await _syncWith(d);
        reached = true;
      } on LinkFailure catch (_) {
        // Switched off or away from home: tried again later.
      } catch (e) {
        debugPrint('Device sync failed: ${describeError(e)}');
      }
    }
    _lastRun = DateTime.now();
    final doubled = _wait * 2;
    _wait = reached ? _interval : (doubled > _maxInterval ? _maxInterval : doubled);
    _schedule(_wait);
  }

  Future<void> _syncWith(LinkedDevice device) async {
    final exchange = await _client!.open(device);
    final base = LinkBase.decode(await db.setting(_baseKey(device.id)));
    final plan = planLink(await state.read(), exchange.remote, base);
    // If anything fails before the end the base stays as it was, and the
    // next sync picks up from there.
    final remoteIds = plan.remote.isEmpty ? <String, int>{} : await exchange.apply(plan.remote);
    final localIds = plan.local.isEmpty ? <String, int>{} : await state.apply(plan.local);
    await db.setSetting(_baseKey(device.id), plan.baseWith(localIds: localIds, remoteIds: remoteIds).encode());
    await db.setSetting(lastSyncKey(device.id), '${DateTime.now().millisecondsSinceEpoch}');
    final known = _links.where((d) => d.id == device.id).firstOrNull;
    if (known != null && (known.addresses.firstOrNull != exchange.device.addresses.first || known.port != exchange.device.port)) {
      await _save(exchange.device);
    }
  }

  // ---- both ---------------------------------------------------------------

  /// Breaks the link. What was already shared stays on both devices.
  Future<void> unlink(LinkedDevice device) async {
    if (!isHost) {
      // One exchange at a time with a device.
      await _running;
      _timer?.cancel();
      try {
        await (await _client!.open(device)).unlink();
      } on LinkFailure catch (_) {
        // Unreachable: the other side can be cleaned from its own settings.
      }
    }
    await _forget(device);
  }

  Future<void> _save(LinkedDevice device) => _write([
        for (final d in _links)
          if (d.id != device.id) d,
        device,
      ]);

  Future<void> _forget(LinkedDevice device) async {
    await _write([
      for (final d in _links)
        if (d.id != device.id) d,
    ]);
    await db.setSetting(_baseKey(device.id), null);
    await db.setSetting(lastSyncKey(device.id), null);
  }

  Future<void> _write(List<LinkedDevice> links) async {
    _links = links;
    await store.write(links);
    if (!_disposed) _devices.add(links);
  }

  Future<void> dispose() async {
    _disposed = true;
    _timer?.cancel();
    await _changes?.cancel();
    await _host?.stop();
    await _devices.close();
    await _paired.close();
  }
}
