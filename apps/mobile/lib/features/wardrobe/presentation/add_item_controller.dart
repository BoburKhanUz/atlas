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
import '../data/analysis_review.dart';
import '../data/pending_upload_store.dart';
import '../data/upload_job.dart';
import '../domain/upload_result.dart';
import '../domain/wardrobe_item.dart';
import '../domain/wardrobe_upload.dart';
import '../providers.dart';

/// The add-item lifecycle. The server accepts the photo and analyses it in
/// the background (docs/plan/B12.md); this flow waits for the analysis by
/// reading the upload again with growing waits:
///
///   choose → preparing → preview → uploading (bytes) → analysing (waiting)
///     → completed        (nothing to review)
///     → needsCorrection  (low-confidence attributes to review)
///     → failed           (Retry: the same job, or the analysis again)
///     → rejected         (a new photo is needed)
///
/// "analysing" always ends: the analysis' outcome, a failed request
/// (failed), Cancel (failed; the server finishes the analysis anyway), the
/// end of the session, or an app restart (the recovery record then explains
/// what happened).
enum AddPhase { choose, preparing, preview, uploading, analysing, completed, needsCorrection, failed, rejected }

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

  /// NOT_A_GARMENT with detail `subject`: no clothing item in the photo.
  notAGarment,

  /// NOT_A_GARMENT, subject `multiple_garments`.
  multipleGarments,

  /// NOT_A_GARMENT, subject `unclear`.
  unclearPhoto,

  /// The photo could not be analysed (the AI refused it).
  imageRejected,

  /// AI_QUOTA_EXCEEDED: today's analysis limit is used up.
  aiQuota,
}

@immutable
class AddItemState {
  const AddItemState({
    this.phase = AddPhase.choose,
    this.job,
    this.progress = 0,
    this.result,
    this.failure,
    this.reject,
    this.deniedSource,
    this.recovered = false,
    this.acknowledged = const {},
    this.original,
    this.cutout,
    this.failedUpload,
  });

  final AddPhase phase;

  /// The upload action (bytes + filename + its one Idempotency-Key).
  final UploadJob? job;

  /// 0–1 while uploading.
  final double progress;
  final UploadResult? result;

  /// Retryable failure (phase failed).
  final ApiFailure? failure;
  final RejectReason? reject;
  final PhotoSource? deniedSource;

  /// The job reuses the key of an interrupted earlier upload of the same
  /// photo (same bytes and file name).
  final bool recovered;

  /// "This is correct" — for this review session only; never sent.
  final Set<ItemAttribute> acknowledged;

  /// The prepared photo as taken, and the same photo with its background
  /// removed (null when removal was not possible). Kept while previewing, so
  /// the user can choose; the job holds the chosen one.
  final PreparedImage? original;
  final PreparedImage? cutout;

  /// The upload whose analysis failed after the server's retries (phase
  /// failed): Retry analyses it again instead of sending the photo.
  final WardrobeUpload? failedUpload;

  /// The job uploads the photo without its background.
  bool get usesCutout => cutout != null && identical(job?.image, cutout);

  WardrobeItem? get item => result?.item;

  /// Low-confidence attributes still to look at.
  Set<ItemAttribute> get toReview {
    final i = item;
    return i == null ? const {} : attributesToReview(i, acknowledged: acknowledged);
  }

  bool get busy => phase == AddPhase.preparing || phase == AddPhase.uploading || phase == AddPhase.analysing;

  AddItemState copyWith({AddPhase? phase, UploadResult? result, Set<ItemAttribute>? acknowledged}) => AddItemState(
    phase: phase ?? this.phase,
    job: job,
    progress: progress,
    result: result ?? this.result,
    failure: failure,
    reject: reject,
    deniedSource: deniedSource,
    recovered: recovered,
    acknowledged: acknowledged ?? this.acknowledged,
    original: original,
    cutout: cutout,
    failedUpload: failedUpload,
  );
}

class AddItemController extends Notifier<AddItemState> {
  /// IDEMPOTENCY_IN_PROGRESS: automatic waits (Retry-After, ≤ 30 s), at most 3.
  static const maxInProgressWaits = 3;
  static const maxInProgressWait = Duration(seconds: 30);

  /// The waits between reads of an upload being analysed: doubling from the
  /// first to the last, then the last (docs/plan/B12.md).
  static const firstAnalysisWait = Duration(seconds: 2);
  static const lastAnalysisWait = Duration(seconds: 30);

  /// SHA-256 of the current job's bytes (for the recovery record).
  String? _hash;

