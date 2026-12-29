// Prepares docs/api/openapi.json for openapi-generator v7.10.0 (dart-dio).
//
// The contract is OpenAPI 3.1, which marks binary payloads with
// `contentMediaType` (e.g. the multipart `file` part of POST
// /api/v1/wardrobe/items). The pinned generator only understands the
// OpenAPI 3.0 spelling `format: binary` and otherwise types such parts as
// `String`. The OpenAPI 3.1 specification defines the two as equivalent for
// binary content ("type: string, format: binary" ⇔ "type: string,
// contentMediaType: application/octet-stream"), so this step adds
// `format: binary` next to every non-text `contentMediaType` — nothing else is
// changed for binary content.
//
// Second limitation: the generator turns a non-string `const` (e.g.
// `OkResponse.ok: {type: boolean, const: true}`) into a
// *string* enum whose only wire value is "true", so the real JSON boolean
// decodes as "unknown". For generation only, such a `const` is relaxed to its
// plain type (`{type: boolean}`); the value stays documented in the contract
// and is enforced by the server. String `const`s generate correctly and are
// kept.
//
// Third: the admin panel's API (`/api/admin/...`, B8) is not the app's, so
// its paths and the schemas and security schemes only it uses are left out
// (dropAdminApi). So are the website's billing (`/api/v1/billing/...`) and
// the payment providers' and stores' callbacks (`/api/v1/payments/...`, B11):
// the app sells only through its store and must not know of the website's
// prices or payment pages. And so is Telegram's own call
// (`/api/v1/telegram/...`, ADR 0026) (dropWebOnlyApi).
//
// The input file is never modified; the output is written deterministically
// (same input → byte-identical output).
//
// Usage: dart run tool/openapi/prepare_spec.dart <openapi.json> <out.json>
import 'dart:convert';
import 'dart:io';

/// Adds `format: binary` to binary string schemas. Returns the JSON pointers
/// that were changed (for the log and the tests).
List<String> addBinaryFormat(Object? node, [String pointer = '']) {
  final changed = <String>[];
  if (node is Map<String, Object?>) {
    final media = node['contentMediaType'];
    if (node['type'] == 'string' && media is String && !media.startsWith('text/') && !node.containsKey('format')) {
      node['format'] = 'binary';
      changed.add(pointer.isEmpty ? '/' : pointer);
    }
    for (final entry in node.entries) {
      changed.addAll(addBinaryFormat(entry.value, '$pointer/${_escape(entry.key)}'));
    }
  } else if (node is List<Object?>) {
    for (var i = 0; i < node.length; i++) {
      changed.addAll(addBinaryFormat(node[i], '$pointer/$i'));
    }
  }
  return changed;
}

/// Removes `const` from schemas whose constant is not a string. Returns the
/// JSON pointers that were changed.
List<String> relaxNonStringConst(Object? node, [String pointer = '']) {
  final changed = <String>[];
  if (node is Map<String, Object?>) {
    if (node.containsKey('const') && node['const'] is! String && node['type'] is String) {
      node.remove('const');
      changed.add(pointer.isEmpty ? '/' : pointer);
    }
    for (final entry in node.entries) {
      changed.addAll(relaxNonStringConst(entry.value, '$pointer/${_escape(entry.key)}'));
    }
  } else if (node is List<Object?>) {
    for (var i = 0; i < node.length; i++) {
      changed.addAll(relaxNonStringConst(node[i], '$pointer/$i'));
    }
  }
  return changed;
}

/// The admin panel's API (`/api/admin/...`, B8) is not the app's: its
/// paths, the schemas only they use and the security schemes only they use
/// are left out of the app's client. Returns what was removed.
({List<String> paths, List<String> schemas, List<String> securitySchemes}) dropAdminApi(Map<String, Object?> spec) =>
    _dropPaths(spec, (p) => p.startsWith('/api/admin/'), tag: 'admin');

/// The website's billing (`/api/v1/billing/...`) and the payment providers'
/// and stores' callbacks (`/api/v1/payments/...`, B11) and Telegram's call
/// (`/api/v1/telegram/...`, ADR 0026) are not the app's: left out as the
/// admin API is. Returns what was removed.
({List<String> paths, List<String> schemas, List<String> securitySchemes}) dropWebOnlyApi(Map<String, Object?> spec) =>
    _dropPaths(
      spec,
      (p) => p.startsWith('/api/v1/billing/') || p.startsWith('/api/v1/payments/') || p.startsWith('/api/v1/telegram/'),
    );

