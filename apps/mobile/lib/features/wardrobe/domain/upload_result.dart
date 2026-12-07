import 'wardrobe_item.dart';

/// What an upload returned: the stored item and the analysis of its photo.
final class UploadResult {
  const UploadResult({required this.item, required this.analysis, required this.replayed});
  final WardrobeItem item;
  final ItemAnalysis analysis;

  /// `Idempotent-Replayed: true`: the server had already processed this key.
  final bool replayed;
}

/// The attributes the analysis found in the photo (the contract's
/// `detection`), as catalog ids exactly as sent. The item holds the same
/// values, and later corrections; this stays what the analysis said.
final class ItemAnalysis {
  ItemAnalysis({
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
    required Map<String, num> confidence,
    required this.mock,
  }) : colors = List.unmodifiable(colors),
       season = List.unmodifiable(season),
       confidence = Map.unmodifiable(confidence);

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

  /// Confidence (0–1) per server key (`color` for [colors]).
  final Map<String, num> confidence;

  /// The deterministic development stand-in produced the attributes, not a
  /// real vision provider.
  final bool mock;
}
