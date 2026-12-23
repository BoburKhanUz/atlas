import '../../../core/domain/same_list.dart';
import '../../../core/weather/domain/weather.dart';

/// The user's mark on an outfit.
enum OutfitFeedback { liked, disliked }

/// A stored image of a wardrobe item, with signed URLs that stop working at
/// [urlExpiresAt].
class OutfitImage {
  const OutfitImage({
    required this.id,
    required this.url,
    required this.thumbnailUrl,
    required this.urlExpiresAt,
    required this.isPrimary,
  });

  final String id;

  /// The display rendition.
  final String url;

  /// The 400 px rendition, when there is one.
  final String? thumbnailUrl;
  final DateTime urlExpiresAt;
  final bool isPrimary;

  @override
  bool operator ==(Object other) =>
      other is OutfitImage &&
      other.id == id &&
      other.url == url &&
      other.thumbnailUrl == thumbnailUrl &&
      other.urlExpiresAt == urlExpiresAt &&
      other.isPrimary == isPrimary;

  @override
  int get hashCode => Object.hash(id, url, thumbnailUrl, urlExpiresAt, isPrimary);

  /// Never prints the signed URLs.
  @override
  String toString() => 'OutfitImage($id)';
}

/// The weather a stored outfit was made for: only what the app reads of the
/// stored snapshot (both null when it was made without weather).
class WeatherSnapshot {
  const WeatherSnapshot({this.temperature, this.condition});

  /// °C.
  final num? temperature;

  /// The server's canonical condition, as stored.
  final String? condition;

  @override
  bool operator ==(Object other) =>
      other is WeatherSnapshot && other.temperature == temperature && other.condition == condition;

  @override
  int get hashCode => Object.hash(temperature, condition);

  @override
  String toString() => 'WeatherSnapshot($temperature, $condition)';
}

/// A stored outfit in a list (GET /api/v1/outfits).
class OutfitSummary {
  const OutfitSummary({
    required this.id,
    required this.name,
    required this.occasion,
    required this.score,
    required this.reasons,
    required this.explanation,
    required this.isSaved,
    required this.weatherSnapshot,
    required this.createdAt,
    required this.items,
  });

  final String id;
  final String? name;

  /// As stored (shown as it is when the app does not know it).
  final String? occasion;

  /// 0–100, rounded by the server.
  final int? score;
  final List<String> reasons;
  final String? explanation;
  final bool isSaved;
  final WeatherSnapshot weatherSnapshot;
  final DateTime createdAt;
  final List<OutfitSummaryItem> items;

  @override
  bool operator ==(Object other) =>
      other is OutfitSummary &&
      other.id == id &&
      other.name == name &&
      other.occasion == occasion &&
      other.score == score &&
      sameList(other.reasons, reasons) &&
      other.explanation == explanation &&
      other.isSaved == isSaved &&
      other.weatherSnapshot == weatherSnapshot &&
      other.createdAt == createdAt &&
      sameList(other.items, items);

  @override
  int get hashCode => Object.hash(
    id,
    name,
    occasion,
    score,
    Object.hashAll(reasons),
    explanation,
    isSaved,
    weatherSnapshot,
    createdAt,
    Object.hashAll(items),
  );

  @override
  String toString() => 'OutfitSummary($id)';
}

/// A wardrobe item of a listed outfit.
class OutfitSummaryItem {
  const OutfitSummaryItem({required this.id, required this.role, required this.image});

  /// The wardrobe item's id.
  final String id;

  /// Its role in the outfit, as stored.
  final String? role;
  final OutfitImage? image;

  @override
  bool operator ==(Object other) =>
      other is OutfitSummaryItem && other.id == id && other.role == role && other.image == image;

  @override
  int get hashCode => Object.hash(id, role, image);

  @override
  String toString() => 'OutfitSummaryItem($id, $role)';
}

/// One stored outfit with its items (GET /api/v1/outfits/{id}).
class OutfitDetail {
  const OutfitDetail({
    required this.id,
    required this.name,
    required this.occasion,
    required this.score,
    required this.explanation,
    required this.isSaved,
    required this.createdAt,
    required this.updatedAt,
    required this.reasons,
    required this.weatherSnapshot,
    required this.items,
    this.explanationByStylist = false,
    this.reported = false,
  });

  final String id;
  final String? name;

  /// As stored (shown as it is when the app does not know it).
  final String? occasion;

  /// 0–100, rounded by the server.
  final int? score;
  final String? explanation;

  /// The server marked [explanation] as the stylist's own text when the
  /// outfit was saved (from a stylist answer, or from the stylist's choice
  /// with its exact text): only then may the user report it.
  final bool explanationByStylist;

  /// The user reported this explanation, or the answer or choice it came
  /// from ("Shikoyat yuborildi").
  final bool reported;
  final bool isSaved;
  final DateTime createdAt;
  final DateTime updatedAt;
  final List<String> reasons;
  final WeatherSnapshot weatherSnapshot;

  /// Empty when every item was deleted from the wardrobe.
  final List<OutfitDetailItem> items;

  /// This outfit after a rename or a save change the server answered with
  /// [update] (its name, saved flag and time of change).
  OutfitDetail withUpdate(OutfitUpdate update) => OutfitDetail(
    id: id,
    name: update.name,
    occasion: occasion,
    score: score,
    explanation: explanation,
    isSaved: update.isSaved,
    createdAt: createdAt,
    updatedAt: update.updatedAt,
    reasons: reasons,
    weatherSnapshot: weatherSnapshot,
    items: items,
    explanationByStylist: explanationByStylist,
    reported: reported,
  );

