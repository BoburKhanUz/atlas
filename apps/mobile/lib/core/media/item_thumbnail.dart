import '../widgets/signed_image.dart';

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
