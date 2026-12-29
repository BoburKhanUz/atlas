import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/openapi/prepare_spec.dart';

Object? _load() => jsonDecode(File('../../docs/api/openapi.json').readAsStringSync());

/// Removes every `format: binary` this step may have added.
Object? _withoutAddedFormats(Object? node) {
  if (node is Map<String, Object?>) {
    return {
      for (final e in node.entries)
        if (!(e.key == 'format' && e.value == 'binary' && node.containsKey('contentMediaType')))
          e.key: _withoutAddedFormats(e.value),
    };
  }
  if (node is List<Object?>) return node.map(_withoutAddedFormats).toList();
  return node;
}

void main() {
  test('adds format: binary to exactly the binary schemas of the contract', () {
    final spec = _load();
    final changed = addBinaryFormat(spec);
    expect(changed, [
      '/paths/~1api~1v1~1color-profile~1analyze/post/requestBody/content/multipart~1form-data/schema/properties/file',
      '/paths/~1api~1v1~1media~1{key}/get/responses/200/content/image~1jpeg/schema',
      '/paths/~1api~1v1~1media~1{key}/get/responses/200/content/image~1png/schema',
      '/paths/~1api~1v1~1media~1{key}/get/responses/200/content/image~1webp/schema',
      '/paths/~1api~1v1~1wardrobe~1items/post/requestBody/content/multipart~1form-data/schema/properties/file',
      '/paths/~1api~1v1~1purchase-checks/post/requestBody/content/multipart~1form-data/schema/properties/file',
    ]);
    final file =
        (((((spec! as Map)['paths'] as Map)['/api/v1/wardrobe/items'] as Map)['post'] as Map)['requestBody'] as Map);
    final schema = ((file['content'] as Map)['multipart/form-data'] as Map)['schema'] as Map;
    expect((schema['properties'] as Map)['file'], containsPair('format', 'binary'));
    expect((schema['properties'] as Map)['file'], containsPair('contentMediaType', 'application/octet-stream'));
  });

  test('changes nothing else in the contract', () {
    final original = _load();
    final prepared = _load();
    addBinaryFormat(prepared);
    expect(jsonEncode(_withoutAddedFormats(prepared)), jsonEncode(original));
  });

  test('relaxes exactly the boolean consts (OkResponse.ok and the two guardianConsent); plain booleans and '
      'string consts stay', () {
    final spec = _load();
    expect(
      relaxNonStringConst(spec),
      unorderedEquals([
        '/components/schemas/OkResponse/properties/ok',
        '/components/schemas/RegisterRequest/properties/guardianConsent',
        '/components/schemas/LegalConsentRequest/properties/guardianConsent',
      ]),
    );
    final schemas = ((spec! as Map)['components'] as Map)['schemas'] as Map;
    final wasCorrected = ((schemas['WardrobeItem'] as Map)['properties'] as Map)['wasCorrected'];
    expect(wasCorrected, containsPair('type', 'boolean'));
    expect(wasCorrected, isNot(contains('const')));
    final status =
        ((((schemas['ColorProfileResponse'] as Map)['oneOf'] as List)[0] as Map)['properties'] as Map)['status'];
    expect(status, containsPair('const', 'not_analyzed'));
    expect(relaxNonStringConst(spec), isEmpty); // idempotent
  });

  test('is idempotent (a second run adds nothing)', () {
    final spec = _load();
    addBinaryFormat(spec);
    expect(addBinaryFormat(spec), isEmpty);
  });

  test('leaves text media and existing formats alone', () {
    final doc = <String, Object?>{
      'a': {'type': 'string', 'contentMediaType': 'text/plain'},
      'b': {'type': 'string', 'contentMediaType': 'image/png', 'format': 'byte'},
      'c': {'type': 'integer', 'contentMediaType': 'image/png'},
    };
    expect(addBinaryFormat(doc), isEmpty);
    expect((doc['b']! as Map)['format'], 'byte');
  });

  test('leaves the admin API out: its paths, the schemas only it uses, its own security scheme and tag', () {
    final doc = <String, Object?>{
      'security': [
        {'bearerAuth': <Object?>[]},
      ],
      'tags': [
        {'name': 'auth'},
        {'name': 'admin'},
      ],
      'paths': {
        '/api/v1/auth/me': {
          'get': {
            'security': [
              {'cookieAuth': <Object?>[]},
            ],
            'responses': {
              '200': {
                'content': {
                  'application/json': {
                    'schema': {r'$ref': '#/components/schemas/Me'},
                  },
                },
              },
              '400': {r'$ref': '#/components/responses/Error'},
            },
          },
        },
        '/api/admin/v1/me': {
          'get': {
            'tags': ['admin'],
            'security': [
              {'adminCookie': <Object?>[]},
            ],
            'responses': {
              '200': {
                'content': {
                  'application/json': {
                    'schema': {r'$ref': '#/components/schemas/AdminMe'},
                  },
                },
              },
              '401': {
                'content': {
                  'application/json': {
                    'schema': {r'$ref': '#/components/schemas/ErrorResponse'},
                  },
                },
              },
            },
          },
        },
      },
      'components': {
        'schemas': {
          'Me': {
            'properties': {
              'error': {r'$ref': '#/components/schemas/ErrorResponse'},
            },
          },
          'ErrorResponse': {'type': 'object'},
          'AdminMe': {
            'properties': {
              'role': {r'$ref': '#/components/schemas/AdminRole'},
            },
          },
          'AdminRole': {'type': 'string'},
          'Unused': {'type': 'string'},
        },
        'securitySchemes': {
          'bearerAuth': <String, Object?>{},
          'cookieAuth': <String, Object?>{},
          'adminCookie': <String, Object?>{},
        },
      },
    };
    final dropped = dropAdminApi(doc);
    expect(dropped.paths, ['/api/admin/v1/me']);
    expect(dropped.schemas, ['AdminMe', 'AdminRole']);
    expect(dropped.securitySchemes, ['adminCookie']);
    final components = doc['components']! as Map<String, Object?>;
    expect((doc['paths']! as Map).keys, ['/api/v1/auth/me']);
    // Shared and unreferenced schemas stay.
    expect((components['schemas']! as Map).keys, ['Me', 'ErrorResponse', 'Unused']);
    expect((components['securitySchemes']! as Map).keys, ['bearerAuth', 'cookieAuth']);
    expect(doc['tags'], [
      {'name': 'auth'},
    ]);
    // A second run removes nothing more.
    final again = dropAdminApi(doc);
    expect([...again.paths, ...again.schemas, ...again.securitySchemes], isEmpty);
  });

  test('the contract keeps every non-admin path for the app', () {
    final spec = _load()! as Map<String, Object?>;
    final before = (spec['paths']! as Map<String, Object?>).keys.where((p) => !p.startsWith('/api/admin/')).toList();
    dropAdminApi(spec);
    expect((spec['paths']! as Map).keys.toList(), before);
  });

  test('leaves out what is not the app\'s: the website\'s billing, the payment callbacks and Telegram\'s call', () {
    final spec = _load()! as Map<String, Object?>;
    final before = (spec['paths']! as Map<String, Object?>).keys.toList();
    dropWebOnlyApi(spec);
    final after = (spec['paths']! as Map<String, Object?>).keys.toList();
    final dropped = before.toSet().difference(after.toSet());
    expect(dropped, contains('/api/v1/telegram/webhook'));
    expect(dropped.map((p) => p.split('/')[3]).toSet(), {'billing', 'payments', 'telegram'});
  });
}
