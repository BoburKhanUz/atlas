import 'package:atlas_mobile/features/wardrobe/data/wardrobe_repository.dart';
import 'package:atlas_mobile/features/wardrobe/domain/wardrobe_stats.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';

/// GET /api/v1/wardrobe/stats as docs/plan/G1.md's worked example answers it.
Map<String, Object?> statsJson({bool withBalance = true, int itemCount = 6}) => {
  'stats': {
    'itemCount': itemCount,
    'savedOutfitCount': 2,
    'balanceMinItems': 5,
    'categories': [
      {'category': 'outerwear', 'items': 1},
      {'category': 'shirt', 'items': 1},
      {'category': 'pants', 'items': 1},
      {'category': 'dress', 'items': 1},
      {'category': 'shoes', 'items': 1},
      {'category': 'bag', 'items': 1},
      {'category': 'accessory', 'items': 0},
    ],
    'colors': [
      {'color': 'white', 'items': 1},
      {'color': 'black', 'items': 1},
      {'color': 'beige', 'items': 1},
      {'color': 'navy', 'items': 1},
      {'color': 'red', 'items': 1},
    ],
    'season': {
      'current': 'winter',
      'fittingItems': 5,
      'missing': ['shoes'],
    },
    'balance': withBalance
        ? {
            'score': 85,
            'level': 'excellent',
            'parts': {'keyKinds': 40, 'seasons': 5, 'baseColors': 20, 'topsAndBottoms': 20},
            'tips': [
              {
                'code': 'season_gap',
                'kinds': ['shoes'],
              },
            ],
          }
        : null,
  },
};

