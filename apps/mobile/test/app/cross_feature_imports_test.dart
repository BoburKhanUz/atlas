import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Features should not import each other (lookly-flutter; the full rule and
/// its CI check come with M2). Until then the count may only go down: a
/// change that adds one fails here. Lower [allowed] when you remove some.
const allowed = 0;

/// Screens, notifiers, provider files and domain models see the feature's
/// domain models, never the generated API models (lookly-flutter, M2): only
/// repositories and core plumbing import `atlas_api`.
const allowedApiModelFiles = 0;

/// [relative] (a Dart import) resolved against [fromDir], both under lib/.
String _resolve(String fromDir, String relative) {
  final parts = fromDir.split('/');
  for (final part in relative.split('/')) {
    if (part == '..') {
      parts.removeLast();
    } else if (part != '.') {
      parts.add(part);
    }
  }
  return parts.join('/');
}

void main() {
  test('cross-feature imports do not grow', () {
    final found = <String>[];
    for (final f in Directory('lib/features').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart')) continue;
      final from = f.path.replaceAll(r'\', '/').substring('lib/'.length);
      final feature = from.split('/')[1];
      final dir = from.substring(0, from.lastIndexOf('/'));
      for (final line in f.readAsLinesSync()) {
        final m = RegExp(r"^\s*import\s+'([^']+)'").firstMatch(line);
        if (m == null) continue;
        final uri = m.group(1)!;
        final String target;
        if (uri.startsWith('package:atlas_mobile/')) {
          target = uri.substring('package:atlas_mobile/'.length);
        } else if (uri.startsWith('package:') || uri.startsWith('dart:')) {
          continue;
        } else {
          target = _resolve(dir, uri);
        }
        final parts = target.split('/');
        if (parts.length > 1 && parts[0] == 'features' && parts[1] != feature) found.add('$from -> $target');
      }
    }
    expect(found.length, lessThanOrEqualTo(allowed), reason: (found..sort()).join('\n'));
  });

  test('no screen, notifier, provider file or domain model imports the generated API models', () {
    final found = [
      for (final f in Directory('lib').listSync(recursive: true).whereType<File>())
        if (f.path.endsWith('.dart') &&
            RegExp(
              r'lib/(app/|core/widgets/|core/[^/]+/(presentation|domain)/|features/[^/]+/(presentation/|domain/|providers\.dart))',
            ).hasMatch(f.path.replaceAll(r'\', '/')) &&
            f.readAsLinesSync().any((l) => RegExp(r"^\s*import\s+'package:atlas_api/").hasMatch(l)))
          f.path,
    ];
    expect(found.length, lessThanOrEqualTo(allowedApiModelFiles), reason: (found..sort()).join('\n'));
  });
}
