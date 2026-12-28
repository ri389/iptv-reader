import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// MAI-01: the interface never imports the source layer.
void main() {
  test('interface code does not import data/sources', () {
    final offenders = <String>[];
    for (final dir in ['lib/app', 'lib/features', 'lib/ui']) {
      for (final f in Directory(dir).listSync(recursive: true).whereType<File>()) {
        if (!f.path.endsWith('.dart')) continue;
        final imports = f.readAsLinesSync().where((l) => l.startsWith('import '));
        if (imports.any((l) => l.contains('data/sources/'))) offenders.add(f.path);
      }
    }
    expect(offenders, isEmpty, reason: 'Screens must go through lib/data services, not sources.');
  });

  test('source layer does not depend on Flutter or the database', () {
    final offenders = <String>[];
    for (final f in Directory('lib/data/sources').listSync(recursive: true).whereType<File>()) {
      final imports = f.readAsLinesSync().where((l) => l.startsWith('import '));
      if (imports.any((l) => l.contains('package:flutter') || l.contains('/db/'))) offenders.add(f.path);
    }
    expect(offenders, isEmpty);
  });
}