  /// Counts [chooseCutout] taps; only the latest one may change the job.
  int _choice = 0;

  /// The running upload's cancel token (null when nothing is sent).
  CancelToken? _cancel;

  /// Uploads (idempotency keys) cancelled after they started: the server may
  /// have stored them, so the wardrobe reloads when this flow closes
  /// ([closed]). A key leaves only when that same upload later succeeds.
  final _maybeStored = <String>{};

  @override
  AddItemState build() {
    // An edit saved elsewhere (editor) updates the item under review.
    ref.listen(wardrobeItemUpdatesProvider, (_, updated) {
      final current = state.item;
      if (updated == null || current == null || updated.id != current.id) return;
      final result = UploadResult(item: updated, replayed: state.result!.replayed);
      state = _settled(state.copyWith(result: result));
    });
    unawaited(Future.microtask(_recoverLostPhoto));
    return const AddItemState();
  }

  String? get _userId => ref.read(authStateProvider).user?.id;
  PendingUploadStore get _store => ref.read(pendingUploadStoreProvider);

  /// Android: the camera photo of a run the system killed.
  Future<void> _recoverLostPhoto() async {
    if (!ref.mounted || state.phase != AddPhase.choose) return;
    final lost = await ref.read(photoPickerProvider).recoverLost();
    if (lost == null || !ref.mounted || state.phase != AddPhase.choose) return;
    AppLog.info('recovered a photo from an interrupted camera session');
    await _prepare(() async => lost);
  }

  /// Pick and prepare a photo.
  Future<void> pick(PhotoSource source) async {
    if (state.busy) return;
    await _prepare(() => ref.read(photoPickerProvider).pick(source), source: source);
  }

  Future<void> _prepare(Future<PickedPhoto?> Function() obtain, {PhotoSource? source}) async {
    state = const AddItemState(phase: AddPhase.preparing);
    _hash = null;
    try {
      final picked = await obtain();
      if (!ref.mounted) return;
      if (picked == null) {
        state = const AddItemState();
        return;
      }
      final preparer = ref.read(imagePreparerProvider);
      final prepared = await preparer.prepare(picked.bytes, originalName: picked.name);
      if (!ref.mounted) return;
      // The background is removed on the phone when possible; otherwise the
      // photo stays as it is.
      PreparedImage? cutout;
      final cut = await ref.read(backgroundRemoverProvider).cutout(prepared.bytes);
      if (!ref.mounted) return;
      if (cut != null) {
        try {
          cutout = await preparer.prepare(cut, originalName: prepared.filename);
        } on ImagePreparationException catch (e) {
          AppLog.info('cut-out photo not usable: ${e.error.name}');
        }
        if (!ref.mounted) return;
      }
      final chosen = cutout ?? prepared;
      final (job, recovered, hash) = await _jobFor(chosen);
      if (!ref.mounted) return;
      _hash = hash;
      state = AddItemState(phase: AddPhase.preview, job: job, recovered: recovered, original: prepared, cutout: cutout);
    } on PhotoAccessDenied catch (e) {
      if (ref.mounted) {
        state = AddItemState(phase: AddPhase.rejected, reject: RejectReason.accessDenied, deniedSource: e.source);
      }
    } on ImagePreparationException catch (e) {
      AppLog.info('photo rejected before upload: ${e.error.name}');
      if (ref.mounted) state = AddItemState(phase: AddPhase.rejected, reject: _fromPreparation(e.error));
    } catch (error, stack) {
      logDeviceFailure('add item: picking or preparing the photo', error, stack);
      if (ref.mounted) state = const AddItemState(phase: AddPhase.rejected, reject: RejectReason.unreadable);
    }
  }

  /// A job for [image]: the key of an interrupted upload of exactly this
  /// payload (same bytes AND file name: duplicate-safe), otherwise a new one.
  /// Returns the payload's hash too; the caller keeps it ([_hash]) only when
  /// it commits the job, after checking that this notifier is still alive.
  /// Everything read through `ref` is read before the first await: the flow
  /// can be closed while the hash runs.
  Future<(UploadJob, bool, String)> _jobFor(PreparedImage image) async {
    final userId = _userId;
    final store = _store;
    final hasher = ref.read(contentHasherProvider);
    final hash = await hasher(image.bytes);
    final pending = userId == null ? null : await store.read(userId);
    final reuse = pending != null && pending.matches(hash, image.filename);
    return (reuse ? UploadJob.recovered(image, pending.idempotencyKey) : UploadJob.create(image), reuse, hash);
  }

