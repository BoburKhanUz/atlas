import 'dart:typed_data';

import 'package:atlas_mobile/core/media/image_preparer.dart';
import 'package:atlas_mobile/core/widgets/signed_image.dart';
import 'package:atlas_mobile/features/wardrobe/data/upload_job.dart';
import 'package:atlas_mobile/features/wardrobe/data/wardrobe_repository.dart';
import 'package:atlas_mobile/features/wardrobe/domain/wardrobe_item.dart';
import 'package:atlas_mobile/features/wardrobe/presentation/item_images.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';

// Contract bodies written out by hand, and the domain values the repository
// must make of them, also by hand (no fixture helper on either side).

const _thumbA = 'http://api.test/api/v1/media/users/u1/a_thumb.webp?exp=1790000000&sig=sig-a-t';
const _urlA = 'http://api.test/api/v1/media/users/u1/a_display.webp?exp=1790000000&sig=sig-a-d';
const _thumbB = 'http://api.test/api/v1/media/users/u1/b_thumb.webp?exp=1790000000&sig=sig-b-t';
const _urlB = 'http://api.test/api/v1/media/users/u1/b_display.webp?exp=1790000000&sig=sig-b-d';
const _urlC = '/api/v1/media/users/u1/c_display.webp?exp=1790000000&sig=sig-c-d';

Map<String, Object?> _imageA() => {
  'id': 'img-a',
  'url': _urlA,
  'thumbnailUrl': _thumbA,
  'urlExpiresAt': '2026-10-05T11:00:00.000Z',
  'isPrimary': false,
  'width': 1600,
  'height': 2133,
};

Map<String, Object?> _imageB() => {
  'id': 'img-b',
  'url': _urlB,
  'thumbnailUrl': _thumbB,
  'urlExpiresAt': '2026-10-05T11:05:00.000Z',
  'isPrimary': true,
  'width': 1200,
  'height': 1600,
};

/// No thumbnail and no size (both optional in the contract).
Map<String, Object?> _imageC() => {
  'id': 'img-c',
  'url': _urlC,
  'thumbnailUrl': null,
  'urlExpiresAt': '2026-10-05T11:10:00.000Z',
  'isPrimary': false,
  'width': null,
  'height': null,
};

final _a = ItemImage(
  id: 'img-a',
  url: _urlA,
  thumbnailUrl: _thumbA,
  urlExpiresAt: DateTime.utc(2026, 10, 5, 11),
  isPrimary: false,
  width: 1600,
  height: 2133,
);
final _b = ItemImage(
  id: 'img-b',
  url: _urlB,
  thumbnailUrl: _thumbB,
  urlExpiresAt: DateTime.utc(2026, 10, 5, 11, 5),
  isPrimary: true,
  width: 1200,
  height: 1600,
);
final _c = ItemImage(
  id: 'img-c',
  url: _urlC,
  thumbnailUrl: null,
  urlExpiresAt: DateTime.utc(2026, 10, 5, 11, 10),
  isPrimary: false,
  width: null,
  height: null,
);

/// Every field set; three images, the second one primary.
Map<String, Object?> _fullJson() => {
  'id': 'it-full',
  'category': 'shirt',
  'subcategory': 'oxford_shirt',
  'colors': ['white', 'light_blue'],
  'pattern': 'striped',
  'material': 'cotton',
  'style': 'smart_casual',
  'season': ['spring', 'autumn'],
  'sleeveLength': 'long',
  'fit': 'slim',
  'formality': 'smart_casual',
  'gender': 'male',
  'confidences': {'category': 0.92, 'color': 0.81, 'fit': 0.35},
  'wasCorrected': true,
  'correctionLog': [
    {'field': 'fit', 'from': 'regular', 'to': 'slim', 'at': '2026-10-06T08:30:00.000Z'},
    {'field': 'colors', 'from': '["white"]', 'to': '["white","light_blue"]', 'at': '2026-10-06T08:31:00.000Z'},
  ],
  'images': [_imageA(), _imageB(), _imageC()],
  'primaryImage': _imageB(),
  'createdAt': '2026-10-05T10:00:00.000Z',
  'updatedAt': '2026-10-06T08:31:00.000Z',
};

