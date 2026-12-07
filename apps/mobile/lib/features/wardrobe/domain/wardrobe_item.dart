/// One stored photo of an item. Its URLs are signed and stop working at
/// [urlExpiresAt]; the full-resolution master is never exposed.
final class ItemImage {
  const ItemImage({
    required this.id,
    required this.url,
    required this.thumbnailUrl,
    required this.urlExpiresAt,
    required this.isPrimary,
    required this.width,
    required this.height,
  });

  final String id;

  /// The 1600 px display rendition.
  final String url;

  /// The 400 px rendition; null when the server has none.
  final String? thumbnailUrl;
  final DateTime urlExpiresAt;
  final bool isPrimary;
  final int? width;
  final int? height;

  @override
  bool operator ==(Object other) =>
      other is ItemImage &&
      other.id == id &&
      other.url == url &&
      other.thumbnailUrl == thumbnailUrl &&
      other.urlExpiresAt == urlExpiresAt &&
      other.isPrimary == isPrimary &&
      other.width == width &&
      other.height == height;

  @override
  int get hashCode => Object.hash(id, url, thumbnailUrl, urlExpiresAt, isPrimary, width, height);

  /// Never prints the URLs (they are credentials until they expire).
  @override
  String toString() => 'ItemImage($id)';
}

/// One user correction of an attribute, from the item's correction log.
/// [from] and [to] are the server's text of the values (a list is JSON).
final class Correction {
  const Correction({required this.field, required this.from, required this.to, required this.at});

  /// The attribute's field name (`fit`, `colors`, …).
  final String field;
  final String from;
  final String to;
  final DateTime at;

  @override
  bool operator ==(Object other) =>
      other is Correction && other.field == field && other.from == from && other.to == to && other.at == at;

  @override
  int get hashCode => Object.hash(field, from, to, at);
}

/// A wardrobe item as the server last returned it. Attribute values are
/// catalog ids exactly as sent: a value this app does not know (a newer
/// server) is kept as it is, never dropped or replaced.
final class WardrobeItem {
  WardrobeItem({
    required this.id,
    required this.category,
    required this.subcategory,
    required List<String> colors,
    required this.pattern,
    required this.material,
    required this.style,
    required List<String> season,
    required this.sleeveLength,
    required this.fit,
    required this.formality,
    required this.gender,
    required Map<String, num> confidences,
    required List<Correction> correctionLog,
    required this.wasCorrected,
    required List<ItemImage> images,
    required this.primaryImage,
    required this.createdAt,
    required this.updatedAt,
  }) : colors = List.unmodifiable(colors),
       season = List.unmodifiable(season),
       confidences = Map.unmodifiable(confidences),
       correctionLog = List.unmodifiable(correctionLog),
       images = List.unmodifiable(images);

  final String id;
  final String category;
  final String? subcategory;
  final List<String> colors;
  final String? pattern;
  final String? material;
  final String? style;
  final List<String> season;
  final String? sleeveLength;
  final String? fit;
  final String? formality;
  final String? gender;

  /// The analysis' confidence (0–1) per server key (`color` for [colors]).
  final Map<String, num> confidences;
  final List<Correction> correctionLog;
  final bool wasCorrected;

  /// In the server's order.
  final List<ItemImage> images;
  final ItemImage? primaryImage;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// The photo that stands for the item: the primary one, else the first.
  ItemImage? get coverImage => primaryImage ?? images.firstOrNull;

  @override
  bool operator ==(Object other) =>
      other is WardrobeItem &&
      other.id == id &&
      other.category == category &&
      other.subcategory == subcategory &&
      _sameList(other.colors, colors) &&
      other.pattern == pattern &&
      other.material == material &&
      other.style == style &&
      _sameList(other.season, season) &&
      other.sleeveLength == sleeveLength &&
      other.fit == fit &&
      other.formality == formality &&
      other.gender == gender &&
      _sameMap(other.confidences, confidences) &&
      _sameList(other.correctionLog, correctionLog) &&
      other.wasCorrected == wasCorrected &&
      _sameList(other.images, images) &&
      other.primaryImage == primaryImage &&
      other.createdAt == createdAt &&
      other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(
    id,
    category,
    subcategory,
    Object.hashAll(colors),
    pattern,
    material,
    style,
    Object.hashAll(season),
    sleeveLength,
    fit,
    formality,
    gender,
    Object.hashAllUnordered([for (final e in confidences.entries) Object.hash(e.key, e.value)]),
    Object.hashAll(correctionLog),
    wasCorrected,
    Object.hashAll(images),
    primaryImage,
    createdAt,
    updatedAt,
  );

  @override
  String toString() => 'WardrobeItem($id)';
}

bool _sameList<T>(List<T> a, List<T> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

bool _sameMap<K, V>(Map<K, V> a, Map<K, V> b) {
  if (a.length != b.length) return false;
  for (final e in a.entries) {
    if (!b.containsKey(e.key) || b[e.key] != e.value) return false;
  }
  return true;
}
