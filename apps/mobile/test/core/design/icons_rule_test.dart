import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Every icon in the app is a Lucide icon (M5: the approved screens' icons;
/// M5.20 replaced the last Material ones). Material's icon font is never
/// drawn by our own code.
void main() {
  test('no Material icon in lib/', () {
    final offenders = <String>[];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart')) continue;
      final lines = f.readAsLinesSync();
      for (final (i, line) in lines.indexed) {
        if (RegExp(r'\bIcons\.|\bIconData\b|\bIcon\(').hasMatch(line)) {
          offenders.add('${f.path}:${i + 1}: ${line.trim()}');
        }
      }
    }
    expect(offenders, isEmpty, reason: offenders.join('\n'));
  });
}
