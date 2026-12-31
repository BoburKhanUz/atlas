import 'package:atlas_api/atlas_api.dart' as api;

import '../../../core/media/item_thumbnail.dart';
import '../../../core/widgets/signed_image.dart';
import '../domain/purchase_check.dart';

/// Below this confidence an attribute asks to be checked (the contract's
/// rule for a check's `confidences`).
const _sure = 0.6;

/// The domain check for a generated one. What a newer server sends that this
/// app does not know: a state reads as analysing (the app keeps waiting), a
/// verdict as "think it over" with the server's own words, and an unknown
/// piece, occasion or gap is left out.
PurchaseCheck purchaseCheckOf(api.PurchaseCheck c) => PurchaseCheck(
  id: c.id,
  state: switch (c.state) {
    api.PurchaseCheckStateEnum.ready => CheckState.ready,
    api.PurchaseCheckStateEnum.failed => CheckState.failed,
    api.PurchaseCheckStateEnum.rejected => CheckState.rejected,
    _ => CheckState.analysing,
  },
  imageRefused: c.reason == api.PurchaseCheckReasonEnum.imageRejected,
  message: c.message,
  pictures: CheckPictures(display: _display(c.image), thumbnail: thumbnailOf(c.image)),
  garment: switch (c.garment) {
    final g? => _garmentOf(g),
    null => null,
  },
  result: switch (c.result) {
    final r? => _resultOf(r),
    null => null,
  },
  addedItemId: c.addedItemId,
);

RecentChecks recentChecksOf(api.PurchaseCheckListResponse r) =>
    RecentChecks([for (final c in r.checks) _summaryOf(c)], r.remainingToday);

CheckSummary _summaryOf(api.PurchaseCheckSummary c) => CheckSummary(
  id: c.id,
  state: switch (c.state) {
    api.PurchaseCheckSummaryStateEnum.ready => CheckState.ready,
    api.PurchaseCheckSummaryStateEnum.failed => CheckState.failed,
    api.PurchaseCheckSummaryStateEnum.rejected => CheckState.rejected,
    _ => CheckState.analysing,
  },
  level: switch (c.level) {
    null => null,
    api.PurchaseCheckSummaryLevelEnum.worthIt => VerdictLevel.worthIt,
    api.PurchaseCheckSummaryLevelEnum.skip => VerdictLevel.skip,
    _ => VerdictLevel.think,
  },
  levelLabel: c.levelLabel,
  name: c.name,
  picture: thumbnailOf(c.image),
  addedItemId: c.addedItemId,
  createdAt: c.createdAt,
);

SignedImageRef thumbnailOf(api.ImageObject o) =>
    thumbnailRef(imageId: o.id, url: o.url, thumbnailUrl: o.thumbnailUrl, expiresAt: o.urlExpiresAt);

SignedImageRef _display(api.ImageObject o) => SignedImageRef(imageId: o.id, url: o.url, expiresAt: o.urlExpiresAt);

SignedImageRef? _thumbnail(api.ImageObject? o) => o == null ? null : thumbnailOf(o);

CheckedGarment _garmentOf(api.PurchaseCheckGarment g) {
  final corrected = {for (final c in g.correctionLog) c.field};
  bool unsure(String field) => !corrected.contains(field) && (g.confidences[field] ?? 1) < _sure;
  return CheckedGarment(
    name: g.name,
    category: g.category,
    subcategory: g.subcategory,
    colors: g.colors.toList(),
    pattern: g.pattern,
    style: g.style,
    unsure: {
      if (unsure('category') || unsure('subcategory')) CheckAttribute.kind,
      if (unsure('colors')) CheckAttribute.colors,
      if (unsure('pattern')) CheckAttribute.pattern,
    },
  );
}

