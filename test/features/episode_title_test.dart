import 'package:flutter_test/flutter_test.dart';
import 'package:opliplayer/features/vod/series_detail_screen.dart';

void main() {
  test('drops the repeated series name and episode code', () {
    expect(episodeTitle('Broke to Billionaire - S01E03', 'Broke to Billionaire', 'Épisode 3'), 'Épisode 3');
    expect(episodeTitle('Broke to Billionaire - S01E03 - The Deal', 'Broke to Billionaire', 'Épisode 3'), 'The Deal');
    expect(episodeTitle('FR - Lupin - S02E01', '|FR| Lupin', 'Épisode 1'), 'Épisode 1');
    expect(episodeTitle('The Pilot', 'Lupin', 'Épisode 1'), 'The Pilot');
  });
}
