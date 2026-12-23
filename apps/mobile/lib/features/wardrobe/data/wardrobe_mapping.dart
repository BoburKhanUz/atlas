import 'package:atlas_api/atlas_api.dart' as api;

import '../domain/wardrobe_item.dart';
import '../domain/wardrobe_stats.dart';
import '../domain/wardrobe_upload.dart';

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

/// The domain upload for a generated upload. A state a newer server sends
/// that this app does not know reads as analysing (the app keeps waiting);
/// an unknown reason reads as none.
WardrobeUpload wardrobeUploadOf(api.WardrobeUpload u) => WardrobeUpload(
  id: u.id,
  state: switch (u.state) {
    api.WardrobeUploadStateEnum.failed => UploadState.failed,
    api.WardrobeUploadStateEnum.rejected => UploadState.rejected,
    api.WardrobeUploadStateEnum.done => UploadState.done,
    _ => UploadState.analysing,
  },
  reason: switch (u.reason) {
    api.WardrobeUploadReasonEnum.aiUnavailable => UploadReason.aiUnavailable,
    api.WardrobeUploadReasonEnum.multipleGarments => UploadReason.multipleGarments,
    api.WardrobeUploadReasonEnum.noGarment => UploadReason.noGarment,
    api.WardrobeUploadReasonEnum.unclear => UploadReason.unclear,
    api.WardrobeUploadReasonEnum.imageRejected => UploadReason.imageRejected,
    _ => null,
  },
  message: u.message,
  image: _imageOf(u.image),
  createdAt: u.createdAt,
);

/// The statistics for a generated answer. A kind, tip, level or season a
/// newer server sends that this app does not know is left out rather than
/// shown as a raw id: a tip naming an unknown kind keeps its known kinds and
/// is left out without one; an unknown level keeps the score without its
/// word; an unknown season leaves out the season and its tip.
WardrobeStatistics wardrobeStatisticsOf(api.WardrobeStats s) {
  final season = _seasonOf(s.season.current);
  return WardrobeStatistics(
    itemCount: s.itemCount,
    savedOutfitCount: s.savedOutfitCount,
    balanceMinItems: s.balanceMinItems,
    categories: [
      for (final c in s.categories)
        if (c.category != api.WardrobeStatsCategoryCategoryEnum.unknownDefaultOpenApi)
          CategoryCount(c.category.name, c.items),
    ],
    colors: [for (final c in s.colors) ColorCount(c.color, c.items)],
    season: season == null ? null : SeasonReadiness(season, s.season.fittingItems, _kindsOf(s.season.missing)),
    balance: switch (s.balance) {
      final b? => WardrobeBalance(
        score: b.score,
        level: _levelOf(b.level),
        keyKinds: b.parts.keyKinds,
        seasons: b.parts.seasons,
        baseColors: b.parts.baseColors,
        topsAndBottoms: b.parts.topsAndBottoms,
        tips: [for (final t in b.tips) ?_tipOf(t, seasonKnown: season != null)],
      ),
      null => null,
    },
    balanceLocked: s.balanceLocked ?? false,
  );
}

String? _seasonOf(api.WardrobeStatsSeasonCurrentEnum s) =>
    s == api.WardrobeStatsSeasonCurrentEnum.unknownDefaultOpenApi ? null : s.name;

/// A tip as this app shows it; null when it cannot be shown whole.
StatsTip? _tipOf(api.WardrobeStatsTip t, {required bool seasonKnown}) {
  final code = _tipCodeOf(t.code);
  final kinds = _kindsOf(t.kinds);
  return switch (code) {
    null => null,
    StatsTipCode.addKind when kinds.isEmpty => null,
    StatsTipCode.seasonGap when kinds.isEmpty || !seasonKnown => null,
    _ => StatsTip(code, kinds),
  };
}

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