void main() {
  group('the repository', () {
    test('maps the answer to the statistics, by hand', () async {
      final h = SessionHarness(stored: pair(1));
      await h.session.restore();
      h.backend.script(P.wardrobeStats, [JsonReply(200, statsJson())]);
      final stats = await WardrobeRepository(h.client).stats();

      expect(stats.itemCount, 6);
      expect(stats.savedOutfitCount, 2);
      expect(stats.balanceMinItems, 5);
      expect(stats.categories.map((c) => (c.category, c.items)), [
        ('outerwear', 1),
        ('shirt', 1),
        ('pants', 1),
        ('dress', 1),
        ('shoes', 1),
        ('bag', 1),
        ('accessory', 0),
      ]);
      expect(stats.colors.map((c) => (c.color, c.items)), [
        ('white', 1),
        ('black', 1),
        ('beige', 1),
        ('navy', 1),
        ('red', 1),
      ]);
      expect(stats.season!.current, 'winter');
      expect(stats.season!.fittingItems, 5);
      expect(stats.season!.missing, [StatsKind.shoes]);
      final b = stats.balance!;
      expect(b.score, 85);
      expect(b.level, BalanceLevel.excellent);
      expect((b.keyKinds, b.seasons, b.baseColors, b.topsAndBottoms), (40, 5, 20, 20));
      expect(b.tips, [
        const StatsTip(StatsTipCode.seasonGap, [StatsKind.shoes]),
      ]);
      expect(h.backend.calls(P.wardrobeStats), 1);
    });

    test('no balance below the minimum', () async {
      final h = SessionHarness(stored: pair(1));
      await h.session.restore();
      h.backend.script(P.wardrobeStats, [JsonReply(200, statsJson(withBalance: false, itemCount: 3))]);
      final stats = await WardrobeRepository(h.client).stats();
      expect(stats.balance, isNull);
      expect(stats.itemCount, 3);
    });

    test('the balance locked (B11): no balance, said so; an answer without the field reads as unlocked', () async {
      final h = SessionHarness(stored: pair(1));
      await h.session.restore();
      final locked = statsJson(withBalance: false, itemCount: 40);
      (locked['stats']! as Map<String, Object?>)['balanceLocked'] = true;
      h.backend.script(P.wardrobeStats, [JsonReply(200, locked), JsonReply(200, statsJson())]);
      final first = await WardrobeRepository(h.client).stats();
      expect((first.balance, first.balanceLocked, first.itemCount), (null, true, 40));
      final second = await WardrobeRepository(h.client).stats();
      expect(second.balanceLocked, isFalse);
      expect(second.balance, isNotNull);
    });

    test('a tip or a kind a newer server sends is left out, not shown raw', () async {
      final h = SessionHarness(stored: pair(1));
      await h.session.restore();
      final body = statsJson();
      final s = body['stats']! as Map<String, Object?>;
      (s['season']! as Map<String, Object?>)['missing'] = ['shoes', 'gloves'];
      (s['balance']! as Map<String, Object?>)['tips'] = [
        {'code': 'add_scarf', 'kinds': <String>[]},
        {
          'code': 'add_kind',
          'kinds': ['outerwear'],
        },
      ];
      h.backend.script(P.wardrobeStats, [JsonReply(200, body)]);
      final stats = await WardrobeRepository(h.client).stats();
      expect(stats.season!.missing, [StatsKind.shoes]);
      expect(stats.balance!.tips, [
        const StatsTip(StatsTipCode.addKind, [StatsKind.outerwear]),
      ]);
    });

    test('a tip left with no kind this app knows is left out, not shown without its kind', () async {
      final h = SessionHarness(stored: pair(1));
      await h.session.restore();
      final body = statsJson();
      (((body['stats']! as Map)['balance']! as Map))['tips'] = [
        {
          'code': 'add_kind',
          'kinds': ['gloves'],
        },
        {
          'code': 'season_gap',
          'kinds': ['gloves'],
        },
        {'code': 'few_base_colors', 'kinds': <String>[]},
      ];
      h.backend.script(P.wardrobeStats, [JsonReply(200, body)]);
      final stats = await WardrobeRepository(h.client).stats();
      expect(stats.balance!.tips, [const StatsTip(StatsTipCode.fewBaseColors, [])]);
    });

    test('a level this app does not know keeps the score, without a level', () async {
      final h = SessionHarness(stored: pair(1));
      await h.session.restore();
      final body = statsJson();
      (((body['stats']! as Map)['balance']! as Map))['level'] = 'legendary';
      h.backend.script(P.wardrobeStats, [JsonReply(200, body)]);
      final stats = await WardrobeRepository(h.client).stats();
      expect(stats.balance!.score, 85);
      expect(stats.balance!.level, isNull);
      expect(stats.balance!.tips, [
        const StatsTip(StatsTipCode.seasonGap, [StatsKind.shoes]),
      ]);
    });

    test('a season this app does not know: no season and no season tip', () async {
      final h = SessionHarness(stored: pair(1));
      await h.session.restore();
      final body = statsJson();
      ((body['stats']! as Map)['season']! as Map)['current'] = 'monsoon';
      h.backend.script(P.wardrobeStats, [JsonReply(200, body)]);
      final stats = await WardrobeRepository(h.client).stats();
      expect(stats.season, isNull);
      expect(stats.balance!.tips, isEmpty);
    });
  });

  group('the words', () {
    test('each tip', () {
      String tip(StatsTipCode code, [List<StatsKind> kinds = const []]) =>
          StatsText.tip(StatsTip(code, kinds), 'winter');
      expect(tip(StatsTipCode.addKind, [StatsKind.top]), 'Ko‘ylak yoki futbolka qo‘shing');
      expect(tip(StatsTipCode.addKind, [StatsKind.bottom]), 'Shim qo‘shing');
      expect(tip(StatsTipCode.addKind, [StatsKind.shoes]), 'Poyabzal qo‘shing');
      expect(tip(StatsTipCode.addKind, [StatsKind.outerwear]), 'Kurtka yoki palto qo‘shing');
      expect(
        tip(StatsTipCode.seasonGap, [StatsKind.shoes, StatsKind.outerwear]),
        'Qish uchun yetishmayapti: poyabzal, kurtka yoki palto',
      );
      expect(
        tip(StatsTipCode.fewBaseColors),
        'Oq, qora, kulrang yoki bej kiyim qo‘shing: ular boshqa ranglar bilan oson mos tushadi',
      );
      expect(tip(StatsTipCode.manyBaseColors), 'Bir-ikkita yorqin rangli kiyim qo‘shing: obrazlar jonliroq chiqadi');
      expect(tip(StatsTipCode.manyTops), 'Ko‘ylaklar shimlardan ancha ko‘p: yana bir-ikkita shim qo‘shing');
      expect(tip(StatsTipCode.manyBottoms), 'Shimlar ko‘ylaklardan ko‘p: yana ko‘ylak yoki futbolka qo‘shing');
    });

    test('levels, parts and the season line', () {
      expect(BalanceLevel.values.map(StatsText.level), ['A’lo', 'Yaxshi', 'O‘rtacha', 'Kam']);
      expect(StatsText.seasonLine(const SeasonReadiness('winter', 5, [])), 'Qish uchun asosiy kiyimlar bor');
      expect(
        StatsText.seasonLine(const SeasonReadiness('summer', 0, [StatsKind.top, StatsKind.bottom, StatsKind.shoes])),
        'Yetishmayapti: ko‘ylak yoki futbolka, shim, poyabzal',
      );
      expect(StatsText.fitting(const SeasonReadiness('autumn', 7, [])), '7 ta kiyim kuzga mos');
    });

    test('a share is a whole percent of every item', () {
      WardrobeStatistics withItems(int n) => WardrobeStatistics(
        itemCount: n,
        savedOutfitCount: 0,
        balanceMinItems: 5,
        categories: const [],
        colors: const [],
        season: const SeasonReadiness('winter', 0, []),
        balance: null,
      );
      expect(withItems(3).shareOf(1), 33);
      expect(withItems(3).shareOf(2), 67);
      expect(withItems(3).shareOf(3), 100);
      expect(withItems(0).shareOf(0), 0);
    });
  });
}
