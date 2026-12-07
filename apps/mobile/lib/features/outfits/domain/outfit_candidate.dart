import '../../../core/domain/same_list.dart';
import '../../../core/weather/domain/weather.dart';

/// The weather an outfit is made for, as the generate and save requests
/// send it and the generate answer returns it.
typedef WeatherFields = ({
  num temperature,
  num feelsLike,
  String condition,
  num precipitationProbability,
  num humidity,
  num windSpeed,
  num uvIndex,
});

/// The fields of [w] the outfit requests accept.
WeatherFields weatherFieldsOf(Weather w) => (
  temperature: w.temperature,
  feelsLike: w.feelsLike,
  condition: w.condition,
  precipitationProbability: w.precipitationProbability,
  humidity: w.humidity,
  windSpeed: w.windSpeed,
  uvIndex: w.uvIndex,
);

/// One generate answer (POST /api/v1/outfits/generate). Its candidates are
/// NOT stored on the server (they only have a `tempId`).
class GeneratedOutfits {
  const GeneratedOutfits({
    required this.outfits,
    required this.weatherUsed,
    required this.occasion,
    required this.wardrobeItemCount,
    this.fallback = true,
    this.message,
  });

  final List<OutfitCandidate> outfits;

  /// The weather the candidates were made for; null when none was used
  /// (no location, weather unavailable, empty wardrobe).
  final WeatherFields? weatherUsed;

  /// The occasion the server used (shown as it is when it is not one the
  /// app knows).
  final String? occasion;
  final int wardrobeItemCount;

  /// True when the order and explanations are the app's deterministic ones
  /// (the AI step was not used or failed).
  final bool fallback;

  /// Why there are no candidates (e.g. the wardrobe is empty).
  final String? message;

  @override
  bool operator ==(Object other) =>
      other is GeneratedOutfits &&
      sameList(other.outfits, outfits) &&
      other.weatherUsed == weatherUsed &&
      other.occasion == occasion &&
      other.wardrobeItemCount == wardrobeItemCount &&
      other.fallback == fallback &&
      other.message == message;

  @override
  int get hashCode => Object.hash(Object.hashAll(outfits), weatherUsed, occasion, wardrobeItemCount, fallback, message);
}

/// One candidate of a generate answer.
class OutfitCandidate {
  const OutfitCandidate({
    required this.tempId,
    required this.score,
    required this.reasons,
    required this.reasonLabels,
    required this.explanation,
    required this.items,
  });

  /// The candidate's id within its answer (it is not stored).
  final String tempId;

  /// 0–100, not rounded.
  final num score;

  /// The internal reason codes (`weather`, `color_harmony`, …).
  final List<String> reasons;

  /// The server's Uzbek labels of [reasons], in the same order (empty from
  /// an older server).
  final List<String> reasonLabels;
  final String? explanation;
  final List<CandidateItem> items;

  @override
  bool operator ==(Object other) =>
      other is OutfitCandidate &&
      other.tempId == tempId &&
      other.score == score &&
      sameList(other.reasons, reasons) &&
      sameList(other.reasonLabels, reasonLabels) &&
      other.explanation == explanation &&
      sameList(other.items, items);

  @override
  int get hashCode => Object.hash(
    tempId,
    score,
    Object.hashAll(reasons),
    Object.hashAll(reasonLabels),
    explanation,
    Object.hashAll(items),
  );
}

/// The readable reason labels of a candidate (the server's Uzbek labels; the
/// internal codes only when an older server sent no labels).
List<String> readableReasons(OutfitCandidate o) => o.reasonLabels.isNotEmpty ? o.reasonLabels : o.reasons;

/// A wardrobe item in a candidate.
class CandidateItem {
  const CandidateItem({
    required this.id,
    required this.role,
    required this.layeringRole,
    required this.category,
    required this.subcategory,
    required this.imageUrl,
  });

  /// The wardrobe item's id.
  final String id;

  /// The legacy role a saved outfit stores: `top`, `bottom`, `shoes` or
  /// `accessory`.
  final String role;

  /// Where it sits in the outfit (`top`, `outerwear`, `footwear`, …). The
  /// generated client reads a value it does not know as
  /// `unknownDefaultOpenApi`, and that is what this holds then.
  final String layeringRole;
  final String category;
  final String? subcategory;

  /// A bare signed URL of the item's thumbnail (no image id, no expiry).
  final String? imageUrl;

  @override
  bool operator ==(Object other) =>
      other is CandidateItem &&
      other.id == id &&
      other.role == role &&
      other.layeringRole == layeringRole &&
      other.category == category &&
      other.subcategory == subcategory &&
      other.imageUrl == imageUrl;

  @override
  int get hashCode => Object.hash(id, role, layeringRole, category, subcategory, imageUrl);

  /// Never prints the signed URL.
  @override
  String toString() => 'CandidateItem($id, $layeringRole)';
}