  /// In the preview: upload the photo with ([withoutBackground]) or without
  /// the background removed. Each version is its own upload (its own key).
  Future<void> chooseCutout(bool withoutBackground) async {
    // Every tap counts, even one that changes nothing: a switch whose hash
    // returns after a later tap, or after another photo replaced this
    // preview, is dropped.
    final choice = ++_choice;
    final s = state;
    final target = withoutBackground ? s.cutout : s.original;
    if (s.phase != AddPhase.preview || target == null || identical(s.job?.image, target)) return;
    final (job, recovered, hash) = await _jobFor(target);
    if (!ref.mounted || choice != _choice) return;
    final now = state;
    if (now.phase != AddPhase.preview || !identical(now.original, s.original) || !identical(now.cutout, s.cutout)) {
      return;
    }
    _hash = hash;
    state = AddItemState(
      phase: AddPhase.preview,
      job: job,
      recovered: recovered,
      original: s.original,
      cutout: s.cutout,
    );
  }

  /// Upload the job; also the Retry action (same job: same key, same bytes,
  /// same file name; after a failed analysis, the analysis again). Ignored
  /// while an upload is running (double tap).
  Future<void> upload() async {
    final job = state.job;
    if (job == null || (state.phase != AddPhase.preview && state.phase != AddPhase.failed)) return;
    final recovered = state.recovered;
    final failedUpload = state.failedUpload;
    state = failedUpload == null
        ? AddItemState(phase: AddPhase.uploading, job: job, recovered: recovered)
        : AddItemState(phase: AddPhase.analysing, job: job, progress: 1, recovered: recovered);
    final cancel = _cancel = CancelToken();
    // The upload has its own cancel token, so the session's end does not
    // reach it on its own: tie the two (with the session's reason, so the
    // flow resets as for any ended session), or a stored item could be shown
    // after sign-out. The tie is dropped when the upload ends: the session's
    // token lives until sign-out and must not keep this upload's photo.
    CancelToken? tied = cancel;
    unawaited(ref.read(sessionControllerProvider).requestCancelToken.whenCancel.then((e) => tied?.cancel(e.error)));
    // The screen can close while the upload runs (a maintenance or update
    // screen replaces it): the server's answer must still clear the
    // recovery record and put the item in the wardrobe.
    final keep = ref.keepAlive();
    try {
      await _upload(job, recovered, cancel, again: failedUpload);
    } finally {
      tied = null;
      if (identical(_cancel, cancel)) _cancel = null;
      if (ref.mounted) keep.close();
    }
  }

  /// Stops the running upload (or its wait for a running duplicate, or for
  /// the analysis). The server may already have accepted the photo, so the
  /// job and its recovery record are kept: Retry sends the same key and gets
  /// the accepted upload back instead of a duplicate.
  void cancel() {
    final cancel = _cancel;
    if (cancel == null || (state.phase != AddPhase.uploading && state.phase != AddPhase.analysing)) return;
    if (state.job case final job?) _maybeStored.add(job.idempotencyKey);
    cancel.cancel();
  }

  /// The screen was left. After a cancelled upload the wardrobe reloads, so
  /// an item the server stored anyway is shown.
  void closed() {
    if (_maybeStored.isEmpty) return;
    _maybeStored.clear();
    unawaited(ref.read(wardrobeListProvider.notifier).refresh());
  }

