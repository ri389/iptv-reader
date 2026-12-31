import 'dart:async';

/// Something that can hold the sound output of the device.
abstract interface class SoundUser {
  /// Opens or closes its sound output; throws when it cannot open it anymore.
  Future<void> setSound(bool on);
}

/// Gives the sound output to one player at a time.
///
/// On Android, libmpv keeps the data of its AudioTrack output in one place for
/// the whole app: when a player closes its own, the app crashes if another one
/// still uses it. So the holder always lets go before the next one takes over.
class SoundTurn {
  SoundUser? _holder;
  Future<void> _queue = Future.value();

  bool get free => _holder == null;

  Future<void> take(SoundUser user) => _next(() async {
    if (_holder == user) return;
    await _release();
    await user.setSound(true);
    _holder = user;
  });

  /// To be awaited before closing a player.
  Future<void> leave(SoundUser user) => _next(() async {
    if (_holder == user) await _release();
  });

  Future<void> _release() async {
    final before = _holder;
    _holder = null;
    await before?.setSound(false);
  }

  /// One change at a time; a failed one does not hold up the next.
  Future<void> _next(Future<void> Function() change) => _queue = _queue.then((_) => change()).catchError((_) {});
}
