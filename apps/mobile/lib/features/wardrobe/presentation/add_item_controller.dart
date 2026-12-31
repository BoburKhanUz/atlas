import 'dart:async';

import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_log.dart';
import '../../../core/media/garment_photo.dart';
import '../../../core/media/image_preparer.dart';
import '../../../core/media/photo_picker.dart';
import '../../../core/media/providers.dart';
import '../../../core/media/upload_job.dart';
import '../../../core/network/api_failure.dart';
import '../providers.dart';
import 'batch_add_controller.dart';
import 'upload_steps.dart';

export '../../../core/media/garment_photo.dart' show RejectReason;

/// The add-item lifecycle. The server accepts the photo and analyses it in
/// the background (docs/plan/B12.md); the wardrobe follows the analysis
/// ([UploadsController]), so this flow ends as soon as the photo is accepted:
///
///   choose → preparing → preview → uploading (bytes) → saving (the answer)
///     → sent      (accepted: the screen returns to the wardrobe)
///     → failed    (Retry: the same job, same key)
///     → rejected  (a new photo is needed)
///
/// "saving" always ends: the server's answer, a failed request (failed),
/// Cancel (failed; the server may have accepted the photo anyway), the end
/// of the session, or an app restart (the recovery record then explains what
/// happened).
enum AddPhase { choose, preparing, preview, uploading, saving, sent, failed, rejected }

@immutable
class AddItemState {
  const AddItemState({
    this.phase = AddPhase.choose,
    this.job,
    this.progress = 0,
    this.failure,
    this.reject,
    this.deniedSource,
    this.recovered = false,
    this.original,
    this.cutout,
  });

  final AddPhase phase;

  /// The upload action (bytes + filename + its one Idempotency-Key).
  final UploadJob? job;

  /// 0–1 while uploading.
  final double progress;

  /// Retryable failure (phase failed).
  final ApiFailure? failure;
  final RejectReason? reject;
  final PhotoSource? deniedSource;

  /// The job reuses the key of an interrupted earlier upload of the same
  /// photo (same bytes and file name).
  final bool recovered;

  /// The prepared photo as taken, and the same photo with its background
  /// removed (null when removal was not possible). Kept while previewing, so
  /// the user can choose; the job holds the chosen one.
  final PreparedImage? original;
  final PreparedImage? cutout;

  /// The job uploads the photo without its background.
  bool get usesCutout => cutout != null && identical(job?.image, cutout);

  bool get busy => phase == AddPhase.preparing || phase == AddPhase.uploading || phase == AddPhase.saving;
}