  /// Sends [job] (or, with [again], analyses that failed upload again) and
  /// follows the analysis to its end.
  Future<void> _upload(UploadJob job, bool recovered, CancelToken cancel, {WardrobeUpload? again}) async {
    await _remember(job);
    final repository = ref.read(wardrobeRepositoryProvider);
    var waits = 0;
    while (true) {
      try {
        final String id;
        final WardrobeUpload? accepted;
        var replayed = false;
        if (again != null) {
          id = again.id;
          accepted = await _analyseAgain(again, cancel);
        } else {
          final answer = await repository.upload(
            job,
            cancelToken: cancel,
            onSendProgress: (sent, total) {
              if (!ref.mounted || total <= 0) return;
              final p = (sent / total).clamp(0.0, 1.0);
              state = AddItemState(
                phase: p >= 1 ? AddPhase.analysing : AddPhase.uploading,
                job: job,
                progress: p,
                recovered: recovered,
              );
            },
          );
          id = answer.upload.id;
          accepted = answer.upload;
          replayed = answer.replayed;
        }
        if (!ref.mounted) return;
        state = AddItemState(phase: AddPhase.analysing, job: job, progress: 1, recovered: recovered);
        final ended = await _follow(id, accepted, cancel);
        if (!ref.mounted) return;
        switch (ended) {
          case _Analysed(:final item):
            await _forget();
            if (!ref.mounted) return;
            // The session can end after the answer arrived (while the record
            // was cleared): the item belongs to the account that left.
            if (cancel.cancelError?.error case final SessionEndedFailure ended) {
              state = _afterFailure(job, ended, recovered);
              return;
            }
            _maybeStored.remove(job.idempotencyKey); // that one is shown now
            ref.read(wardrobeListProvider.notifier).insert(item);
            final result = UploadResult(item: item, replayed: replayed);
            state = _settled(AddItemState(job: job, progress: 1, result: result, recovered: recovered));
          case _AnalysisFailed(:final upload):
            state = AddItemState(phase: AddPhase.failed, job: job, recovered: recovered, failedUpload: upload);
          case _Rejected(:final reason):
            await _forget();
            if (ref.mounted) state = AddItemState(phase: AddPhase.rejected, reject: reason);
        }
        return;
      } catch (error, stack) {
        final f = failureOf(error, stack);
        if (!ref.mounted) return;
        AppLog.info('upload failed: ${f.describe()}');
        if (again == null &&
            f is ApiHttpFailure &&
            f.code == ApiErrorCode.idempotencyInProgress &&
            waits < maxInProgressWaits) {
          waits++;
          var wait = f.retryAfter ?? const Duration(seconds: 2);
          if (wait > maxInProgressWait) wait = maxInProgressWait;
          state = AddItemState(phase: AddPhase.analysing, job: job, progress: 1, recovered: recovered);
          // A cancel ends the wait at once.
          await Future.any([ref.read(uploadSleepProvider)(wait), cancel.whenCancel]);
          if (!ref.mounted) return;
          if (cancel.cancelError?.error case final SessionEndedFailure ended) {
            state = _afterFailure(job, ended, recovered); // as for any ended session
            return;
          }
          if (cancel.isCancelled) {
            state = AddItemState(
              phase: AddPhase.failed,
              job: job,
              failure: const CancelledFailure(),
              recovered: recovered,
            );
            return;
          }
          continue; // same job
        }
        final next = _afterFailure(job, f, recovered, failedUpload: again);
        if (next.phase == AddPhase.rejected) await _forget();
        if (ref.mounted) state = next;
        return;
      }
    }
  }

  /// "Qayta urinish" after a failed analysis. A retry the server refuses as
  /// a conflict was already started (its answer was lost): the upload is
  /// read again instead (null: it is the item now).
  Future<WardrobeUpload?> _analyseAgain(WardrobeUpload upload, CancelToken cancel) async {
    final repository = ref.read(wardrobeRepositoryProvider);
    try {
      return await repository.retryUpload(upload.id, cancelToken: cancel);
    } on ApiHttpFailure catch (f) {
      if (f.code != ApiErrorCode.conflict) rethrow;
      return _listed(upload.id, cancel);
    }
  }

  /// The user's upload [id] as listed now; null when it is not listed (its
  /// analysis made the item with its id).
  Future<WardrobeUpload?> _listed(String id, CancelToken cancel) async =>
      (await ref.read(wardrobeRepositoryProvider).uploads(cancelToken: cancel)).where((u) => u.id == id).firstOrNull;

  /// Waits for upload [id]'s analysis, from its state [now] (null: no longer
  /// an upload): reads the user's uploads after growing waits until this one
  /// is no longer analysing. An upload no longer listed is the item with its
  /// id. A rejected upload is deleted here: its notice is this flow's
  /// rejection (owner decision 2, docs/plan/B12.md). Throws on a failed
  /// request, a cancel and the end of the session.
  Future<_Outcome> _follow(String id, WardrobeUpload? now, CancelToken cancel) async {
    final repository = ref.read(wardrobeRepositoryProvider);
    final sleep = ref.read(uploadSleepProvider);
    var current = now;
    var wait = firstAnalysisWait;
    while (true) {
      switch (current?.state) {
        case null || UploadState.done:
          return _Analysed(await repository.get(id, cancelToken: cancel));
        case UploadState.failed:
          return _AnalysisFailed(current!);
        case UploadState.rejected:
          try {
            await repository.delete(id);
          } catch (error, stack) {
            // The server removes it after a week anyway.
            AppLog.info('rejected upload not deleted: ${failureOf(error, stack).describe()}');
          }
          return _Rejected(_rejectionOf(current!.reason));
        case UploadState.analysing:
          await Future.any([sleep(wait), cancel.whenCancel]);
          if (cancel.isCancelled) throw _cancelledBy(cancel);
          wait = wait * 2 > lastAnalysisWait ? lastAnalysisWait : wait * 2;
          current = await _listed(id, cancel);
      }
    }
  }