final _full = WardrobeItem(
  id: 'it-full',
  category: 'shirt',
  subcategory: 'oxford_shirt',
  colors: ['white', 'light_blue'],
  pattern: 'striped',
  material: 'cotton',
  style: 'smart_casual',
  season: ['spring', 'autumn'],
  sleeveLength: 'long',
  fit: 'slim',
  formality: 'smart_casual',
  gender: 'male',
  confidences: {'category': 0.92, 'color': 0.81, 'fit': 0.35},
  correctionLog: [
    Correction(field: 'fit', from: 'regular', to: 'slim', at: DateTime.utc(2026, 10, 6, 8, 30)),
    Correction(field: 'colors', from: '["white"]', to: '["white","light_blue"]', at: DateTime.utc(2026, 10, 6, 8, 31)),
  ],
  wasCorrected: true,
  images: [_a, _b, _c],
  primaryImage: _b,
  createdAt: DateTime.utc(2026, 10, 5, 10),
  updatedAt: DateTime.utc(2026, 10, 6, 8, 31),
);

/// Every optional field null or empty; no image at all.
Map<String, Object?> _minimalJson() => {
  'id': 'it-min',
  'category': 'bag',
  'subcategory': null,
  'colors': ['black'],
  'pattern': null,
  'material': null,
  'style': null,
  'season': ['winter'],
  'sleeveLength': null,
  'fit': null,
  'formality': null,
  'gender': null,
  'confidences': <String, Object?>{},
  'wasCorrected': false,
  'correctionLog': <Object>[],
  'images': <Object>[],
  'primaryImage': null,
  'createdAt': '2026-10-05T10:00:00.000Z',
  'updatedAt': '2026-10-05T10:00:00.000Z',
};

final _minimal = WardrobeItem(
  id: 'it-min',
  category: 'bag',
  subcategory: null,
  colors: ['black'],
  pattern: null,
  material: null,
  style: null,
  season: ['winter'],
  sleeveLength: null,
  fit: null,
  formality: null,
  gender: null,
  confidences: {},
  correctionLog: [],
  wasCorrected: false,
  images: [],
  primaryImage: null,
  createdAt: DateTime.utc(2026, 10, 5, 10),
  updatedAt: DateTime.utc(2026, 10, 5, 10),
);

/// Values a newer server may send that this app does not know; one image,
/// not marked primary (no `primaryImage`).
Map<String, Object?> _unknownJson() => {
  'id': 'it-new',
  'category': 'kilt',
  'subcategory': 'tartan_kilt',
  'colors': ['white', 'ultraviolet'],
  'pattern': 'houndstooth',
  'material': 'hemp',
  'style': 'cottagecore',
  'season': ['monsoon'],
  'sleeveLength': 'cap',
  'fit': 'boxy',
  'formality': 'festive',
  'gender': 'nonbinary',
  'confidences': {'sparkle': 0.5, 'category': 0.2},
  'wasCorrected': true,
  'correctionLog': [
    {'field': 'drape', 'from': 'loose', 'to': 'tight', 'at': '2026-10-07T09:00:00.000Z'},
  ],
  'images': [_imageC()],
  'primaryImage': null,
  'createdAt': '2026-10-07T09:00:00.000Z',
  'updatedAt': '2026-10-07T09:00:00.000Z',
};

