import 'package:flutter/foundation.dart';

import '../../../core/catalog/wardrobe_labels.dart';

/// The kinds of clothes the balance checks (docs/plan/G1.md): a top is a
/// shirt or a dress, a bottom is pants or a dress.
enum StatsKind { top, bottom, shoes, outerwear }

enum BalanceLevel { excellent, good, fair, low }

enum StatsTipCode { addKind, seasonGap, fewBaseColors, manyBaseColors, manyTops, manyBottoms }

@immutable
final class StatsTip {
  const StatsTip(this.code, this.kinds);
  final StatsTipCode code;
  final List<StatsKind> kinds;

  @override
  bool operator ==(Object other) => other is StatsTip && other.code == code && listEquals(other.kinds, kinds);

  @override
  int get hashCode => Object.hash(code, Object.hashAll(kinds));

  @override
  String toString() => 'StatsTip($code, $kinds)';
}

final class CategoryCount {
  const CategoryCount(this.category, this.items);
  final String category;
  final int items;
}

final class ColorCount {
  const ColorCount(this.color, this.items);
  final String color;
  final int items;
}

/// The current Tashkent season and whether the wardrobe has its key kinds.
final class SeasonReadiness {
  const SeasonReadiness(this.current, this.fittingItems, this.missing);

  /// spring, summer, autumn or winter.
  final String current;
  final int fittingItems;
  final List<StatsKind> missing;
}

/// The wardrobe balance score (0–100) and its four parts.
final class WardrobeBalance {
  const WardrobeBalance({
    required this.score,
    required this.level,
    required this.keyKinds,
    required this.seasons,
    required this.baseColors,
    required this.topsAndBottoms,
    required this.tips,
  });

  final int score;

  /// Null for a level a newer server sends that this app does not know.
  final BalanceLevel? level;
  final int keyKinds;
  final int seasons;
  final int baseColors;
  final int topsAndBottoms;
  final List<StatsTip> tips;
}

/// GET /api/v1/wardrobe/stats in the wardrobe's own terms.
final class WardrobeStatistics {
  const WardrobeStatistics({
    required this.itemCount,
    required this.savedOutfitCount,
    required this.balanceMinItems,
    required this.categories,
    required this.colors,
    required this.season,
    required this.balance,
  });

  final int itemCount;
  final int savedOutfitCount;

  /// The fewest items the server scores; [balance] is null below it.
  final int balanceMinItems;

  /// Every category in catalogue order, empty ones included.
  final List<CategoryCount> categories;

  /// The most frequent main colours first.
  final List<ColorCount> colors;

  /// Null for a season a newer server sends that this app does not know
  /// (then no tip names a season either).
  final SeasonReadiness? season;
  final WardrobeBalance? balance;

  /// [items] as a whole percent of every item (0 for an empty wardrobe).
  int shareOf(int items) => itemCount == 0 ? 0 : (items * 100 / itemCount).round();
}

/// The Uzbek words of the statistics screen.
abstract final class StatsText {
  static String level(BalanceLevel level) => switch (level) {
    BalanceLevel.excellent => 'A’lo',
    BalanceLevel.good => 'Yaxshi',
    BalanceLevel.fair => 'O‘rtacha',
    BalanceLevel.low => 'Kam',
  };

  static String kind(StatsKind kind) => switch (kind) {
    StatsKind.top => 'ko‘ylak yoki futbolka',
    StatsKind.bottom => 'shim',
    StatsKind.shoes => 'poyabzal',
    StatsKind.outerwear => 'kurtka yoki palto',
  };

  static String _kinds(List<StatsKind> kinds) => kinds.map(kind).join(', ');

  static String _capitalized(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  static const _toSeason = {'spring': 'bahorga', 'summer': 'yozga', 'autumn': 'kuzga', 'winter': 'qishga'};

  static String tip(StatsTip tip, String season) => switch (tip.code) {
    StatsTipCode.addKind => '${_capitalized(_kinds(tip.kinds))} qo‘shing',
    StatsTipCode.seasonGap => '${WardrobeLabels.season(season)} uchun yetishmayapti: ${_kinds(tip.kinds)}',
    StatsTipCode.fewBaseColors =>
      'Oq, qora, kulrang yoki bej kiyim qo‘shing: ular boshqa ranglar bilan oson mos tushadi',
    StatsTipCode.manyBaseColors => 'Bir-ikkita yorqin rangli kiyim qo‘shing: obrazlar jonliroq chiqadi',
    StatsTipCode.manyTops => 'Ko‘ylaklar shimlardan ancha ko‘p: yana bir-ikkita shim qo‘shing',
    StatsTipCode.manyBottoms => 'Shimlar ko‘ylaklardan ko‘p: yana ko‘ylak yoki futbolka qo‘shing',
  };

  static String seasonLine(SeasonReadiness s) => s.missing.isEmpty
      ? '${WardrobeLabels.season(s.current)} uchun asosiy kiyimlar bor'
      : 'Yetishmayapti: ${_kinds(s.missing)}';

  static String fitting(SeasonReadiness s) => '${s.fittingItems} ta kiyim ${_toSeason[s.current] ?? s.current} mos';
}
