import '../../../core/domain/same_list.dart';
import '../../../core/weather/domain/weather.dart';

/// One generate answer (POST /api/v1/outfits/generate). Its candidates are
/// NOT stored on the server (they only have a `tempId`).
class GeneratedOutfits {
  const GeneratedOutfits({
    required this.outfits,
    required this.weatherUsed,
    required this.occasion,
    required this.wardrobeItemCount,
    this.pickId,
    this.chosenTempId,
    this.choiceTextShown = false,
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

  /// The id to read the stylist's choice among [outfits] by; null when no
  /// choice will come (the AI is not used). The outfits always keep the
  /// engine's order.
  final String? pickId;

  /// The outfit the stylist chose (it carries the "Stilist tanlovi" label);
  /// null until the choice arrives, and when none comes.
  final String? chosenTempId;

  /// The chosen outfit shows the stylist's own explanation (the choice's
  /// text replaced the engine's): only that card may be reported. False
  /// while no choice is here, when the choice had no text, and when the
  /// chosen outfit kept the text it was stored with.
  final bool choiceTextShown;

  /// Why there are no candidates (e.g. the wardrobe is empty).
  final String? message;

  @override
  bool operator ==(Object other) =>
      other is GeneratedOutfits &&
      sameList(other.outfits, outfits) &&
      other.weatherUsed == weatherUsed &&
      other.occasion == occasion &&
      other.wardrobeItemCount == wardrobeItemCount &&
      other.pickId == pickId &&
      other.chosenTempId == chosenTempId &&
      other.choiceTextShown == choiceTextShown &&
      other.message == message;

  @override
  int get hashCode => Object.hash(
    Object.hashAll(outfits),
    weatherUsed,
    occasion,
    wardrobeItemCount,
    pickId,
    chosenTempId,
    choiceTextShown,
    message,
  );

  /// The outfit [tempId] shows the stylist's choice text: the one card
  /// whose explanation an AI wrote.
  bool showsChoiceText(String tempId) => choiceTextShown && pickId != null && tempId == chosenTempId;

  /// The outfit to show when only one is shown (Home): the stylist's choice
  /// once it is here, else the first.
  OutfitCandidate? get featured => outfits.where((o) => o.tempId == chosenTempId).firstOrNull ?? outfits.firstOrNull;

  /// Only the outfits that have the garment [itemId] (a server that does not
  /// know the request's garment answers with any).
  GeneratedOutfits havingItem(String itemId) => GeneratedOutfits(
    outfits: List.unmodifiable(outfits.where((o) => o.items.any((i) => i.id == itemId))),
    weatherUsed: weatherUsed,
    occasion: occasion,
    wardrobeItemCount: wardrobeItemCount,
    pickId: pickId,
    chosenTempId: chosenTempId,
    choiceTextShown: choiceTextShown,
    message: message,
  );

  /// With the stylist's choice: [tempId] gets the label and, when
  /// [explanation] is not null and [keepText] is false, that text in place
  /// of the engine's ([keepText]: the outfit was stored with the text shown,
  /// or may have been, so the card keeps it). The order does not change.
  /// Unchanged when [tempId] is not one of these outfits.
  GeneratedOutfits withChoice(String tempId, String? explanation, {bool keepText = false}) {
    if (!outfits.any((o) => o.tempId == tempId)) return this;
    final text = keepText ? null : explanation;
    return GeneratedOutfits(
      outfits: List.unmodifiable(outfits.map((o) => o.tempId == tempId && text != null ? o.withExplanation(text) : o)),
      weatherUsed: weatherUsed,
      occasion: occasion,
      wardrobeItemCount: wardrobeItemCount,
      pickId: pickId,
      chosenTempId: tempId,
      choiceTextShown: text != null,
      message: message,
    );
  }
}

/// The state of the stylist's choice among a generation's outfits
/// (GET /api/v1/outfits/picks/{id}).
enum OutfitPickState {
  /// Not decided yet: read again later.
  pending,

  /// Chosen ([OutfitPick.tempId] is set).
  done,

  /// No choice will come; the outfits stay as they are.
  none,
}

/// The stylist's choice among a generation's outfits.
class OutfitPick {
  const OutfitPick({required this.state, this.tempId, this.explanation});
  final OutfitPickState state;

  /// The chosen outfit (when [state] is done).
  final String? tempId;

  /// The stylist's text for it; null when the engine's text stays.
  final String? explanation;

  @override
  bool operator ==(Object other) =>
      other is OutfitPick && other.state == state && other.tempId == tempId && other.explanation == explanation;

  @override
  int get hashCode => Object.hash(state, tempId, explanation);

  /// Never prints the explanation.
  @override
  String toString() => 'OutfitPick(${state.name}, $tempId)';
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

  /// The same candidate with another explanation.
  OutfitCandidate withExplanation(String text) => OutfitCandidate(
    tempId: tempId,
    score: score,
    reasons: reasons,
    reasonLabels: reasonLabels,
    explanation: text,
    items: items,
  );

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
