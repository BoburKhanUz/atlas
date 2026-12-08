// The photo shown for an item of an outfit (OutfitWardrobeItem.coverImage).
import 'package:atlas_mobile/features/outfits/domain/outfit.dart';
import 'package:flutter_test/flutter_test.dart';

OutfitImage _image(String id, {bool primary = false}) =>
    OutfitImage(id: id, url: '/$id', thumbnailUrl: null, urlExpiresAt: DateTime.utc(2100), isPrimary: primary);

OutfitWardrobeItem _item(List<OutfitImage> images) =>
    OutfitWardrobeItem(id: 'top1', category: 'top', subcategory: null, colors: const [], images: images);

void main() {
  test('the primary photo, wherever it is in the list', () {
    expect(_item([_image('a'), _image('b', primary: true), _image('c')]).coverImage?.id, 'b');
  });

  test('no primary photo: the first one', () {
    expect(_item([_image('a'), _image('b')]).coverImage?.id, 'a');
  });

  test('no photo: nothing', () {
    expect(_item(const []).coverImage, isNull);
  });
}
