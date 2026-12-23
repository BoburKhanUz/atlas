import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/share/share_sheet.dart';
import '../data/outfit_share_picture.dart';
import '../domain/outfit.dart';
import '../domain/outfit_share.dart';
import '../providers.dart';

@immutable
class OutfitShareState {
  const OutfitShareState({this.busy = false, this.message, this.messageId = 0});

  /// The picture is being made, or the share sheet is open.
  final bool busy;

  /// What to tell the user after a failure; [messageId] changes with each one.
  final String? message;
  final int messageId;
}

/// "Ulashish" on an outfit's page (R2): makes the picture, then opens the
/// share sheet with it and the caption.
class OutfitShareController extends Notifier<OutfitShareState> {
  OutfitShareController(this.id);
  final String id;

  static String get failedMessage => AppStrings.current.shareFailed;
  static const fileName = 'lookly-outfit.png';

  @override
  OutfitShareState build() => const OutfitShareState();

  /// Shares [outfit] as the page shows it. A refused photo link (expired)
  /// reads the outfit again for fresh links, once.
  Future<void> share(OutfitDetail outfit) async {
    if (state.busy) return;
    var plan = OutfitShare.of(outfit);
    if (plan == null) return;
    state = OutfitShareState(messageId: state.messageId, busy: true);
    final picture = ref.read(outfitSharePictureProvider);
    try {
      Uint8List png;
      try {
        png = await picture.draw(plan);
      } on SharePictureException catch (e) {
        if (e.problem != SharePictureProblem.linkRefused) rethrow;
        if (!ref.mounted) return;
        final fresh = await ref.read(outfitsRepositoryProvider).get(id);
        if (!ref.mounted) return;
        // The page's own photos refresh themselves when they fail to load.
        plan = OutfitShare.of(fresh);
        if (plan == null) throw const SharePictureException(SharePictureProblem.other);
        png = await picture.draw(plan);
      }
      if (!ref.mounted) return;
      await ref.read(shareSheetProvider).sharePng(png, fileName: fileName, text: plan.caption);
      if (!ref.mounted) return;
      state = OutfitShareState(messageId: state.messageId);
    } catch (error, stack) {
      final String message;
      switch (error) {
        // No network, the server unreachable or slow, the outfit gone: the
        // app's own words for it (never a URL: the picture maker maps those).
        case ApiFailure():
          AppLog.info('outfit share failed: ${error.describe()}');
          message = error.userMessage;
        case SharePictureException():
          AppLog.info('outfit share failed: $error');
          message = failedMessage;
        default:
          // The share sheet refused (a platform error), or a bug.
          logDeviceFailure('outfit share', error, stack);
          message = failedMessage;
      }
      if (!ref.mounted) return;
      state = OutfitShareState(message: message, messageId: state.messageId + 1);
    }
  }
}
