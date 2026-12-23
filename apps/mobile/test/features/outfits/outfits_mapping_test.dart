import 'dart:convert';

import 'package:atlas_mobile/features/outfits/data/outfits_repository.dart';
import 'package:atlas_mobile/features/outfits/domain/outfit.dart';
import 'package:atlas_mobile/features/outfits/domain/outfit_candidate.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';

/// The outfits repository maps the API's bodies to the outfit domain
/// models. Expected values are written out by hand from the bodies here.
void main() {
  late SessionHarness h;
  late OutfitsRepository repo;

  setUp(() async {
    h = SessionHarness(stored: pair(1));
    await h.session.restore();
    repo = OutfitsRepository(h.client);
  });

  const factors = {
    'weather': 0.9,
    'color': 0.8,
    'occasion': 0.7,
    'style': 0.6,
    'season': 0.8,
    'balance': 0.7,
    'preference': 0.5,
    'feedback': 0.5,
  };

  Map<String, Object?> generatedItem({
    required String id,
    String role = 'top',
    String layeringRole = 'top',
    String category = 'shirt',
    String? subcategory = 'tshirt',
    String? imageUrl,
  }) => {
    'id': id,
    'role': role,
    'layeringRole': layeringRole,
    'category': category,
    'subcategory': subcategory,
    'colors': ['white'],
    'style': 'casual',
    'material': null,
    'season': ['summer'],
    'imageUrl': imageUrl,
  };

  group('generate', () {
    test('every field', () async {
      h.backend.script(P.generate, [
        JsonReply(200, {
          'outfits': [
            {
              'tempId': 't1',
              'score': 86.7,
              'factors': factors,
              'reasons': ['weather', 'occasion'],
              'reasonLabels': ['Ob-havoga mos', 'Tadbirga mos'],
              'contrastLevel': 'high',
              'items': [
                generatedItem(
                  id: 'coat1',
                  layeringRole: 'outerwear',
                  category: 'outerwear',
                  subcategory: 'coat',
                  imageUrl: '/m/coat1.webp?sig=a',
                ),
                generatedItem(
                  id: 'boot1',
                  role: 'shoes',
                  layeringRole: 'footwear',
                  category: 'shoes',
                  subcategory: 'boots',
                  imageUrl: '/m/boot1.webp?sig=b',
                ),
              ],
              'explanation': 'Salqin kun uchun palto.',
            },
          ],
          'weatherUsed': {
            'temperature': 8,
            'feelsLike': 5.5,
            'condition': 'rain',
            'precipitationProbability': 70,
            'humidity': 85,
            'windSpeed': 14,
            'uvIndex': 1,
          },
          'occasion': 'work',
          'wardrobeItemCount': 12,
          'pickId': 'p1',
          'message': 'Uchta variant.',
        }),
      ]);
      expect(
        await repo.generate(seed: 1),
        const GeneratedOutfits(
          outfits: [
            OutfitCandidate(
              tempId: 't1',
              score: 86.7,
              reasons: ['weather', 'occasion'],
              reasonLabels: ['Ob-havoga mos', 'Tadbirga mos'],
              explanation: 'Salqin kun uchun palto.',
              items: [
                CandidateItem(
                  id: 'coat1',
                  role: 'top',
                  layeringRole: 'outerwear',
                  category: 'outerwear',
                  subcategory: 'coat',
                  imageUrl: '/m/coat1.webp?sig=a',
                ),
                CandidateItem(
                  id: 'boot1',
                  role: 'shoes',
                  layeringRole: 'footwear',
                  category: 'shoes',
                  subcategory: 'boots',
                  imageUrl: '/m/boot1.webp?sig=b',
                ),
              ],
            ),
          ],
          weatherUsed: (
            temperature: 8,
            feelsLike: 5.5,
            condition: 'rain',
            precipitationProbability: 70,
            humidity: 85,
            windSpeed: 14,
            uvIndex: 1,
          ),
          occasion: 'work',
          wardrobeItemCount: 12,
          pickId: 'p1',
          message: 'Uchta variant.',
        ),
      );
    });

    test('nulls: no weather, occasion, explanation, image or subcategory; no labels', () async {
      h.backend.script(P.generate, [
        JsonReply(200, {
          'outfits': [
            {
              'tempId': 't9',
              'score': 40,
              'factors': factors,
              'reasons': <String>[],
              'reasonLabels': <String>[],
              'contrastLevel': 'low',
              'items': [generatedItem(id: 'top1', subcategory: null)],
              'explanation': null,
            },
          ],
          'weatherUsed': null,
          'occasion': null,
          'wardrobeItemCount': 1,
          'pickId': null,
        }),
      ]);
      final r = await repo.generate(seed: 1);
      expect(
        r,
        const GeneratedOutfits(
          outfits: [
            OutfitCandidate(
              tempId: 't9',
              score: 40,
              reasons: [],
              reasonLabels: [],
              explanation: null,
              items: [
                CandidateItem(
                  id: 'top1',
                  role: 'top',
                  layeringRole: 'top',
                  category: 'shirt',
                  subcategory: null,
                  imageUrl: null,
                ),
              ],
            ),
          ],
          weatherUsed: null,
          occasion: null,
          wardrobeItemCount: 1,
        ),
      );
      expect(r.pickId, isNull);
      expect(r.message, isNull);
    });

    test('values from a newer server: an unknown occasion is kept; an unknown layering role is read as the '
        'generated client names it; an unknown contrast level does not stop the answer', () async {
      h.backend.script(P.generate, [
        JsonReply(200, {
          'outfits': [
            {
              'tempId': 't1',
              'score': 70,
              'factors': factors,
              'reasons': ['monsoon_ready'],
              'reasonLabels': ['Musson uchun'],
              'contrastLevel': 'extreme',
              'items': [generatedItem(id: 'scarf1', role: 'accessory', layeringRole: 'neckwear', category: 'scarf')],
              'explanation': null,
            },
          ],
          'weatherUsed': null,
          'occasion': 'festival',
          'wardrobeItemCount': 3,
          'pickId': null,
        }),
      ]);
      final r = await repo.generate(seed: 1);
      expect(r.occasion, 'festival');
      final c = r.outfits.single;
      expect(c.reasons, ['monsoon_ready']);
      expect(readableReasons(c), ['Musson uchun']);
      expect(c.items.single.role, 'accessory');
      expect(c.items.single.category, 'scarf');
      expect(c.items.single.layeringRole, 'unknownDefaultOpenApi');
    });
  });

  group('list', () {
    Future<List<OutfitSummary>> list(List<Map<String, Object?>> outfits) async {
      h.backend.script(P.outfits, [
        JsonReply(200, {'outfits': outfits}),
      ]);
      return (await repo.list(savedOnly: false)).outfits;
    }

    test('every field', () async {
      final outfits = await list([
        {
          'id': 'o1',
          'name': 'Juma ofis',
          'occasion': 'work',
          'score': 86,
          'reasons': ['Ob-havoga mos'],
          'explanation': 'Salqin kun.',
          'isSaved': true,
          'weatherSnapshot': {'temperature': 12.5, 'condition': 'rain', 'humidity': 80},
          'createdAt': '2026-10-05T10:00:00.000Z',
          'items': [
            {
              'id': 'top1',
              'role': 'top',
              'category': 'shirt',
              'subcategory': 'tshirt',
              'colors': ['white'],
              'style': 'casual',
              'material': null,
              'season': ['summer'],
              'image': {
                'id': 'img-top1',
                'url': '/m/top1.webp?sig=d',
                'thumbnailUrl': '/m/top1_thumb.webp?sig=t',
                'urlExpiresAt': '2100-01-01T00:00:00.000Z',
                'isPrimary': true,
                'width': 1200,
                'height': 1600,
              },
            },
          ],
        },
      ]);
      expect(outfits, [
        OutfitSummary(
          id: 'o1',
          name: 'Juma ofis',
          occasion: 'work',
          score: 86,
          reasons: const ['Ob-havoga mos'],
          explanation: 'Salqin kun.',
          isSaved: true,
          weatherSnapshot: const WeatherSnapshot(temperature: 12.5, condition: 'rain'),
          createdAt: DateTime.utc(2026, 10, 5, 10),
          items: [
            OutfitSummaryItem(
              id: 'top1',
              role: 'top',
              image: OutfitImage(
                id: 'img-top1',
                url: '/m/top1.webp?sig=d',
                thumbnailUrl: '/m/top1_thumb.webp?sig=t',
                urlExpiresAt: DateTime.utc(2100),
                isPrimary: true,
              ),
            ),
          ],
        ),
      ]);
    });

    test('nulls: no name, occasion, score, explanation, role, image or weather', () async {
      final outfits = await list([
        {
          'id': 'o2',
          'name': null,
          'occasion': null,
          'score': null,
          'reasons': <String>[],
          'explanation': null,
          'isSaved': false,
          'weatherSnapshot': <String, Object?>{},
          'createdAt': '2026-10-06T08:30:00.000Z',
          'items': [
            {
              'id': 'shoe1',
              'role': null,
              'category': 'shoes',
              'subcategory': null,
              'colors': <String>[],
              'style': null,
              'material': null,
              'season': <String>[],
              'image': null,
            },
          ],
        },
      ]);
      expect(outfits, [
        OutfitSummary(
          id: 'o2',
          name: null,
          occasion: null,
          score: null,
          reasons: const [],
          explanation: null,
          isSaved: false,
          weatherSnapshot: const WeatherSnapshot(),
          createdAt: DateTime.utc(2026, 10, 6, 8, 30),
          items: const [OutfitSummaryItem(id: 'shoe1', role: null, image: null)],
        ),
      ]);
    });

    test('values from a newer server are kept as they are; a snapshot value of another type is ignored', () async {
      final outfits = await list([
        {
          'id': 'o3',
          'name': null,
          'occasion': 'festival',
          'score': 50,
          'reasons': <String>[],
          'explanation': null,
          'isSaved': true,
          'weatherSnapshot': {'temperature': 'warm', 'condition': 'hail'},
          'createdAt': '2026-10-05T10:00:00.000Z',
          'items': [
            {
              'id': 'scarf1',
              'role': 'neckwear',
              'category': 'scarf',
              'subcategory': null,
              'colors': <String>[],
              'style': null,
              'material': null,
              'season': <String>[],
              'image': {
                'id': 'img-scarf1',
                'url': '/m/scarf1.webp?sig=d',
                'thumbnailUrl': null,
                'urlExpiresAt': '2100-01-01T00:00:00.000Z',
                'isPrimary': false,
                'width': null,
                'height': null,
              },
            },
          ],
        },
      ]);
      final o = outfits.single;
      expect(o.occasion, 'festival');
      expect(o.weatherSnapshot, const WeatherSnapshot(condition: 'hail'));
      expect(
        o.items.single,
        OutfitSummaryItem(
          id: 'scarf1',
          role: 'neckwear',
          image: OutfitImage(
            id: 'img-scarf1',
            url: '/m/scarf1.webp?sig=d',
            thumbnailUrl: null,
            urlExpiresAt: DateTime.utc(2100),
            isPrimary: false,
          ),
        ),
      );
    });
  });

  group('detail', () {
    test('every field', () async {
      h.backend.script('${P.outfits}/o1', [
        JsonReply(200, {
          'outfit': {
            'id': 'o1',
            'name': 'Juma ofis',
            'occasion': 'work',
            'score': 82,
            'explanation': 'Bugun salqin.',
            'isSaved': true,
            'createdAt': '2026-10-05T10:00:00.000Z',
            'updatedAt': '2026-10-05T11:00:00.000Z',
            'reasons': ['Ob-havoga mos', 'Ranglar uyg‘un'],
            'weatherSnapshot': {'temperature': -3, 'condition': 'snow'},
            'explanationByStylist': true,
            'reported': true,
            'items': [
              {
                'id': 'oi1',
                'role': 'top',
                'wardrobeItemId': 'top1',
                'item': {
                  'id': 'top1',
                  'category': 'shirt',
                  'subcategory': 'tshirt',
                  'colors': ['white', 'navy'],
                  'style': 'casual',
                  'material': 'cotton',
                  'season': ['summer'],
                  'images': [
                    {
                      'id': 'img-a',
                      'url': '/m/a.webp?sig=1',
                      'thumbnailUrl': '/m/a_thumb.webp?sig=2',
                      'urlExpiresAt': '2100-01-01T00:00:00.000Z',
                      'isPrimary': false,
                      'width': 1200,
                      'height': 1600,
                    },
                    {
                      'id': 'img-b',
                      'url': '/m/b.webp?sig=3',
                      'thumbnailUrl': null,
                      'urlExpiresAt': '2100-01-02T00:00:00.000Z',
                      'isPrimary': true,
                      'width': null,
                      'height': null,
                    },
                  ],
                },
              },
            ],
          },
        }),
      ]);
      expect(
        await repo.get('o1'),
        OutfitDetail(
          id: 'o1',
          name: 'Juma ofis',
          occasion: 'work',
          score: 82,
          explanation: 'Bugun salqin.',
          explanationByStylist: true,
          reported: true,
          isSaved: true,
          createdAt: DateTime.utc(2026, 10, 5, 10),
          updatedAt: DateTime.utc(2026, 10, 5, 11),
          reasons: const ['Ob-havoga mos', 'Ranglar uyg‘un'],
          weatherSnapshot: const WeatherSnapshot(temperature: -3, condition: 'snow'),
          items: [
            OutfitDetailItem(
              id: 'oi1',
              role: 'top',
              wardrobeItemId: 'top1',
              item: OutfitWardrobeItem(
                id: 'top1',
                category: 'shirt',
                subcategory: 'tshirt',
                colors: const ['white', 'navy'],
                images: [
                  OutfitImage(
                    id: 'img-a',
                    url: '/m/a.webp?sig=1',
                    thumbnailUrl: '/m/a_thumb.webp?sig=2',
                    urlExpiresAt: DateTime.utc(2100),
                    isPrimary: false,
                  ),
                  OutfitImage(
                    id: 'img-b',
                    url: '/m/b.webp?sig=3',
                    thumbnailUrl: null,
                    urlExpiresAt: DateTime.utc(2100, 1, 2),
                    isPrimary: true,
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    });

    test('nulls; an unknown occasion and role are kept as they are', () async {
      h.backend.script('${P.outfits}/o2', [
        JsonReply(200, {
          'outfit': {
            'id': 'o2',
            'name': null,
            'occasion': 'festival',
            'score': null,
            'explanation': null,
            'isSaved': false,
            'createdAt': '2026-10-05T10:00:00.000Z',
            'updatedAt': '2026-10-05T10:00:00.000Z',
            'reasons': <String>[],
            'weatherSnapshot': <String, Object?>{},
            'explanationByStylist': false,
            'reported': false,
            'items': [
              {
                'id': 'oi2',
                'role': null,
                'wardrobeItemId': 'bag1',
                'item': {
                  'id': 'bag1',
                  'category': 'bag',
                  'subcategory': null,
                  'colors': <String>[],
                  'style': null,
                  'material': null,
                  'season': <String>[],
                  'images': <Object>[],
                },
              },
              {
                'id': 'oi3',
                'role': 'neckwear',
                'wardrobeItemId': 'scarf1',
                'item': {
                  'id': 'scarf1',
                  'category': 'scarf',
                  'subcategory': null,
                  'colors': <String>[],
                  'style': null,
                  'material': null,
                  'season': <String>[],
                  'images': <Object>[],
                },
              },
            ],
          },
        }),
      ]);
      expect(
        await repo.get('o2'),
        OutfitDetail(
          id: 'o2',
          name: null,
          occasion: 'festival',
          score: null,
          explanation: null,
          isSaved: false,
          createdAt: DateTime.utc(2026, 10, 5, 10),
          updatedAt: DateTime.utc(2026, 10, 5, 10),
          reasons: const [],
          weatherSnapshot: const WeatherSnapshot(),
          items: const [
            OutfitDetailItem(
              id: 'oi2',
              role: null,
              wardrobeItemId: 'bag1',
              item: OutfitWardrobeItem(id: 'bag1', category: 'bag', subcategory: null, colors: [], images: []),
            ),
            OutfitDetailItem(
              id: 'oi3',
              role: 'neckwear',
              wardrobeItemId: 'scarf1',
              item: OutfitWardrobeItem(id: 'scarf1', category: 'scarf', subcategory: null, colors: [], images: []),
            ),
          ],
        ),
      );
    });
  });

  test('rename and save answer with the outfit\'s name, saved flag and time of change', () async {
    h.backend.handlers['${P.outfits}/o1'] = (r) {
      final body = jsonDecode(r.bodyText) as Map<String, Object?>;
      return JsonReply(200, {
        'outfit': {
          'id': 'o1',
          'name': body['name'],
          'occasion': 'work',
          'score': 82,
          'explanation': null,
          'isSaved': body['isSaved'] ?? true,
          'createdAt': '2026-10-05T10:00:00.000Z',
          'updatedAt': '2026-10-05T11:30:00.000Z',
        },
      });
    };
    expect(
      await repo.rename('o1', 'Juma'),
      OutfitUpdate(id: 'o1', name: 'Juma', isSaved: true, updatedAt: DateTime.utc(2026, 10, 5, 11, 30)),
    );
    expect(
      await repo.setSaved('o1', saved: false),
      OutfitUpdate(id: 'o1', name: null, isSaved: false, updatedAt: DateTime.utc(2026, 10, 5, 11, 30)),
    );
    expect(h.backend.to('${P.outfits}/o1').map((r) => jsonDecode(r.bodyText)), [
      {'name': 'Juma'},
      {'isSaved': false},
    ]);
  });

  group('saving a candidate', () {
    const candidate = OutfitCandidate(
      tempId: 't1',
      score: 77.6,
      reasons: ['weather', 'style_match'],
      reasonLabels: [],
      explanation: 'Qulay.',
      items: [
        CandidateItem(
          id: 'a',
          role: 'top',
          layeringRole: 'dress',
          category: 'dress',
          subcategory: null,
          imageUrl: null,
        ),
        CandidateItem(
          id: 'b',
          role: 'shoes',
          layeringRole: 'footwear',
          category: 'shoes',
          subcategory: null,
          imageUrl: null,
        ),
      ],
    );

    test('what is stored: legacy roles, the codes when there are no labels; an unknown occasion is not', () {
      expect(
        newOutfitOf(candidate, occasion: 'festival', weatherUsed: null, isSaved: false),
        const NewOutfit(
          items: [(itemId: 'a', role: 'top'), (itemId: 'b', role: 'shoes')],
          occasion: null,
          weather: null,
          score: 77.6,
          reasons: ['weather', 'style_match'],
          explanation: 'Qulay.',
          isSaved: false,
        ),
      );
      expect(newOutfitOf(candidate, occasion: 'travel', weatherUsed: null, isSaved: true).occasion, 'travel');
    });

    test('a null field is not sent', () async {
      h.backend.script(P.outfits, [
        JsonReply(201, {
          'outfit': {
            'id': 'o9',
            'name': null,
            'occasion': null,
            'score': null,
            'explanation': null,
            'isSaved': false,
            'createdAt': '2026-10-05T10:00:00.000Z',
            'updatedAt': '2026-10-05T10:00:00.000Z',
            'items': [
              {'id': 'oi1', 'wardrobeItemId': 'a', 'role': 'top'},
            ],
          },
        }),
      ]);
      expect(await repo.save(const NewOutfit(items: [(itemId: 'a', role: 'top')])), 'o9');
      expect(jsonDecode(h.backend.to(P.outfits).single.bodyText), {
        'items': [
          {'itemId': 'a', 'role': 'top'},
        ],
      });
    });
  });
}
