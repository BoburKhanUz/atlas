import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The app's structure rules (lookly-flutter, M2), checked on every file
/// under lib/:
///
/// - a feature never imports or exports another feature (features meet only
///   in lib/app), and `core` never imports or exports a feature;
/// - screens, notifiers, provider files and domain models never see the
///   generated API models (`atlas_api`): only repositories and core
///   plumbing do.
///
/// Both quote styles, `package:atlas_mobile/` and relative URIs, and every
/// URI of a conditional import count.

/// Every URI named by an import or export directive in [source].
List<String> directiveUris(String source) => [
  for (final directive in RegExp(r'^\s*(?:import|export)\b[^;]*;', multiLine: true).allMatches(source))
    for (final literal in RegExp(r'''(['"])([^'"]+)\1''').allMatches(directive.group(0)!)) literal.group(2)!,
];

/// [relative] (a Dart URI) resolved against [fromDir], both under lib/.
String _resolve(String fromDir, String relative) {
  final parts = fromDir.split('/');
  for (final part in relative.split('/')) {
    if (part == '..') {
      if (parts.isNotEmpty) parts.removeLast();
    } else if (part != '.') {
      parts.add(part);
    }
  }
  return parts.join('/');
}

/// The lib/-relative file [uri] points at from [from] (a lib/-relative
/// path), or null for another package or a `dart:` library.
String? _target(String from, String uri) {
  if (uri.startsWith('package:atlas_mobile/')) return uri.substring('package:atlas_mobile/'.length);
  if (uri.contains(':')) return null;
  return _resolve(from.substring(0, from.lastIndexOf('/')), uri);
}

/// The structure violations of the file at [from] (a lib/-relative path)
/// whose text is [source], as `from -> target`.
List<String> structureViolations(String from, String source) {
  final parts = from.split('/');
  final String? ownFeature = parts.length > 2 && parts[0] == 'features' ? parts[1] : null;
  final inCore = parts[0] == 'core';
  if (ownFeature == null && !inCore) return const []; // lib/app composes the features
  return [
    for (final uri in directiveUris(source))
      if (_target(from, uri) case final target?)
        if (target.split('/') case ['features', final feature, _, ...] when feature != ownFeature) '$from -> $target',
  ];
}

final _seesOnlyDomainModels = RegExp(
  r'^(app/|core/widgets/|core/[^/]+/(presentation|domain)/|features/[^/]+/(presentation/|domain/|providers\.dart))',
);

/// Whether the file at [from] (a lib/-relative path) with text [source]
/// should see domain models only but imports or exports `atlas_api`.
bool readsApiModels(String from, String source) =>
    _seesOnlyDomainModels.hasMatch(from) && directiveUris(source).any((uri) => uri.startsWith('package:atlas_api/'));

/// Every Dart file under lib/, as (lib/-relative path, text).
Iterable<(String, String)> _libFiles() sync* {
  for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
    if (!f.path.endsWith('.dart')) continue;
    yield (f.path.replaceAll(r'\', '/').substring('lib/'.length), f.readAsStringSync());
  }
}

void main() {
  group('the rules, on fixture text', () {
    test('an import of another feature counts, relative or by package, in either quote style', () {
      expect(structureViolations('features/outfits/presentation/a.dart', "import '../../wardrobe/domain/w.dart';"), [
        'features/outfits/presentation/a.dart -> features/wardrobe/domain/w.dart',
      ]);
      expect(structureViolations('features/outfits/a.dart', 'import "package:atlas_mobile/features/stylist/x.dart";'), [
        'features/outfits/a.dart -> features/stylist/x.dart',
      ]);
    });

    test('an export of another feature counts', () {
      expect(structureViolations('features/outfits/a.dart', "export '../wardrobe/providers.dart' show x;"), [
        'features/outfits/a.dart -> features/wardrobe/providers.dart',
      ]);
    });

    test('a directive over several lines and every URI of a conditional import count', () {
      const source = '''
import 'a.dart'
    if (dart.library.io) '../../wardrobe/io.dart'
    if (dart.library.js_interop) "../../stylist/web.dart";
''';
      expect(structureViolations('features/outfits/presentation/a.dart', source), [
        'features/outfits/presentation/a.dart -> features/wardrobe/io.dart',
        'features/outfits/presentation/a.dart -> features/stylist/web.dart',
      ]);
    });

    test('core importing a feature counts; lib/app may compose features', () {
      expect(structureViolations('core/session/s.dart', "import '../../features/auth/domain/a.dart';"), [
        'core/session/s.dart -> features/auth/domain/a.dart',
      ]);
      expect(structureViolations('app/router.dart', "import '../features/auth/presentation/login.dart';"), isEmpty);
    });

    test('the own feature, core, other packages, dart: libraries and comments do not count', () {
      const source = '''
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:atlas_api/atlas_api.dart';
import '../../../core/network/api_failure.dart';
import '../domain/outfit.dart';
import 'package:atlas_mobile/features/outfits/providers.dart';
// import '../../wardrobe/domain/w.dart';
final s = "import '../../wardrobe/domain/w.dart';";
''';
      expect(structureViolations('features/outfits/presentation/a.dart', source), isEmpty);
    });

    test('API models: either quote style and exports count, only where domain models are expected', () {
      expect(
        readsApiModels('features/outfits/presentation/a.dart', "import 'package:atlas_api/atlas_api.dart';"),
        isTrue,
      );
      expect(
        readsApiModels('features/outfits/domain/a.dart', 'export "package:atlas_api/atlas_api.dart" show X;'),
        isTrue,
      );
      expect(readsApiModels('features/outfits/providers.dart', "import 'package:atlas_api/atlas_api.dart';"), isTrue);
      expect(readsApiModels('app/router.dart', "import 'package:atlas_api/atlas_api.dart';"), isTrue);
      expect(readsApiModels('core/weather/domain/w.dart', "import 'package:atlas_api/atlas_api.dart';"), isTrue);
      expect(readsApiModels('features/outfits/data/r.dart', "import 'package:atlas_api/atlas_api.dart';"), isFalse);
      expect(readsApiModels('core/network/api_client.dart', "import 'package:atlas_api/atlas_api.dart';"), isFalse);
      expect(readsApiModels('features/outfits/presentation/a.dart', "import '../domain/outfit.dart';"), isFalse);
    });
  });

  test('no feature imports another feature, and core imports no feature', () {
    final found = [for (final (from, source) in _libFiles()) ...structureViolations(from, source)]..sort();
    expect(found, isEmpty, reason: found.join('\n'));
  });

  test('no screen, notifier, provider file or domain model imports the generated API models', () {
    final found = [
      for (final (from, source) in _libFiles())
        if (readsApiModels(from, source)) from,
    ]..sort();
    expect(found, isEmpty, reason: found.join('\n'));
  });
}
