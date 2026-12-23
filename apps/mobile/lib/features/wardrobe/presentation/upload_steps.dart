import 'dart:async';

import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_log.dart';
import '../../../core/media/image_preparer.dart';
import '../../../core/media/photo_picker.dart';
import '../../../core/media/providers.dart';
import '../../../core/network/api_error_code.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/session/providers.dart';
import '../data/background_remover.dart';
import '../data/pending_upload_store.dart';
import '../data/upload_job.dart';
import '../providers.dart';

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
  /// be added until items are deleted (or with Premium).
  wardrobeFull,

  /// PREMIUM_REQUIRED (B11): adding is Premium-only for this user.
  premiumRequired;

  /// Repeating the add cannot help, and neither can another photo.
  bool get needsPremium => this == wardrobeFull || this == premiumRequired;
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

/// The steps every garment upload shares, whether one photo (with a preview)
/// or several from the gallery: preparing, the recovery record, and what a
/// refusal means. Holds no state; never touches a provider after an await.
class UploadSteps {
  /// The steps with the app's preparer, remover, hasher and recovery store,
  /// for the user signed in now. Read once per photo, before its first await.
  factory UploadSteps.of(Ref ref) => UploadSteps(
    preparer: ref.read(imagePreparerProvider),
    remover: ref.read(backgroundRemoverProvider),
    hasher: ref.read(contentHasherProvider),
    store: ref.read(pendingUploadStoreProvider),
    userId: ref.read(authStateProvider).user?.id,
  );

  const UploadSteps({
    required this.preparer,
    required this.remover,
    required this.hasher,
    required this.store,
    required this.userId,
  });

  final ImagePreparer preparer;
  final BackgroundRemover remover;
  final Future<String> Function(Uint8List) hasher;
  final PendingUploadStore store;

  /// The signed-in user when the steps were made (null: none).
  final String? userId;

  /// Prepares [picked] on the phone and removes its background when
  /// possible. Throws [ImagePreparationException] for a photo that cannot be
  /// used.
  Future<PreparedPhoto> prepare(PickedPhoto picked) async {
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

  /// A job for [image]: the key of an interrupted upload of exactly this
  /// payload (same bytes AND file name: duplicate-safe), otherwise a new one.
  /// Returns whether the key was reused, and the payload's hash for
  /// [remember].
  Future<(UploadJob, bool, String)> jobFor(PreparedImage image) async => jobAgainst(image, await pending());

  /// The user's recovery record now (null when there is none).
  Future<PendingUpload?> pending() async {
    final id = userId;
    return id == null ? null : store.read(id);
  }

  /// As [jobFor], against a record read earlier: several photos are sent
  /// one after another and each overwrites the single record, so a batch
  /// matches every photo against the record it found when it started.
  Future<(UploadJob, bool, String)> jobAgainst(PreparedImage image, PendingUpload? pending) async {
    final hash = await hasher(image.bytes);
    final reuse = pending != null && pending.userId == userId && pending.matches(hash, image.filename);
    return (reuse ? UploadJob.recovered(image, pending.idempotencyKey) : UploadJob.create(image), reuse, hash);
  }

  /// The recovery record for [job], written before its first attempt (an
  /// earlier record of the same key is kept as is, so its 24 h window still
  /// matches the server's). [recovered]: the record [job]'s key came from,
  /// written back unchanged when another photo has replaced it meanwhile.
  Future<void> remember(UploadJob job, String? hash, {PendingUpload? recovered}) async {
    final id = userId;
    if (id == null || hash == null) return;
    final existing = await store.read(id);
    if (existing != null && existing.idempotencyKey == job.idempotencyKey) return;
    if (recovered != null && recovered.userId == id && recovered.idempotencyKey == job.idempotencyKey) {
      await store.save(recovered);
      return;
    }
    await store.save(
      PendingUpload(
        userId: id,
        idempotencyKey: job.idempotencyKey,
        sha256: hash,
        filename: job.image.filename,
        createdAt: DateTime.now().toUtc(),
      ),
    );
  }

  /// Puts back [record] (read earlier with [pending]) when the slot is free:
  /// a batch that ended before the interrupted photo's turn must not lose
  /// its key. A record in the slot belongs to a photo sent since, which may
  /// be on the server too, and is kept.
  Future<void> restore(PendingUpload record) async {
    final id = userId;
    if (id == null || record.userId != id) return;
    if (await store.read(id) != null) return;
    await store.save(record);
  }

  /// The server has the photo, or refused it for good: no record needed.
  Future<void> forget() async {
    final id = userId;
    if (id != null) await store.clear(id);
  }

  /// IDEMPOTENCY_IN_PROGRESS (the same upload's earlier request is still
  /// running): automatic waits of Retry-After (2 s without one, at most
  /// [maxInProgressWait]), at most [maxInProgressWaits].
  static const maxInProgressWaits = 3;
  static const maxInProgressWait = Duration(seconds: 30);

  /// How long to wait before sending the same job again after [f], when
  /// [waits] waits were made already; null when [f] is not worth a wait.
  static Duration? inProgressWait(ApiFailure f, int waits) {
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
  static void Function() tieToSession(Ref ref, CancelToken cancel) {
    CancelToken? tied = cancel;
    unawaited(ref.read(sessionControllerProvider).requestCancelToken.whenCancel.then((e) => tied?.cancel(e.error)));
    return () => tied = null;
  }

  /// A refusal that needs another photo; null for a failure worth retrying
  /// with the same job (network, 5xx, busy, rate limit, still in progress).
  static RejectReason? rejectFor(ApiFailure f) {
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
      ApiErrorCode.premiumRequired => RejectReason.premiumRequired,
      // AI_UNAVAILABLE stays a retryable failure (same job, same key).
      _ => null,
    };
  }

  /// The server names what it saw in the `subject` detail.
  static RejectReason _notAGarmentReason(ApiHttpFailure f) {
    final subject = f.fieldErrors.where((e) => e.path == 'subject').firstOrNull?.message;
    return switch (subject) {
      'multiple_garments' => RejectReason.multipleGarments,
      'unclear' => RejectReason.unclearPhoto,
      _ => RejectReason.notAGarment,
    };
  }

  static RejectReason fromPreparation(PreparationError e) => switch (e) {
    PreparationError.tooSmall => RejectReason.tooSmall,
    PreparationError.tooLarge => RejectReason.tooLarge,
    PreparationError.unreadable => RejectReason.unreadable,
    PreparationError.orientation => RejectReason.orientation,
  };
}
