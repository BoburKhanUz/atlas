import 'package:atlas_mobile/features/outfits/presentation/outfit_labels.dart';
import 'package:atlas_mobile/features/wardrobe/presentation/wardrobe_labels.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('coats and jackets have one name everywhere: the outfit role is the wardrobe category\'s', () {
    // The server's catalog, its stylist texts and the admin panel call the
    // category "Ustki kiyim" (apps/api/internal/catalog/catalog.json).
    expect(WardrobeLabels.category('outerwear'), 'Ustki kiyim');
    expect(WardrobeLabels.itemName(category: 'outerwear'), 'Ustki kiyim');
    expect(OutfitLabels.role('outerwear'), WardrobeLabels.category('outerwear'));
    // A top (shirt, knit) stays "Ustki qism": its own role, not the category.
    expect(OutfitLabels.role('top'), 'Ustki qism');
  });
}
