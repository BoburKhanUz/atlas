import 'dart:async';

import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../logging/app_log.dart';
import '../network/api_error_code.dart';
import '../network/api_failure.dart';
import '../session/providers.dart';
import 'background_remover.dart';
import 'image_preparer.dart';
import 'photo_picker.dart';

/// Why a photo cannot be uploaded at all (a new photo is needed).
enum RejectReason {
  tooSmall,
  tooLarge,
  unreadable,
  orientation,
  unsupported,
  dimensions,
  keyMismatch,
  accessDenied,

  /// No clothing item in the photo (the analysis' outcome, or NOT_A_GARMENT).
  notAGarment,

  /// Several garments in the photo.
  multipleGarments,

  /// The photo is not clear (also NOT_A_GARMENT with subject `unclear`:
  /// a blurred photo is refused before the analysis).
  unclearPhoto,

  /// The photo could not be analysed (the AI refused it).
  imageRejected,

  /// AI_QUOTA_EXCEEDED: today's analysis limit is used up.
  aiQuota,

  /// NOT_FOUND on a repeated upload: the photo the server accepted under
  /// this job's key was deleted meanwhile (the key can never work again).
  removed,

  /// WARDROBE_LIMIT_REACHED (B11): the free wardrobe is full. No photo can
  /// be added until items are deleted (or with Premium); neither repeating
  /// the add nor another photo can help.
  wardrobeFull,
}

/// A photo prepared for upload: as taken, and without its background when
/// the phone could remove it.
@immutable
class PreparedPhoto {
  const PreparedPhoto(this.original, this.cutout);
  final PreparedImage original;
  final PreparedImage? cutout;

  /// What is uploaded unless the user chooses otherwise.
  PreparedImage get preferred => cutout ?? original;
}

/// Prepares [picked] on the phone and removes its background when possible.
/// Throws [ImagePreparationException] for a photo that cannot be used.
Future<PreparedPhoto> prepareGarmentPhoto(ImagePreparer preparer, BackgroundRemover remover, PickedPhoto picked) async {
  final prepared = await preparer.prepare(picked.bytes, originalName: picked.name);
  PreparedImage? cutout;
  final cut = await remover.cutout(prepared.bytes);
  if (cut != null) {
    try {
      cutout = await preparer.prepare(cut, originalName: prepared.filename);
    } on ImagePreparationException catch (e) {
      AppLog.info('cut-out photo not usable: ${e.error.name}');
    }
  }
  return PreparedPhoto(prepared, cutout);
}

/// IDEMPOTENCY_IN_PROGRESS (the same upload's earlier request is still
/// running): automatic waits of Retry-After (2 s without one, at most
/// [maxInProgressWait]), at most [maxInProgressWaits].
const maxInProgressWaits = 3;
const maxInProgressWait = Duration(seconds: 30);

/// How long to wait before sending the same job again after [f], when
/// [waits] waits were made already; null when [f] is not worth a wait.
Duration? uploadInProgressWait(ApiFailure f, int waits) {
  if (f is! ApiHttpFailure || f.code != ApiErrorCode.idempotencyInProgress || waits >= maxInProgressWaits) {
    return null;
  }
  final wait = f.retryAfter ?? const Duration(seconds: 2);
  return wait > maxInProgressWait ? maxInProgressWait : wait;
}

/// An upload has its own cancel token, so the session's end does not
/// reach it on its own: ties the two (with the session's reason, so the
/// flow resets as for any ended session), or a stored item could be shown
/// after sign-out. Call the returned function when the upload ends: the
/// session's token lives until sign-out and must not keep the photo.
void Function() tieUploadToSession(Ref ref, CancelToken cancel) {
  CancelToken? tied = cancel;
  unawaited(ref.read(sessionControllerProvider).requestCancelToken.whenCancel.then((e) => tied?.cancel(e.error)));
  return () => tied = null;
}

/// A refusal that needs another photo; null for a failure worth retrying
/// with the same job (network, 5xx, busy, rate limit, still in progress).
RejectReason? rejectionFor(ApiFailure f) {
  if (f is! ApiHttpFailure) return null;
  return switch (f.code) {
    // The key was used for different bytes: never reuse it — new photo.
    ApiErrorCode.idempotencyKeyMismatch => RejectReason.keyMismatch,
    ApiErrorCode.payloadTooLarge => RejectReason.tooLarge,
    ApiErrorCode.unsupportedImageFormat || ApiErrorCode.unsupportedMediaType => RejectReason.unsupported,
    ApiErrorCode.imageDimensions => RejectReason.dimensions,
    ApiErrorCode.invalidImage => RejectReason.unreadable,
    ApiErrorCode.notAGarment => _notAGarmentReason(f),
    ApiErrorCode.aiQuotaExceeded => RejectReason.aiQuota,
    ApiErrorCode.notFound => RejectReason.removed,
    ApiErrorCode.wardrobeLimitReached => RejectReason.wardrobeFull,
    // AI_UNAVAILABLE stays a retryable failure (same job, same key).
    _ => null,
  };
}

/// The server names what it saw in the `subject` detail.
RejectReason _notAGarmentReason(ApiHttpFailure f) {
  final subject = f.fieldErrors.where((e) => e.path == 'subject').firstOrNull?.message;
  return switch (subject) {
    'multiple_garments' => RejectReason.multipleGarments,
    'unclear' => RejectReason.unclearPhoto,
    _ => RejectReason.notAGarment,
  };
}

RejectReason rejectionOfPreparation(PreparationError e) => switch (e) {
  PreparationError.tooSmall => RejectReason.tooSmall,
  PreparationError.tooLarge => RejectReason.tooLarge,
  PreparationError.unreadable => RejectReason.unreadable,
  PreparationError.orientation => RejectReason.orientation,
};