  /// This outfit with its explanation reported by the user.
  OutfitDetail withReported() => OutfitDetail(
    id: id,
    name: name,
    occasion: occasion,
    score: score,
    explanation: explanation,
    isSaved: isSaved,
    createdAt: createdAt,
    updatedAt: updatedAt,
    reasons: reasons,
    weatherSnapshot: weatherSnapshot,
    items: items,
    explanationByStylist: explanationByStylist,
    reported: true,
  );

  @override
  bool operator ==(Object other) =>
      other is OutfitDetail &&
      other.id == id &&
      other.name == name &&
      other.occasion == occasion &&
      other.score == score &&
      other.explanation == explanation &&
      other.explanationByStylist == explanationByStylist &&
      other.reported == reported &&
      other.isSaved == isSaved &&
      other.createdAt == createdAt &&
      other.updatedAt == updatedAt &&
      sameList(other.reasons, reasons) &&
      other.weatherSnapshot == weatherSnapshot &&
      sameList(other.items, items);

  @override
  int get hashCode => Object.hash(
    id,
    name,
    occasion,
    score,
    explanation,
    explanationByStylist,
    reported,
    isSaved,
    createdAt,
    updatedAt,
    Object.hashAll(reasons),
    weatherSnapshot,
    Object.hashAll(items),
  );

  @override
  String toString() => 'OutfitDetail($id)';
}

/// An item of a stored outfit.
class OutfitDetailItem {
  const OutfitDetailItem({required this.id, required this.role, required this.wardrobeItemId, required this.item});

  /// The outfit item's own id.
  final String id;

  /// Its role in the outfit, as stored.
  final String? role;
  final String wardrobeItemId;
  final OutfitWardrobeItem item;

  @override
  bool operator ==(Object other) =>
      other is OutfitDetailItem &&
      other.id == id &&
      other.role == role &&
      other.wardrobeItemId == wardrobeItemId &&
      other.item == item;

  @override
  int get hashCode => Object.hash(id, role, wardrobeItemId, item);

  @override
  String toString() => 'OutfitDetailItem($id, $role)';
}

/// The wardrobe item an outfit item is.
class OutfitWardrobeItem {
  const OutfitWardrobeItem({
    required this.id,
    required this.category,
    required this.subcategory,
    required this.colors,
    required this.images,
  });

  final String id;
  final String category;
  final String? subcategory;
  final List<String> colors;
  final List<OutfitImage> images;

  /// The photo shown for the item: the primary one, else the first; null
  /// when it has none.
  OutfitImage? get coverImage => images.where((i) => i.isPrimary).firstOrNull ?? images.firstOrNull;

  @override
  bool operator ==(Object other) =>
      other is OutfitWardrobeItem &&
      other.id == id &&
      other.category == category &&
      other.subcategory == subcategory &&
      sameList(other.colors, colors) &&
      sameList(other.images, images);

  @override
  int get hashCode => Object.hash(id, category, subcategory, Object.hashAll(colors), Object.hashAll(images));

  @override
  String toString() => 'OutfitWardrobeItem($id)';
}

/// What the server answers to a rename or a save change (PATCH
/// /api/v1/outfits/{id}).
class OutfitUpdate {
  const OutfitUpdate({required this.id, required this.name, required this.isSaved, required this.updatedAt});

  final String id;
  final String? name;
  final bool isSaved;
  final DateTime updatedAt;

  @override
  bool operator ==(Object other) =>
      other is OutfitUpdate &&
      other.id == id &&
      other.name == name &&
      other.isSaved == isSaved &&
      other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(id, name, isSaved, updatedAt);

  @override
  String toString() => 'OutfitUpdate($id)';
}

/// An outfit to store (POST /api/v1/outfits): a null field is not sent.
class NewOutfit {
  const NewOutfit({
    required this.items,
    this.occasion,
    this.weather,
    this.score,
    this.reasons,
    this.explanation,
    this.isSaved,
    this.pickId,
  });

  /// The wardrobe items with their roles.
  final List<({String itemId, String role})> items;

  /// One of the contract's occasions (another is not sent).
  final String? occasion;
  final WeatherFields? weather;
  final num? score;
  final List<String>? reasons;
  final String? explanation;
  final bool? isSaved;

  /// The stylist's choice of the generation the outfit comes from, when it
  /// has one: the server then marks [explanation] as the stylist's when it
  /// is exactly the choice's text (never failing the save otherwise).
  final String? pickId;

  @override
  bool operator ==(Object other) =>
      other is NewOutfit &&
      sameList(other.items, items) &&
      other.occasion == occasion &&
      other.weather == weather &&
      other.score == score &&
      sameList(other.reasons, reasons) &&
      other.explanation == explanation &&
      other.isSaved == isSaved &&
      other.pickId == pickId;

  @override
  int get hashCode => Object.hash(
    Object.hashAll(items),
    occasion,
    weather,
    score,
    reasons == null ? null : Object.hashAll(reasons!),
    explanation,
    isSaved,
    pickId,
  );

  @override
  String toString() => 'NewOutfit(${items.length} items)';
}