  /// What cancelled [cancel]: the end of the session (its reason, so the
  /// flow resets as for any ended session), or the user.
  static ApiFailure _cancelledBy(CancelToken cancel) => switch (cancel.cancelError?.error) {
    final SessionEndedFailure ended => ended,
    _ => const CancelledFailure(),
  };

  static RejectReason _rejectionOf(UploadReason? reason) => switch (reason) {
    UploadReason.multipleGarments => RejectReason.multipleGarments,
    UploadReason.unclear => RejectReason.unclearPhoto,
    UploadReason.imageRejected => RejectReason.imageRejected,
    UploadReason.noGarment || UploadReason.aiUnavailable || null => RejectReason.notAGarment,
  };

  /// The recovery record for this job, written before the first attempt
  /// (kept on failure; an earlier record of the same payload is kept as is
  /// so its 24 h window still matches the server's).
  Future<void> _remember(UploadJob job) async {
    final userId = _userId;
    final hash = _hash;
    if (userId == null || hash == null) return;
    final existing = await _store.read(userId);
    if (existing != null && existing.idempotencyKey == job.idempotencyKey) return;
    await _store.save(
      PendingUpload(
        userId: userId,
        idempotencyKey: job.idempotencyKey,
        sha256: hash,
        filename: job.image.filename,
        createdAt: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> _forget() async {
    final userId = _userId;
    if (userId != null) await _store.clear(userId);
  }

  AddItemState _afterFailure(UploadJob job, ApiFailure f, bool recovered, {WardrobeUpload? failedUpload}) {
    if (f is SessionEndedFailure) return const AddItemState(); // the router leaves for sign-in
    if (f is ApiHttpFailure) {
      final reject = switch (f.code) {
        // The key was used for different bytes: never reuse it — new photo.
        ApiErrorCode.idempotencyKeyMismatch => RejectReason.keyMismatch,
        ApiErrorCode.payloadTooLarge => RejectReason.tooLarge,
        ApiErrorCode.unsupportedImageFormat || ApiErrorCode.unsupportedMediaType => RejectReason.unsupported,
        ApiErrorCode.imageDimensions => RejectReason.dimensions,
        ApiErrorCode.invalidImage => RejectReason.unreadable,
        ApiErrorCode.notAGarment => _notAGarmentReason(f),
        ApiErrorCode.aiQuotaExceeded => RejectReason.aiQuota,
        // AI_UNAVAILABLE stays a retryable failure (same job, same key).
        _ => null,
      };
      if (reject != null) return AddItemState(phase: AddPhase.rejected, reject: reject);
    }
    // Network, timeout, 5xx, busy, rate limit, still in progress: keep the
    // job (and a failed analysis to retry); the user retries it (never
    // automatically).
    return AddItemState(phase: AddPhase.failed, job: job, failure: f, recovered: recovered, failedUpload: failedUpload);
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

  /// completed or needsCorrection, from the server's item and the
  /// acknowledgements of this session.
  static AddItemState _settled(AddItemState s) =>
      s.copyWith(phase: s.toReview.isEmpty ? AddPhase.completed : AddPhase.needsCorrection);

  /// "This is correct": hides the warning for this review session only. No
  /// request, no server change.
  void acknowledge(ItemAttribute attribute) {
    if (state.item == null) return;
    state = _settled(state.copyWith(acknowledged: {...state.acknowledged, attribute}));
  }

  /// Start over with another photo (the job is dropped; a recovery record
  /// stays until success, rejection or expiry).
  void reset() {
    if (state.busy) return;
    _hash = null;
    state = const AddItemState();
  }

  static RejectReason _fromPreparation(PreparationError e) => switch (e) {
    PreparationError.tooSmall => RejectReason.tooSmall,
    PreparationError.tooLarge => RejectReason.tooLarge,
    PreparationError.unreadable => RejectReason.unreadable,
    PreparationError.orientation => RejectReason.orientation,
  };
}

/// How an upload's analysis ended.
sealed class _Outcome {
  const _Outcome();
}

final class _Analysed extends _Outcome {
  const _Analysed(this.item);
  final WardrobeItem item;
}

final class _AnalysisFailed extends _Outcome {
  const _AnalysisFailed(this.upload);
  final WardrobeUpload upload;
}

final class _Rejected extends _Outcome {
  const _Rejected(this.reason);
  final RejectReason reason;
}
