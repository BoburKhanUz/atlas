import 'package:atlas_api/atlas_api.dart' show WardrobeItem;

import '../../../core/widgets/signed_image.dart';

/// Thumbnail reference of an item (the 400 px rendition when there is one).
SignedImageRef? thumbnailOf(WardrobeItem item) {
  final image = item.primaryImage ?? item.images.firstOrNull;
  if (image == null) return null;
  final thumb = image.thumbnailUrl;
  return SignedImageRef(
    imageId: image.id,
    url: thumb ?? image.url,
    expiresAt: image.urlExpiresAt,
    variant: thumb != null ? ImageVariant.thumbnail : ImageVariant.display,
  );
}