class AddItemController extends Notifier<AddItemState> {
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
    unawaited(Future.microtask(_recoverLostPhoto));
    return const AddItemState();
  }

  /// Android: the camera photo of a run the system killed.
  Future<void> _recoverLostPhoto() async {
    if (!ref.mounted || state.phase != AddPhase.choose) return;
    final lost = await ref.read(photoPickerProvider).recoverLost();
    if (lost == null || !ref.mounted || state.phase != AddPhase.choose) return;
    AppLog.info('recovered a photo from an interrupted camera session');
    await _prepare(() async => lost);
  }

  /// Pick and prepare a photo. From the gallery the user may choose up to
  /// [BatchAddController.maxPhotos]: one photo takes this flow (with its
  /// preview), several are sent one after another ([batchAddProvider]).
  Future<void> pick(PhotoSource source) async {
    if (state.busy) return;
    if (source == PhotoSource.camera) {
      await _prepare(() => ref.read(photoPickerProvider).pick(source), source: source);
      return;
    }
    await _prepare(() async {
      final choice = await ref.read(photoPickerProvider).pickGallery(limit: BatchAddController.maxPhotos);
      if (!ref.mounted) {
        for (final p in choice.photos) {
          unawaited(p.discard());
        }
        return null;
      }
      switch (choice.photos) {
        case []:
          return null;
        case [final only]:
          return only.read();
        default:
          // The batch runs on its own; this flow goes back to choosing.
          unawaited(ref.read(batchAddProvider.notifier).start(choice));
          return null;
      }
    }, source: source);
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
      final steps = UploadSteps.of(ref);
      final photo = await steps.prepare(picked);
      if (!ref.mounted) return;
      final prepared = photo.original;
      final cutout = photo.cutout;
      final chosen = photo.preferred;
      final (job, recovered, hash) = await steps.jobFor(chosen);
      if (!ref.mounted) return;
      _hash = hash;
      state = AddItemState(phase: AddPhase.preview, job: job, recovered: recovered, original: prepared, cutout: cutout);
    } on PhotoAccessDenied catch (e) {
      if (ref.mounted) {
        state = AddItemState(phase: AddPhase.rejected, reject: RejectReason.accessDenied, deniedSource: e.source);
      }
    } on ImagePreparationException catch (e) {
      AppLog.info('photo rejected before upload: ${e.error.name}');
      if (ref.mounted) state = AddItemState(phase: AddPhase.rejected, reject: rejectionOfPreparation(e.error));
    } catch (error, stack) {
      logDeviceFailure('add item: picking or preparing the photo', error, stack);
      if (ref.mounted) state = const AddItemState(phase: AddPhase.rejected, reject: RejectReason.unreadable);
    }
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
    final (job, recovered, hash) = await UploadSteps.of(ref).jobFor(target);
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
  /// same file name). Ignored while an upload is running (double tap).
  Future<void> upload() async {
    final job = state.job;
    if (job == null || (state.phase != AddPhase.preview && state.phase != AddPhase.failed)) return;
    final recovered = state.recovered;
    state = AddItemState(phase: AddPhase.uploading, job: job, recovered: recovered);
    final cancel = _cancel = CancelToken();
    final untie = tieUploadToSession(ref, cancel);
    // The screen can close while the upload runs (a maintenance or update
    // screen replaces it): the server's answer must still clear the
    // recovery record and put the upload in the wardrobe.
    final keep = ref.keepAlive();
    try {
      await _upload(job, recovered, cancel);
    } finally {
      untie();
      if (identical(_cancel, cancel)) _cancel = null;
      if (ref.mounted) keep.close();
    }
  }

  /// Stops the running upload (or its wait for the answer, or for a running
  /// duplicate). The server may already have accepted the photo, so the job
  /// and its recovery record are kept: Retry sends the same key and gets the
  /// accepted upload back instead of a duplicate.
  void cancel() {
    final cancel = _cancel;
    if (cancel == null || (state.phase != AddPhase.uploading && state.phase != AddPhase.saving)) return;
    if (state.job case final job?) _maybeStored.add(job.idempotencyKey);
    cancel.cancel();
  }

  /// The screen was left. After a cancelled upload the wardrobe and its
  /// uploads are read again, so a photo the server accepted anyway is shown.
  void closed() {
    if (_maybeStored.isEmpty) return;
    _maybeStored.clear();
    unawaited(ref.read(wardrobeListProvider.notifier).refresh());
    unawaited(ref.read(uploadsProvider.notifier).refresh());
  }

  /// Sends [job] and hands the accepted upload to the wardrobe, which
  /// follows its analysis.
  Future<void> _upload(UploadJob job, bool recovered, CancelToken cancel) async {
    await _remember(job);
    final repository = ref.read(wardrobeRepositoryProvider);
    var waits = 0;
    while (true) {
      try {
        final answer = await repository.upload(
          job,
          cancelToken: cancel,
          onSendProgress: (sent, total) {
            if (!ref.mounted || total <= 0) return;
            final p = (sent / total).clamp(0.0, 1.0);
            state = AddItemState(
              phase: p >= 1 ? AddPhase.saving : AddPhase.uploading,
              job: job,
              progress: p,
              recovered: recovered,
            );
          },
        );
        if (!ref.mounted) return;
        // The server has the photo: an interrupted upload no longer needs
        // its record.
        await _forget();
        if (!ref.mounted) return;
        // The session can end after the answer arrived (while the record
        // was cleared): the upload belongs to the account that left.
        if (cancel.cancelError?.error case final SessionEndedFailure ended) {
          state = _afterFailure(job, ended, recovered);
          return;
        }
        if (answer.replayed) AppLog.info('upload replayed: the server already had this photo');
        _maybeStored.remove(job.idempotencyKey); // the wardrobe shows that one now
        ref.read(uploadsProvider.notifier).accepted(answer.upload);
        state = AddItemState(phase: AddPhase.sent, job: job, progress: 1, recovered: recovered);
        return;
      } catch (error, stack) {
        final f = failureOf(error, stack);
        if (!ref.mounted) return;
        AppLog.info('upload failed: ${f.describe()}');
        if (uploadInProgressWait(f, waits) case final wait?) {
          waits++;
          state = AddItemState(phase: AddPhase.saving, job: job, progress: 1, recovered: recovered);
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
        final next = _afterFailure(job, f, recovered);
        if (next.phase == AddPhase.rejected) await _forget();
        if (ref.mounted) state = next;
        return;
      }
    }
  }

  Future<void> _remember(UploadJob job) => UploadSteps.of(ref).remember(job, _hash);

  Future<void> _forget() => UploadSteps.of(ref).forget();

  AddItemState _afterFailure(UploadJob job, ApiFailure f, bool recovered) {
    if (f is SessionEndedFailure) return const AddItemState(); // the router leaves for sign-in
    final reject = rejectionFor(f);
    if (reject != null) return AddItemState(phase: AddPhase.rejected, reject: reject, failure: f);
    // Network, timeout, 5xx, busy, rate limit, still in progress: keep the
    // job; the user retries it (never automatically).
    return AddItemState(phase: AddPhase.failed, job: job, failure: f, recovered: recovered);
  }

  /// Start over with another photo (the job is dropped; a recovery record
  /// stays until success, rejection or expiry).
  void reset() {
    if (state.busy) return;
    _hash = null;
    state = const AddItemState();
  }
}
