import 'package:flutter_test/flutter_test.dart';
import 'package:opliplayer/features/player/sound_turn.dart';

class _User implements SoundUser {
  _User(this.name, this.log);
  final String name;
  final List<String> log;
  bool closed = false;

  @override
  Future<void> setSound(bool on) async {
    if (on && closed) throw StateError('closed');
    await Future<void>.delayed(const Duration(milliseconds: 1));
    log.add('$name ${on ? 'on' : 'off'}');
  }
}

void main() {
  late List<String> log;
  late SoundTurn turn;
  late _User a, b;

  setUp(() {
    log = [];
    turn = SoundTurn();
    a = _User('a', log);
    b = _User('b', log);
  });

  test('the holder lets go before the next one takes over', () async {
    await Future.wait([turn.take(a), turn.take(b), turn.take(a)]);
    expect(log, ['a on', 'a off', 'b on', 'b off', 'a on']);
  });

  test('taking twice changes nothing', () async {
    await turn.take(a);
    await turn.take(a);
    expect(log, ['a on']);
  });

  test('leaving frees the sound, only for the one holding it', () async {
    await turn.take(a);
    await turn.leave(b);
    expect(turn.free, isFalse);
    await turn.leave(a);
    expect(turn.free, isTrue);
    expect(log, ['a on', 'a off']);
  });

  test('a player closed meanwhile does not take the sound nor block the others', () async {
    b.closed = true;
    await Future.wait([turn.take(a), turn.take(b)]);
    expect(turn.free, isTrue);
    await turn.take(a);
    expect(log, ['a on', 'a off', 'a on']);
  });
}
