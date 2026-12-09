import 'package:atlas_api/atlas_api.dart' as api;

import '../domain/upload_result.dart';
import '../domain/wardrobe_item.dart';
import '../domain/wardrobe_stats.dart';

/// The wardrobe's domain item for a generated API item. Values are copied
/// as they are: unknown catalog ids from a newer server stay, the images
/// keep the server's order, and nothing is defaulted.
WardrobeItem wardrobeItemOf(api.WardrobeItem i) => WardrobeItem(
  id: i.id,
  category: i.category,
  subcategory: i.subcategory,
  colors: i.colors.toList(),
  pattern: i.pattern,
  material: i.material,
  style: i.style,
  season: i.season.toList(),
  sleeveLength: i.sleeveLength,
  fit: i.fit,
  formality: i.formality,
  gender: i.gender,
  confidences: i.confidences.toMap(),
  correctionLog: [for (final c in i.correctionLog) Correction(field: c.field, from: c.from, to: c.to, at: c.at)],
  wasCorrected: i.wasCorrected,
  images: [for (final image in i.images) _imageOf(image)],
  primaryImage: switch (i.primaryImage) {
    final image? => _imageOf(image),
    null => null,
  },
  createdAt: i.createdAt,
  updatedAt: i.updatedAt,
);

ItemImage _imageOf(api.ImageObject o) => ItemImage(
  id: o.id,
  url: o.url,
  thumbnailUrl: o.thumbnailUrl,
  urlExpiresAt: o.urlExpiresAt,
  isPrimary: o.isPrimary,
  width: o.width,
  height: o.height,
);

/// The analysis the upload answered with (the contract's `detection`),
/// copied as it is.
ItemAnalysis itemAnalysisOf(api.Detection d) => ItemAnalysis(
  category: d.category,
  subcategory: d.subcategory,
  colors: d.colors.toList(),
  pattern: d.pattern,
  material: d.material,
  style: d.style,
  season: d.season.toList(),
  sleeveLength: d.sleeveLength,
  fit: d.fit,
  formality: d.formality,
  gender: d.gender,
  confidence: d.confidence.toMap(),
  mock: d.mock,
);

/// The statistics for a generated answer. A kind, tip or level a newer
/// server sends that this app does not know is left out rather than shown
/// as a raw id; a tip naming an unknown kind keeps its known kinds.
WardrobeStatistics wardrobeStatisticsOf(api.WardrobeStats s) => WardrobeStatistics(
  itemCount: s.itemCount,
  savedOutfitCount: s.savedOutfitCount,
  balanceMinItems: s.balanceMinItems,
  categories: [
    for (final c in s.categories)
      if (c.category != api.WardrobeStatsCategoryCategoryEnum.unknownDefaultOpenApi)
        CategoryCount(c.category.name, c.items),
  ],
  colors: [for (final c in s.colors) ColorCount(c.color, c.items)],
  season: SeasonReadiness(s.season.current.name, s.season.fittingItems, _kindsOf(s.season.missing)),
  balance: switch (s.balance) {
    final b? when _levelOf(b.level) != null => WardrobeBalance(
      score: b.score,
      level: _levelOf(b.level)!,
      keyKinds: b.parts.keyKinds,
      seasons: b.parts.seasons,
      baseColors: b.parts.baseColors,
      topsAndBottoms: b.parts.topsAndBottoms,
      tips: [
        for (final t in b.tips)
          if (_tipCodeOf(t.code) case final code?) StatsTip(code, _kindsOf(t.kinds)),
      ],
    ),
    _ => null,
  },
);

List<StatsKind> _kindsOf(Iterable<api.WardrobeStatsKind> kinds) => [for (final k in kinds) ?_kindOf(k)];

StatsKind? _kindOf(api.WardrobeStatsKind k) => switch (k) {
  api.WardrobeStatsKind.top => StatsKind.top,
  api.WardrobeStatsKind.bottom => StatsKind.bottom,
  api.WardrobeStatsKind.shoes => StatsKind.shoes,
  api.WardrobeStatsKind.outerwear => StatsKind.outerwear,
  _ => null,
};

BalanceLevel? _levelOf(api.WardrobeStatsBalanceLevelEnum l) => switch (l) {
  api.WardrobeStatsBalanceLevelEnum.excellent => BalanceLevel.excellent,
  api.WardrobeStatsBalanceLevelEnum.good => BalanceLevel.good,
  api.WardrobeStatsBalanceLevelEnum.fair => BalanceLevel.fair,
  api.WardrobeStatsBalanceLevelEnum.low => BalanceLevel.low,
  _ => null,
};

StatsTipCode? _tipCodeOf(api.WardrobeStatsTipCodeEnum c) => switch (c) {
  api.WardrobeStatsTipCodeEnum.addKind => StatsTipCode.addKind,
  api.WardrobeStatsTipCodeEnum.seasonGap => StatsTipCode.seasonGap,
  api.WardrobeStatsTipCodeEnum.fewBaseColors => StatsTipCode.fewBaseColors,
  api.WardrobeStatsTipCodeEnum.manyBaseColors => StatsTipCode.manyBaseColors,
  api.WardrobeStatsTipCodeEnum.manyTops => StatsTipCode.manyTops,
  api.WardrobeStatsTipCodeEnum.manyBottoms => StatsTipCode.manyBottoms,
  _ => null,
};
