import 'package:flutter_test/flutter_test.dart';
import 'package:opliplayer/data/errors.dart';

void main() {
  test('describeError never shows credentials', () {
    final e = Exception('GET http://host:8080/player_api.php?username=alice&password=secret failed');
    final text = describeError(e);
    expect(text, isNot(contains('alice')));
    expect(text, isNot(contains('secret')));
  });

  test('errorCode names unknown failures only', () {
    expect(errorCode(const SourceFailure(SourceFailureKind.unknown, 'HTTP 512')), 'HTTP 512');
    expect(errorCode(const SourceFailure(SourceFailureKind.timeout)), isNull);
    expect(errorCode(StateError('x')), 'StateError');
  });
}
