import 'package:flutter/foundation.dart';

import '../../../core/catalog/wardrobe_labels.dart';
import '../../../core/l10n/l10n.dart';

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
    this.balanceLocked = false,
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

  /// The balance and its tips are Premium-only for this user (B11): then
  /// [balance] is null whatever the item count.
  final bool balanceLocked;

  /// [items] as a whole percent of every item (0 for an empty wardrobe).
  int shareOf(int items) => itemCount == 0 ? 0 : (items * 100 / itemCount).round();
}

/// The words of the statistics screen, in the app's language.
abstract final class StatsText {
  static AppLocalizations get _l => AppStrings.current;

  static String level(BalanceLevel level) => switch (level) {
    BalanceLevel.excellent => _l.statsLevelExcellent,
    BalanceLevel.good => _l.statsLevelGood,
    BalanceLevel.fair => _l.statsLevelFair,
    BalanceLevel.low => _l.statsLevelLow,
  };

  static String kind(StatsKind kind) => switch (kind) {
    StatsKind.top => _l.statsKindTop,
    StatsKind.bottom => _l.statsKindBottom,
    StatsKind.shoes => _l.statsKindShoes,
    StatsKind.outerwear => _l.statsKindOuterwear,
  };

  static String _kinds(List<StatsKind> kinds) => kinds.map(kind).join(', ');

  static String _capitalized(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  /// The season after "… mos" ("bahorga").
  static String _toSeason(String season) => switch (season) {
    'spring' => _l.seasonForSpring,
    'summer' => _l.seasonForSummer,
    'autumn' => _l.seasonForAutumn,
    'winter' => _l.seasonForWinter,
    _ => season,
  };

  static String tip(StatsTip tip, String season) => switch (tip.code) {
    StatsTipCode.addKind => _capitalized(_l.statsTipAddKind(_kinds(tip.kinds))),
    StatsTipCode.seasonGap => _l.statsTipSeasonGap(WardrobeLabels.season(season), _kinds(tip.kinds)),
    StatsTipCode.fewBaseColors => _l.statsTipFewBase,
    StatsTipCode.manyBaseColors => _l.statsTipManyBase,
    StatsTipCode.manyTops => _l.statsTipManyTops,
    StatsTipCode.manyBottoms => _l.statsTipManyBottoms,
  };

  static String seasonLine(SeasonReadiness s) => s.missing.isEmpty
      ? _l.statsSeasonReady(WardrobeLabels.season(s.current))
      : _l.statsSeasonMissing(_kinds(s.missing));

  static String fitting(SeasonReadiness s) => _l.statsFitting(s.fittingItems, _toSeason(s.current));
}
