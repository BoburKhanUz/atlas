import '../../../core/media/item_thumbnail.dart';
import '../../../core/widgets/signed_image.dart';
import '../domain/wardrobe_item.dart';

/// Thumbnail reference of an item's cover photo (the 400 px rendition when
/// there is one); null when the item has no photo.
SignedImageRef? itemThumbnail(WardrobeItem item) {
  final image = item.coverImage;
  if (image == null) return null;
  return thumbnailRef(
    imageId: image.id,
    url: image.url,
    thumbnailUrl: image.thumbnailUrl,
    expiresAt: image.urlExpiresAt,
  );
}

/// Display reference of an item's cover photo (the 1600 px rendition);
/// null when the item has no photo.
SignedImageRef? itemDisplayImage(WardrobeItem item) {
  final image = item.coverImage;
  if (image == null) return null;
  return SignedImageRef(imageId: image.id, url: image.url, expiresAt: image.urlExpiresAt);
}