/// Removes the paths [drop] selects, the schemas only they use and the
/// security schemes only they use, and the [tag] when it is given.
({List<String> paths, List<String> schemas, List<String> securitySchemes}) _dropPaths(
  Map<String, Object?> spec,
  bool Function(String path) drop, {
  String? tag,
}) {
  final paths = (spec['paths'] as Map<String, Object?>?) ?? {};
  final gone = paths.keys.where(drop).toList()..sort();
  final components = (spec['components'] as Map<String, Object?>?) ?? {};
  final schemas = (components['schemas'] as Map<String, Object?>?) ?? {};
  final schemes = (components['securitySchemes'] as Map<String, Object?>?) ?? {};

  // Schemas reachable from a set of paths, following $ref through schemas.
  Set<String> reachable(Iterable<String> from) {
    final seen = <String>{};
    final queue = <Object?>[for (final p in from) paths[p]];
    while (queue.isNotEmpty) {
      final node = queue.removeLast();
      if (node is Map<String, Object?>) {
        final ref = node[r'$ref'];
        const prefix = '#/components/schemas/';
        if (ref is String && ref.startsWith(prefix) && seen.add(ref.substring(prefix.length))) {
          queue.add(schemas[ref.substring(prefix.length)]);
        }
        queue.addAll(node.values);
      } else if (node is List<Object?>) {
        queue.addAll(node);
      }
    }
    return seen;
  }

  // Security schemes named by the operations of a set of paths.
  Set<String> named(Iterable<String> from) => {
    for (final p in from)
      for (final op in ((paths[p] as Map<String, Object?>?) ?? {}).values)
        if (op is Map<String, Object?>)
          for (final requirement in (op['security'] as List<Object?>?) ?? const [])
            if (requirement is Map<String, Object?>) ...requirement.keys,
  };

  final kept = paths.keys.where((p) => !gone.contains(p)).toList();
  final appSchemas = reachable(kept);
  final droppedSchemas = (reachable(gone)..removeAll(appSchemas)).toList()..sort();
  final globalSchemes = {
    for (final requirement in (spec['security'] as List<Object?>?) ?? const [])
      if (requirement is Map<String, Object?>) ...requirement.keys,
  };
  final droppedSchemes =
      (named(gone)
            ..removeAll(named(kept))
            ..removeAll(globalSchemes))
          .where(schemes.containsKey)
          .toList()
        ..sort();

  gone.forEach(paths.remove);
  droppedSchemas.forEach(schemas.remove);
  droppedSchemes.forEach(schemes.remove);
  final tags = spec['tags'];
  if (tag != null && tags is List<Object?> && gone.isNotEmpty) {
    tags.removeWhere((t) => t is Map<String, Object?> && t['name'] == tag);
  }
  return (paths: gone, schemas: droppedSchemas, securitySchemes: droppedSchemes);
}

String _escape(String key) => key.replaceAll('~', '~0').replaceAll('/', '~1');

void main(List<String> args) {
  if (args.length != 2) {
    stderr.writeln('usage: prepare_spec.dart <openapi.json> <out.json>');
    exit(64);
  }
  final spec = jsonDecode(File(args[0]).readAsStringSync()) as Map<String, Object?>;
  if (spec['openapi'] is! String || !(spec['openapi']! as String).startsWith('3.1')) {
    stderr.writeln('expected an OpenAPI 3.1 document');
    exit(65);
  }
  final dropped = dropAdminApi(spec);
  final webOnly = dropWebOnlyApi(spec);
  final changed = addBinaryFormat(spec);
  final relaxed = relaxNonStringConst(spec);
  File(args[1])
    ..createSync(recursive: true)
    ..writeAsStringSync('${const JsonEncoder.withIndent('  ').convert(spec)}\n');
  stdout.writeln(
    'admin API left out: ${dropped.paths.length} path(s), ${dropped.schemas.length} schema(s), '
    '${dropped.securitySchemes.length} security scheme(s)',
  );
  stdout.writeln(
    "the website's billing, the payment callbacks and Telegram's call left out: ${webOnly.paths.length} path(s), "
    '${webOnly.schemas.length} schema(s), ${webOnly.securitySchemes.length} security scheme(s)',
  );
  stdout.writeln('format: binary added at ${changed.length} schema(s):');
  for (final p in changed) {
    stdout.writeln('  $p');
  }
  stdout.writeln('non-string const relaxed at ${relaxed.length} schema(s):');
  for (final p in relaxed) {
    stdout.writeln('  $p');
  }
}
