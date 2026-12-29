import 'package:flutter_test/flutter_test.dart';
import 'package:opliplayer/data/catalog/display_name.dart';

void main() {
  void expectSplit(String raw, String? tag, String title) {
    final d = splitDisplayName(raw);
    expect((d.tag, d.title), (tag, title), reason: raw);
  }

  test('splits the provider tags seen in real catalogs', () {
    expectSplit('|FR| CANAL+ FOOT', 'FR', 'CANAL+ FOOT');
    expectSplit('|FR| ✪ SPECTACLE', 'FR', 'SPECTACLE');
    expectSplit('|EN| ✪ DramaBite', 'EN', 'DramaBite');
    expectSplit('FR - Footloose (2011)', 'FR', 'Footloose (2011)');
    expectSplit('EN - Le Foot Ou Moi', 'EN', 'Le Foot Ou Moi');
    expectSplit('C+ RÉU| TF1 HD', 'C+ RÉU', 'TF1 HD');
    expectSplit('[VOSTFR] Show', 'VOSTFR', 'Show');
    expectSplit('FR: Arte', 'FR', 'Arte');
  });

  test('leaves plain titles alone', () {
    expectSplit('Broke to Billionaire', null, 'Broke to Billionaire');
    expectSplit('MBC SAT', null, 'MBC SAT');
    expectSplit('Spider-Man - No Way Home', null, 'Spider-Man - No Way Home');
    expectSplit('Mission: Impossible', null, 'Mission: Impossible');
    expectSplit('|FR|', null, 'FR');
  });
}
