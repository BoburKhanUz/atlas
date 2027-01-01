import 'package:flutter/foundation.dart';

import '../../../core/widgets/signed_image.dart' show SignedImageRef;

/// Where a purchase check's analysis is (docs/plan/BA2.md).
enum CheckState {
  /// The analysis runs on the server, or waits to be tried again.
  analysing,

  /// The garment was recognised and compared with the wardrobe.
  ready,

  /// The AI failed after the server's retries; the user can retry it.
  failed,

  /// The photo is not one clear garment.
  rejected,
}

/// The verdict fixed rules give a check (never the AI).
enum VerdictLevel { worthIt, think, skip }

/// The kinds of clothes an outfit is made of, as gaps and missing pieces
/// name them.
enum KeyKind {
  top('shirt'),
  bottom('pants'),
  shoes('shoes'),
  outerwear('outerwear');

  const KeyKind(this.category);

  /// The wardrobe category of the clothes of this kind.
  final String category;
}

/// Where the checked garment goes in an outfit.
enum GarmentSlot { top, bottom, dress, outerwear, footwear, accessory }

/// The stored pictures of a check or of an item: the large one and the small
/// one.
@immutable
class CheckPictures {
  const CheckPictures({required this.display, required this.thumbnail});
  final SignedImageRef display;
  final SignedImageRef thumbnail;
}

/// One check in "Oxirgi tekshiruvlar".
@immutable
class CheckSummary {
  const CheckSummary({
    required this.id,
    required this.state,
    required this.level,
    required this.levelLabel,
    required this.name,
    required this.picture,
    required this.addedItemId,
    required this.createdAt,
  });

  final String id;
  final CheckState state;

  /// Null until the check is ready.
  final VerdictLevel? level;

  /// The verdict in words, in the language of the request.
  final String? levelLabel;
  final String? name;
  final SignedImageRef picture;

  /// The wardrobe item it became ("Sotib oldim").
  final String? addedItemId;
  final DateTime createdAt;
}

/// The recent checks and how many may still be made today.
@immutable
class RecentChecks {
  const RecentChecks(this.checks, this.remainingToday);
  final List<CheckSummary> checks;

  /// Null when an older server does not say.
  final int? remainingToday;
}

/// The checked garment (Do‘kondagi kiyim): what was recognised in the photo.
/// Not a wardrobe item. Values are the contract's wire values.
@immutable
class CheckedGarment {
  const CheckedGarment({
    required this.name,
    required this.category,
    required this.subcategory,
    required this.colors,
    required this.pattern,
    required this.style,
    required this.unsure,
  });

  final String name;
  final String category;
  final String? subcategory;

  /// The main colour first.
  final List<String> colors;
  final String? pattern;
  final String? style;

  /// The attributes the AI was unsure of and the user has not corrected.
  final Set<CheckAttribute> unsure;
}

/// What the user can correct on a checked garment.
enum CheckAttribute { kind, colors, pattern }

/// One garment of an outfit with the checked one.
@immutable
class OutfitMember {
  const OutfitMember({required this.picture, required this.checked});

  /// Null for an item without a photo.
  final SignedImageRef? picture;

  /// The checked garment itself, not an owned item.
  final bool checked;
}

/// How many of the outfits suit an occasion (the contract's wire value).
@immutable
class OccasionOutfits {
  const OccasionOutfits(this.occasion, this.count);
  final String occasion;
  final int count;
}

/// An owned item like the checked garment.
@immutable
class SimilarItem {
  const SimilarItem({required this.itemId, required this.nearDuplicate, required this.label, required this.picture});
  final String itemId;
  final bool nearDuplicate;

  /// "Deyarli bir xil", "O‘xshash", in the language of the request.
  final String label;
  final SignedImageRef? picture;
}

/// A gap the checked garment fills: kinds the wardrobe has none of, or none
/// for this season.
@immutable
class WardrobeGap {
  const WardrobeGap({required this.season, required this.kinds});
  final bool season;
  final List<KeyKind> kinds;
}

/// The result of a ready check, worked out by the server from the wardrobe
/// as it is now.
@immutable
class CheckResult {
  const CheckResult({
    required this.level,
    required this.levelLabel,
    required this.text,
    required this.textPending,
    required this.slot,
    required this.outfits,
    required this.occasions,
    required this.missing,
    required this.similar,
    required this.sameKind,
    required this.matchesStyle,
    required this.matchedStyle,
    required this.gaps,
  });

  final VerdictLevel level;
  final String levelLabel;

  /// Why, in a sentence or two: the fixed text, or the AI's once written.
  final String text;

  /// A better text is being written; [text] is the fixed one meanwhile.
  final bool textPending;
  final GarmentSlot? slot;

  /// The best outfits with the garment (the server sends at most three).
  final List<List<OutfitMember>> outfits;
  final List<OccasionOutfits> occasions;

  /// What the wardrobe lacks for any outfit with the garment.
  final List<KeyKind> missing;

  /// The owned items like it, near-duplicates first.
  final List<SimilarItem> similar;

  /// How many owned items are of the garment's kind.
  final int sameKind;
  final bool matchesStyle;

  /// The wardrobe's most common style, when the garment matches it. Null
  /// when it matches only a preferred style or none, or the server does not
  /// say.
  final String? matchedStyle;
  final List<WardrobeGap> gaps;

  /// Whether [other] says the same: the verdict, its words, its outfits and
  /// what is missing.
  bool sameAs(CheckResult? other) =>
      other != null &&
      level == other.level &&
      text == other.text &&
      outfits.length == other.outfits.length &&
      listEquals(missing, other.missing);

  /// The kinds an outfit with the garment needs that the wardrobe has: what
  /// [missing] leaves of a top, a bottom and shoes, without the garment's
  /// own place.
  List<KeyKind> get owned => [
    for (final k in const [KeyKind.bottom, KeyKind.top, KeyKind.shoes])
      if (!missing.contains(k) && !_covered.contains(k)) k,
  ];

  Set<KeyKind> get _covered => switch (slot) {
    GarmentSlot.top => const {KeyKind.top},
    GarmentSlot.bottom => const {KeyKind.bottom},
    GarmentSlot.dress => const {KeyKind.top, KeyKind.bottom},
    GarmentSlot.footwear => const {KeyKind.shoes},
    GarmentSlot.outerwear || GarmentSlot.accessory || null => const {},
  };
}

/// One photo of a garment the user thinks of buying, its analysis and its
/// result; never a wardrobe item until "Sotib oldim".
@immutable
class PurchaseCheck {
  const PurchaseCheck({
    required this.id,
    required this.state,
    required this.imageRefused,
    required this.message,
    required this.pictures,
    required this.garment,
    required this.result,
    required this.addedItemId,
  });

  final String id;
  final CheckState state;

  /// Rejected because the AI service refused the photo, not for what it
  /// shows.
  final bool imageRefused;

  /// The server's words for a failed or rejected check.
  final String? message;
  final CheckPictures pictures;

  /// Both null unless [state] is ready.
  final CheckedGarment? garment;
  final CheckResult? result;

  /// The wardrobe item it became ("Sotib oldim").
  final String? addedItemId;

  /// The server still works on it: it is read again.
  bool get pending => state == CheckState.analysing || (result?.textPending ?? false);
}