CheckResult _resultOf(api.PurchaseCheckAdvice r) => CheckResult(
  level: switch (r.verdict.level) {
    api.PurchaseCheckVerdictLevelEnum.worthIt => VerdictLevel.worthIt,
    api.PurchaseCheckVerdictLevelEnum.skip => VerdictLevel.skip,
    _ => VerdictLevel.think,
  },
  levelLabel: r.verdict.label,
  text: r.text.text,
  textPending: r.text.state == api.PurchaseCheckTextStateEnum.pending,
  slot: switch (r.slot) {
    api.PurchaseCheckAdviceSlotEnum.top => GarmentSlot.top,
    api.PurchaseCheckAdviceSlotEnum.bottom => GarmentSlot.bottom,
    api.PurchaseCheckAdviceSlotEnum.dress => GarmentSlot.dress,
    api.PurchaseCheckAdviceSlotEnum.outerwear => GarmentSlot.outerwear,
    api.PurchaseCheckAdviceSlotEnum.footwear => GarmentSlot.footwear,
    api.PurchaseCheckAdviceSlotEnum.accessory => GarmentSlot.accessory,
    _ => null,
  },
  outfits: [
    for (final o in r.outfits)
      [for (final p in _laidOut(o.pieces)) OutfitMember(picture: _thumbnail(p.image), checked: p.garment)],
  ],
  occasions: [for (final o in r.occasions) ?_occasionOf(o)],
  missing: [for (final m in r.missing) ?_missingOf(m)],
  similar: [
    for (final s in r.similar)
      SimilarItem(
        itemId: s.itemId,
        nearDuplicate: s.level == api.PurchaseCheckSimilarLevelEnum.nearDuplicate,
        label: s.label,
        picture: _thumbnail(s.image),
      ),
  ],
  sameKind: r.sameKind,
  matchesStyle: r.style.matches,
  matchedStyle: r.style.matchedStyle,
  gaps: [for (final g in r.gaps) ?_gapOf(g)],
);

/// An outfit's pieces as they lie in its picture: the coat, the shirt or
/// dress, the trousers, the shoes, the rest.
List<api.PurchaseCheckOutfitPiece> _laidOut(Iterable<api.PurchaseCheckOutfitPiece> pieces) {
  int place(api.PurchaseCheckOutfitPiece p) => switch (p.slot) {
    api.PurchaseCheckOutfitPieceSlotEnum.outerwear => 0,
    api.PurchaseCheckOutfitPieceSlotEnum.top || api.PurchaseCheckOutfitPieceSlotEnum.dress => 1,
    api.PurchaseCheckOutfitPieceSlotEnum.bottom => 2,
    api.PurchaseCheckOutfitPieceSlotEnum.footwear => 3,
    _ => 4,
  };
  return [
    for (var i = 0; i <= 4; i++)
      for (final p in pieces)
        if (place(p) == i) p,
  ];
}

OccasionOutfits? _occasionOf(api.PurchaseCheckOccasion o) =>
    o.count <= 0 || o.occasion == api.PurchaseCheckOccasionOccasionEnum.unknownDefaultOpenApi
    ? null
    : OccasionOutfits(o.occasion.name, o.count);

KeyKind? _missingOf(api.PurchaseCheckAdviceMissingEnum m) => switch (m) {
  api.PurchaseCheckAdviceMissingEnum.top => KeyKind.top,
  api.PurchaseCheckAdviceMissingEnum.bottom => KeyKind.bottom,
  api.PurchaseCheckAdviceMissingEnum.shoes => KeyKind.shoes,
  _ => null,
};

WardrobeGap? _gapOf(api.PurchaseCheckGap g) {
  final kinds = [
    for (final k in g.kinds)
      ?switch (k) {
        api.PurchaseCheckGapKindsEnum.top => KeyKind.top,
        api.PurchaseCheckGapKindsEnum.bottom => KeyKind.bottom,
        api.PurchaseCheckGapKindsEnum.shoes => KeyKind.shoes,
        api.PurchaseCheckGapKindsEnum.outerwear => KeyKind.outerwear,
        _ => null,
      },
  ];
  if (kinds.isEmpty) return null;
  return switch (g.kind) {
    api.PurchaseCheckGapKindEnum.season => WardrobeGap(season: true, kinds: kinds),
    api.PurchaseCheckGapKindEnum.missingKind => WardrobeGap(season: false, kinds: kinds),
    _ => null,
  };
}
