import 'package:atlas_mobile/features/outfits/data/outfit_share_card.dart';
import 'package:atlas_mobile/features/outfits/domain/outfit.dart';
import 'package:atlas_mobile/features/outfits/domain/outfit_share.dart';
import 'package:flutter/painting.dart' show Rect;
import 'package:flutter_test/flutter_test.dart';

OutfitImage _image(String id) => OutfitImage(
  id: 'img-$id',
  url: '/m/$id.webp',
  thumbnailUrl: '/m/${id}_thumb.webp',
  urlExpiresAt: DateTime.utc(2100),
  isPrimary: true,
);

/// (wardrobe item id, category, subcategory, colours, has a photo)
typedef G = (String, String, String?, List<String>, bool);

const _mockup = <G>[
  ('coat1', 'outerwear', 'coat', ['gray'], true),
  ('top1', 'knitwear', 'knit', ['beige'], true),
  ('bottom1', 'pants', 'trousers', ['navy'], true),
  ('shoes1', 'shoes', 'boots', ['black'], true),
];

OutfitDetail _outfit({String? name = 'Juma kuni ofis', String? occasion = 'work', List<G> items = _mockup}) =>
    OutfitDetail(
      id: 'o1',
      name: name,
      occasion: occasion,
      score: 86,
      explanation: null,
      isSaved: true,
      createdAt: DateTime.utc(2026, 12, 2),
      updatedAt: DateTime.utc(2026, 12, 2),
      reasons: const [],
      weatherSnapshot: const WeatherSnapshot(),
      items: [
        for (final (i, (id, category, sub, colors, photo)) in items.indexed)
          OutfitDetailItem(
            id: 'oi$i',
            role: null,
            wardrobeItemId: id,
            item: OutfitWardrobeItem(
              id: id,
              category: category,
              subcategory: sub,
              colors: colors,
              images: photo ? [_image(id)] : const [],
            ),
          ),
      ],
    );

void main() {
  group('OutfitShare.of', () {
    test('the owner-approved mockup: name, occasion under it, four named tiles, the caption', () {
      final share = OutfitShare.of(_outfit())!;
      expect(share.title, 'Juma kuni ofis');
      expect(share.subtitle, 'Ish uchun obraz');
      expect(share.tiles.map((t) => t.name), [
        'Kulrang palto',
        'Bej trikotaj',
        'To‘q ko‘k klassik shim',
        'Qora botinka',
      ]);
      expect(share.tiles.map((t) => t.image.id), ['img-coat1', 'img-top1', 'img-bottom1', 'img-shoes1']);
      expect(
        share.caption,
        'Bugungi obrazim: kulrang palto, bej trikotaj, to‘q ko‘k klassik shim, qora botinka.\n'
        'Lookly — kiyimlaringizdan obraz yig‘ib beradigan ilova: lookly.uz',
      );
    });

    test('without a name the title says what it is for, and nothing repeats it below', () {
      final share = OutfitShare.of(_outfit(name: null))!;
      expect(share.title, 'Ish uchun obraz');
      expect(share.subtitle, isNull);
      expect(OutfitShare.of(_outfit(name: null, occasion: 'casual'))!.title, 'Kundalik obraz');
      expect(OutfitShare.of(_outfit(name: null, occasion: null))!.title, 'Obraz');
    });

    test('a name that already says what it is for is not repeated under it', () {
      expect(OutfitShare.of(_outfit(name: 'Ish uchun obraz'))!.subtitle, isNull);
      expect(OutfitShare.of(_outfit(name: ' ish uchun obraz '))!.subtitle, isNull);
      expect(OutfitShare.of(_outfit(name: 'Ish'))!.subtitle, 'Ish uchun obraz');
    });

    test('a name without an occasion has no subtitle', () {
      expect(OutfitShare.of(_outfit(occasion: null))!.subtitle, isNull);
    });

    test('an item without a photo is left out of the picture but named in the caption', () {
      final share = OutfitShare.of(
        _outfit(
          items: const [
            ('coat1', 'outerwear', 'coat', ['gray'], true),
            ('belt1', 'accessory', 'belt', ['brown'], false),
          ],
        ),
      )!;
      expect(share.tiles.map((t) => t.name), ['Kulrang palto']);
      expect(share.caption, startsWith('Bugungi obrazim: kulrang palto, jigarrang kamar.\n'));
    });

    test('an unknown colour or type is named as the server sent it', () {
      final share = OutfitShare.of(
        _outfit(
          items: const [
            ('x1', 'shirt', null, ['ultraviolet'], true),
            ('x2', 'robe', 'kimono', [], true),
          ],
        ),
      )!;
      expect(share.tiles.map((t) => t.name), ['Ko‘ylak', 'kimono']);
    });

    test('no photo at all, or no item: nothing to share', () {
      expect(
        OutfitShare.of(
          _outfit(
            items: const [
              ('a', 'shoes', 'boots', ['black'], false),
            ],
          ),
        ),
        isNull,
      );
      expect(OutfitShare.of(_outfit(items: const [])), isNull);
    });

    test('at most six tiles; the caption still names every item', () {
      final seven = [
        for (var i = 0; i < 7; i++) ('s$i', 'shoes', 'boots', ['black'], true) as G,
      ];
      final share = OutfitShare.of(_outfit(items: seven))!;
      expect(share.tiles, hasLength(6));
      expect('qora botinka'.allMatches(share.caption), hasLength(7));
    });
  });

  group('ShareCardGeometry.tiles', () {
    // Worked out by hand: the tile is (1080 - 2·72 - 32) / 2 = 452 wide.
    const top = 300.0, bottom = 1170.0;

    test('four tiles: two rows of two, shrunk to 419 tall to fit, centred in the band', () {
      final r = ShareCardGeometry.tiles(4, top: top, bottom: bottom);
      // Used height 2·430 + 32 = 892 > 870: rows shrink to (870 − 32) / 2 = 419.
      expect(r, [
        const Rect.fromLTWH(72, 300, 452, 419),
        const Rect.fromLTWH(556, 300, 452, 419),
        const Rect.fromLTWH(72, 751, 452, 419),
        const Rect.fromLTWH(556, 751, 452, 419),
      ]);
    });

    test('three tiles: the last one centred on its own row', () {
      final r = ShareCardGeometry.tiles(3, top: top, bottom: bottom);
      expect(r[2].left, (1080 - 452) / 2);
      expect(r[2].top, r[0].bottom + 32);
    });

    test('one or two tiles keep 430 and sit in the middle of the band', () {
      final one = ShareCardGeometry.tiles(1, top: top, bottom: bottom).single;
      expect(one, const Rect.fromLTWH(314, 300 + (870 - 430) / 2, 452, 430));
      final two = ShareCardGeometry.tiles(2, top: top, bottom: bottom);
      expect(two.map((r) => r.top).toSet(), {300 + (870 - 430) / 2});
    });

    test('six tiles: three rows inside the band', () {
      final r = ShareCardGeometry.tiles(6, top: top, bottom: bottom);
      expect(r.first.top, top);
      expect(r.last.bottom, moreOrLessEquals(bottom));
      expect(r.last.height, moreOrLessEquals((870 - 64) / 3));
    });

    test('no items: no tiles', () {
      expect(ShareCardGeometry.tiles(0, top: top, bottom: bottom), isEmpty);
    });
  });
}
