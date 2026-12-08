import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_log.dart';
import '../../../core/network/api_error_code.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/time/refresh_throttle.dart';
import '../../../core/widgets/signed_image.dart';
import '../providers.dart';

/// What the image of a GENERATED outfit item shows. The generate response
/// only has a bare signed `imageUrl` (no image id, no expiry); when the
/// server rejects it, the wardrobe item is read again for a fresh one.
@immutable
sealed class GeneratedItemImageState {
  const GeneratedItemImageState();

  /// The image to show for [itemId] given the response's [generatedUrl];
  /// null shows the "no image" placeholder.
  SignedImageRef? shown({required String itemId, required String? generatedUrl});
}

/// Not rejected yet: the generated URL, cached in memory under the wardrobe
/// item id + thumbnail variant (never the URL).
final class AsGenerated extends GeneratedItemImageState {
  const AsGenerated();

  @override
  SignedImageRef? shown({required String itemId, required String? generatedUrl}) => generatedUrl == null
      ? null
      : SignedImageRef(imageId: 'item:$itemId', url: generatedUrl, expiresAt: null, variant: ImageVariant.thumbnail);
}

/// The item read again after its URL was rejected: its stored thumbnail
/// ([image] is null when the item has no image any more).
final class Reloaded extends GeneratedItemImageState {
  const Reloaded(this.image);
  final SignedImageRef? image;

  @override
  SignedImageRef? shown({required String itemId, required String? generatedUrl}) => image;
}

/// The item no longer exists (404 NOT_FOUND when it was read again).
final class ItemGone extends GeneratedItemImageState {
  const ItemGone();

  @override
  SignedImageRef? shown({required String itemId, required String? generatedUrl}) => null;
}

/// One wardrobe item's generated image. Every place showing the item at the
/// same time shares it; it starts afresh once none does.
class GeneratedItemImageController extends Notifier<GeneratedItemImageState> {
  GeneratedItemImageController(this.itemId);
  final String itemId;

  late RefreshThrottle _throttle;

  @override
  GeneratedItemImageState build() {
    _throttle = RefreshThrottle.forSignedUrls(ref);
    return const AsGenerated();
  }

  /// The shown URL was rejected (expired, 403): read the item again, at most
  /// once per [signedUrlRefreshInterval] (a report inside it is done when it
  /// is over).
  void reload() {
    if (!ref.mounted) return;
    unawaited(_throttle.run(_load, later: reload));
  }

  Future<void> _load() async {
    try {
      final image = await ref.read(outfitsRepositoryProvider).itemImage(itemId);
      if (ref.mounted) state = Reloaded(image);
    } catch (error, stack) {
      final f = failureOf(error, stack);
      AppLog.info('outfit item image not refreshed: ${f.describe()}');
      if (ref.mounted && f is ApiHttpFailure && f.code == ApiErrorCode.notFound) state = const ItemGone();
    }
  }
}
