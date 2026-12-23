import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/palette.dart';
import '../../../core/media/item_thumbnail.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../../core/widgets/signed_image.dart';
import '../domain/outfit.dart';
import '../providers.dart';
import 'generated_item_image_controller.dart';

/// The image of a GENERATED outfit item: the response only has a bare signed
/// `imageUrl` (no image id, no expiry). It is cached in memory under the
/// wardrobe item id + variant (never the URL). When the server rejects it
/// (expired, 403), the wardrobe item is read again for a fresh URL
/// ([GeneratedItemImageController]).
class GeneratedItemImage extends ConsumerWidget {
  const GeneratedItemImage({
    super.key,
    required this.itemId,
    required this.imageUrl,
    this.semanticLabel,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
  });
  final String itemId;
  final String? imageUrl;
  final String? semanticLabel;

  /// [BoxFit.contain] shows the whole garment (Home's stage).
  final BoxFit fit;
  final Alignment alignment;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = generatedItemImageProvider(itemId);
    final image = ref.watch(provider).shown(itemId: itemId, generatedUrl: imageUrl);
    if (image == null) return const _NoImage();
    return SignedImage(
      image: image,
      onExpired: () => ref.read(provider.notifier).reload(),
      semanticLabel: semanticLabel,
      fit: fit,
      alignment: alignment,
    );
  }
}

class _NoImage extends StatelessWidget {
  const _NoImage();

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: context.palette.skeleton,
    child: Center(child: LucideIcon(LucideGlyph.shirt, color: context.palette.textSecondary)),
  );
}

/// A stored image (lists, detail) with the owner's reload on expiry.
class StoredItemImage extends StatelessWidget {
  const StoredItemImage({
    super.key,
    required this.image,
    required this.onExpired,
    this.semanticLabel,
    this.fit = BoxFit.cover,
  });
  final OutfitImage? image;
  final VoidCallback onExpired;
  final String? semanticLabel;

  /// [BoxFit.contain] shows the whole cut-out garment (the saved list).
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final image = this.image;
    if (image == null) return const _NoImage();
    return SignedImage(
      image: thumbnailRef(
        imageId: image.id,
        url: image.url,
        thumbnailUrl: image.thumbnailUrl,
        expiresAt: image.urlExpiresAt,
      ),
      onExpired: onExpired,
      semanticLabel: semanticLabel,
      fit: fit,
    );
  }
}
