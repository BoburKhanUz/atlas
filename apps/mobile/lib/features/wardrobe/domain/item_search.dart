import '../../../core/catalog/wardrobe_labels.dart';
import '../../../core/text/uzbek_text.dart';
import 'wardrobe_item.dart';

/// Whether [item] is found by [query]: every word of it is in the garment's
/// name, its category or its seasons, whatever the case and the apostrophe.
bool matchesItemSearch(WardrobeItem item, String query) {
  String plain(String s) => normalizeUzbekApostrophes(s).toLowerCase();
  final text = plain(
    [
      WardrobeLabels.itemName(category: item.category, subcategory: item.subcategory, colors: item.colors),
      WardrobeLabels.category(item.category),
      ...item.season.map(WardrobeLabels.season),
    ].join(' '),
  );
  return plain(query).split(RegExp(r'\s+')).every(text.contains);
}
