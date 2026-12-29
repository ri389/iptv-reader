import 'package:flutter_test/flutter_test.dart';
import 'package:opliplayer/features/vod/series_detail_screen.dart';

void main() {
  test('drops the repeated series name and episode code', () {
    expect(episodeTitle('Broke to Billionaire - S01E03', 'Broke to Billionaire', 'S1 É3'), 'S1 É3');
    expect(episodeTitle('Broke to Billionaire - S01E03 - The Deal', 'Broke to Billionaire', 'S1 É3'), 'The Deal');
    expect(episodeTitle('FR - Lupin - S02E01', '|FR| Lupin', 'S2 É1'), 'S2 É1');
    expect(episodeTitle('The Pilot', 'Lupin', 'S1 É1'), 'The Pilot');
  });
}
