import 'package:atlas_api/atlas_api.dart' show WardrobeItem;

import '../widgets/signed_image.dart';

/// Thumbnail reference of an item (the 400 px rendition when there is one).
SignedImageRef? thumbnailOf(WardrobeItem item) {
  final image = item.primaryImage ?? item.images.firstOrNull;
  if (image == null) return null;
  return thumbnailRef(
    imageId: image.id,
    url: image.url,
    thumbnailUrl: image.thumbnailUrl,
    expiresAt: image.urlExpiresAt,
  );
}

/// Thumbnail reference of one stored image: its 400 px rendition
/// ([thumbnailUrl]) when there is one, else its display rendition ([url]).
SignedImageRef thumbnailRef({
  required String imageId,
  required String url,
  required String? thumbnailUrl,
  required DateTime expiresAt,
}) => SignedImageRef(
  imageId: imageId,
  url: thumbnailUrl ?? url,
  expiresAt: expiresAt,
  variant: thumbnailUrl != null ? ImageVariant.thumbnail : ImageVariant.display,
);