final _unknown = WardrobeItem(
  id: 'it-new',
  category: 'kilt',
  subcategory: 'tartan_kilt',
  colors: ['white', 'ultraviolet'],
  pattern: 'houndstooth',
  material: 'hemp',
  style: 'cottagecore',
  season: ['monsoon'],
  sleeveLength: 'cap',
  fit: 'boxy',
  formality: 'festive',
  gender: 'nonbinary',
  confidences: {'sparkle': 0.5, 'category': 0.2},
  correctionLog: [Correction(field: 'drape', from: 'loose', to: 'tight', at: DateTime.utc(2026, 10, 7, 9))],
  wasCorrected: true,
  images: [_c],
  primaryImage: null,
  createdAt: DateTime.utc(2026, 10, 7, 9),
  updatedAt: DateTime.utc(2026, 10, 7, 9),
);

Future<(WardrobeRepository, SessionHarness)> _repository() async {
  final h = SessionHarness(stored: pair(1));
  await h.session.restore();
  return (WardrobeRepository(h.client), h);
}

void main() {
  group('repository mapping (contract → domain)', () {
    test('a list page: a full item and a minimal one, in order, with the cursor', () async {
      final (repo, h) = await _repository();
      h.backend.script(P.wardrobe, [
        JsonReply(200, {
          'items': [_fullJson(), _minimalJson()],
          'nextCursor': 'cur-2',
        }),
      ]);
      final page = await repo.list();
      expect(page.items, [_full, _minimal]);
      expect(page.nextCursor, 'cur-2');
    });

    test('a full item keeps every value; images in the server\'s order, the primary one separate', () async {
      final (repo, h) = await _repository();
      h.backend.script('${P.wardrobe}/it-full', [
        JsonReply(200, {'item': _fullJson()}),
      ]);
      final item = await repo.get('it-full');
      expect(item, _full);
      expect(item.images.map((i) => i.id), ['img-a', 'img-b', 'img-c']);
      expect(item.primaryImage, _b);
      expect(item.coverImage, _b, reason: 'the primary image, though not the first');
      expect(item.correctionLog.map((c) => c.field), ['fit', 'colors']);
      expect(item.confidences, {'category': 0.92, 'color': 0.81, 'fit': 0.35});
    });

    test('a minimal item: nulls stay null, empty lists stay empty, no photo', () async {
      final (repo, h) = await _repository();
      h.backend.script('${P.wardrobe}/it-min', [
        JsonReply(200, {'item': _minimalJson()}),
      ]);
      final item = await repo.get('it-min');
      expect(item, _minimal);
      expect(item.subcategory, isNull);
      expect(item.fit, isNull);
      expect(item.images, isEmpty);
      expect(item.primaryImage, isNull);
      expect(item.coverImage, isNull);
    });

    test('values unknown to this app (a newer server) are kept exactly as sent', () async {
      final (repo, h) = await _repository();
      h.backend.script('${P.wardrobe}/it-new', [
        JsonReply(200, {'item': _unknownJson()}),
      ]);
      final item = await repo.get('it-new');
      expect(item, _unknown);
      expect((item.category, item.subcategory, item.pattern, item.fit), ('kilt', 'tartan_kilt', 'houndstooth', 'boxy'));
      expect(item.colors, ['white', 'ultraviolet']);
      expect(item.season, ['monsoon']);
      expect(item.confidences['sparkle'], 0.5);
      expect(item.correctionLog.single.field, 'drape');
    });

    test('an edit answers the updated item', () async {
      final (repo, h) = await _repository();
      h.backend.script('${P.wardrobe}/it-full', [
        JsonReply(200, {
          'item': _fullJson(),
          'corrections': [
            {'field': 'fit', 'from': 'regular', 'to': 'slim', 'at': '2026-10-06T08:30:00.000Z'},
          ],
        }),
      ]);
      expect(await repo.update('it-full', {'fit': 'slim'}), _full);
    });

    test('an upload answers the item, the analysis and whether it was a replay', () async {
      final (repo, h) = await _repository();
      h.backend.script(P.wardrobe, [
        JsonReply(
          201,
          {
            'item': _minimalJson(),
            'detection': {
              'category': 'bag',
              'subcategory': null,
              'colors': ['black'],
              'pattern': null,
              'material': 'leather',
              'sleeveLength': null,
              'fit': null,
              'style': 'classic',
              'season': ['winter', 'autumn'],
              'gender': 'unisex',
              'formality': 'formal',
              'confidence': {'category': 0.88, 'material': 0.4},
              'mock': true,
            },
          },
          headers: {'Idempotent-Replayed': 'true'},
        ),
      ]);
      final image = PreparedImage(bytes: Uint8List.fromList([1, 2, 3]), filename: 'bag.jpg', width: 1, height: 1);
      final r = await repo.upload(UploadJob.create(image));
      expect(r.item, _minimal);
      expect(r.replayed, isTrue);
      final a = r.analysis;
      expect(
        (a.category, a.subcategory, a.pattern, a.material, a.sleeveLength, a.fit),
        ('bag', null, null, 'leather', null, null),
      );
      expect((a.style, a.gender, a.formality, a.mock), ('classic', 'unisex', 'formal', true));
      expect(a.colors, ['black']);
      expect(a.season, ['winter', 'autumn']);
      expect(a.confidence, {'category': 0.88, 'material': 0.4});
    });
  });

  group('domain item', () {
    test('equal values are equal (and hash alike); one differing value is not', () {
      WardrobeItem withFit(String fit, {List<ItemImage>? images}) => WardrobeItem(
        id: 'x',
        category: 'shirt',
        subcategory: 'polo',
        colors: ['navy'],
        pattern: null,
        material: null,
        style: null,
        season: ['summer'],
        sleeveLength: null,
        fit: fit,
        formality: null,
        gender: null,
        confidences: {'fit': 0.3, 'category': 0.9},
        correctionLog: [],
        wasCorrected: false,
        images: images ?? [_a, _b],
        primaryImage: _b,
        createdAt: DateTime.utc(2026, 10, 5),
        updatedAt: DateTime.utc(2026, 10, 5),
      );
      expect(withFit('slim'), withFit('slim'));
      expect(withFit('slim').hashCode, withFit('slim').hashCode);
      expect(withFit('slim'), isNot(withFit('regular')));
      expect(withFit('slim'), isNot(withFit('slim', images: [_b, _a])), reason: 'image order is part of the item');
    });

    test('its lists cannot be changed', () {
      expect(() => _full.colors.add('red'), throwsUnsupportedError);
      expect(() => _full.images.clear(), throwsUnsupportedError);
      expect(() => _full.confidences['fit'] = 1, throwsUnsupportedError);
    });

    test('an image never prints its URLs', () {
      expect(_a.toString(), 'ItemImage(img-a)');
      expect(_full.toString(), isNot(contains('sig-')));
    });
  });

  group('item photos', () {
    test('the thumbnail is the primary image\'s 400 px rendition', () {
      final t = itemThumbnail(_full)!;
      expect(
        (t.imageId, t.url, t.expiresAt, t.variant),
        ('img-b', _thumbB, DateTime.utc(2026, 10, 5, 11, 5), ImageVariant.thumbnail),
      );
    });

    test('without a primary image the first one stands; without a thumbnail its display rendition', () {
      final t = itemThumbnail(_unknown)!;
      expect(
        (t.imageId, t.url, t.expiresAt, t.variant),
        ('img-c', _urlC, DateTime.utc(2026, 10, 5, 11, 10), ImageVariant.display),
      );
    });

    test('the page photo is the primary image\'s display rendition', () {
      final d = itemDisplayImage(_full)!;
      expect(
        (d.imageId, d.url, d.expiresAt, d.variant),
        ('img-b', _urlB, DateTime.utc(2026, 10, 5, 11, 5), ImageVariant.display),
      );
    });

    test('no photo: no thumbnail and no page photo', () {
      expect(itemThumbnail(_minimal), isNull);
      expect(itemDisplayImage(_minimal), isNull);
    });
  });
}
