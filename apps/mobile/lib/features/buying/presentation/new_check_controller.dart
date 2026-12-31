import 'dart:async';

import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_policy/app_policy.dart';
import '../../../core/app_policy/providers.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/media/garment_photo.dart';
import '../../../core/media/image_preparer.dart';
import '../../../core/media/photo_picker.dart';
import '../../../core/media/providers.dart';
import '../../../core/media/upload_job.dart';
import '../../../core/network/api_error_code.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/subscription/providers.dart';
import '../providers.dart';

/// A new check, until the server has its photo:
///
///   choose → picking → preparing → sending → sent
///                                          → failed (the same photo can be sent again)
///                                          → choose, with why it was refused
///   kept → preparing → … : a photo no tap here asked to send
enum NewCheckPhase { choose, kept, picking, preparing, sending, sent, failed }

@immutable
class NewCheckState {
  const NewCheckState({
    this.phase = NewCheckPhase.choose,
    this.photo,
    this.kept,
    this.job,
    this.failure,
    this.reject,
    this.deniedSource,
    this.sentId,
  });

  final NewCheckPhase phase;

  /// The photo to show: as it was taken, then without its background. Kept
  /// once accepted, so the check's page shows it at once.
  final Uint8List? photo;

  /// The photo found after the app was closed, waiting for "Yuborish".
  final PickedPhoto? kept;

  /// The prepared photo and its one Idempotency-Key.
  final UploadJob? job;

  /// Why it was not sent or was refused.
  final ApiFailure? failure;

  /// Another photo is needed, and why.
  final RejectReason? reject;
  final PhotoSource? deniedSource;

  /// The check the server made of the photo.
  final String? sentId;

  bool get busy => switch (phase) {
    NewCheckPhase.picking || NewCheckPhase.preparing || NewCheckPhase.sending => true,
    NewCheckPhase.choose || NewCheckPhase.kept || NewCheckPhase.sent || NewCheckPhase.failed => false,
  };
}

/// Takes one photo of a garment, removes its background on the phone and
/// sends it (docs/plan/BA2.md). Leaving the page ends it. A sending stopped
/// once the photo is fully sent runs on without the page, only to delete the
/// check it makes ([cancel]).
class NewCheckController extends Notifier<NewCheckState> {
  /// Counts the photos chosen and the cancels: the preparation of an earlier
  /// photo is dropped.
  int _run = 0;

  /// The running upload's cancel token.
  CancelToken? _cancel;

  /// The job whose photo has been fully sent at least once: the server may
  /// have made its check.
  UploadJob? _arrived;

  @override
  NewCheckState build() {
    ref.onDispose(() => _cancel?.cancel());
    refreshWhenPremiumGained(ref, () {
      // Only a refusal goes: a photo found or not yet sent is kept.
      if (state.phase == NewCheckPhase.choose) reset();
      unawaited(ref.read(recentChecksProvider.notifier).refresh());
    });
    unawaited(Future.microtask(_recoverLostPhoto));
    return const NewCheckState();
  }

  /// Android: the camera photo of a run the system killed. It may have been
  /// taken for the wardrobe: it is shown, and only a tap sends it.
  Future<void> _recoverLostPhoto() async {
    if (!ref.mounted || state.phase != NewCheckPhase.choose) return;
    final lost = await ref.read(photoPickerProvider).recoverLost();
    if (lost == null || !ref.mounted || state.phase != NewCheckPhase.choose) return;
    AppLog.info('recovered a photo from an interrupted camera session');
    state = NewCheckState(phase: NewCheckPhase.kept, photo: lost.bytes, kept: lost);
  }

  /// "Tekshirishga yuborish" on the photo that was found.
  Future<void> sendKept() async {
    if (state.kept case final kept?) await _take(() async => kept);
  }

  /// Takes or picks the photo and sends it.
  Future<void> pick(PhotoSource source) => _take(() => ref.read(photoPickerProvider).pick(source));

  Future<void> _take(Future<PickedPhoto?> Function() obtain) async {
    if (state.busy) return;
    final run = ++_run;
    bool gone() => !ref.mounted || run != _run;
    state = const NewCheckState(phase: NewCheckPhase.picking);
    try {
      final picked = await obtain();
      if (gone()) return;
      if (picked == null) {
        state = const NewCheckState();
        return;
      }
      state = NewCheckState(phase: NewCheckPhase.preparing, photo: picked.bytes);
      final photo = await prepareGarmentPhoto(
        ref.read(imagePreparerProvider),
        ref.read(backgroundRemoverProvider),
        picked,
      );
      if (gone()) return;
      await _send(UploadJob.create(photo.preferred));
    } on PhotoAccessDenied catch (e) {
      if (!gone()) state = NewCheckState(reject: RejectReason.accessDenied, deniedSource: e.source);
    } on ImagePreparationException catch (e) {
      AppLog.info('check photo rejected before upload: ${e.error.name}');
      if (!gone()) state = NewCheckState(reject: rejectionOfPreparation(e.error));
    } catch (error, stack) {
      logDeviceFailure('purchase check: picking or preparing the photo', error, stack);
      if (!gone()) state = const NewCheckState(reject: RejectReason.unreadable);
    }
  }

  /// "Qayta yuborish": the same photo under the same key.
  Future<void> resend() async {
    final job = state.job;
    if (job == null || state.phase != NewCheckPhase.failed) return;
    await _send(job);
  }

  /// Stops preparing or sending. While the photo is not fully sent, the
  /// request is cut short: no check is made and no unit of the day's checks
  /// is taken. Once it is, the server may have made the check: the request
  /// goes on unseen and the check it names is deleted; when the answer is
  /// lost, the same photo is sent once more under the same key and the check
  /// that names is deleted ([_send]). The unit such a check took is not given
  /// back.
  void cancel() {
    if (!state.busy) return;
    _run++;
    final job = state.job;
    if (job == null || !identical(job, _arrived)) _cancel?.cancel();
    _cancel = null; // the page's end does not stop it
    state = const NewCheckState();
  }

  /// Back to choosing: the photo is dropped.
  void reset() {
    if (!state.busy) state = const NewCheckState();
  }

  Future<void> _send(UploadJob job) async {
    final run = _run;
    final cancel = _cancel = CancelToken();
    final untie = tieUploadToSession(ref, cancel);
    // Used also after the page is gone.
    final repository = ref.read(purchaseCheckRepositoryProvider);
    final sleep = ref.read(uploadSleepProvider);
    final discarded = ref.read(discardedChecksProvider.notifier);
    bool stopped() => run != _run;
    state = NewCheckState(phase: NewCheckPhase.sending, photo: job.image.bytes, job: job);
    var waits = 0;
    var repeated = false;
    try {
      while (true) {
        try {
          final check = await repository.create(
            job,
            cancelToken: cancel,
            onSendProgress: (sent, total) {
              if (sent >= total) _arrived = job;
            },
          );
          if (stopped()) {
            await discarded.discard(check.id);
            _readRecent();
            return;
          }
          if (!ref.mounted) return;
          _readRecent(); // one fewer left today
          state = NewCheckState(phase: NewCheckPhase.sent, photo: job.image.bytes, job: job, sentId: check.id);
          return;
        } catch (error, stack) {
          final f = failureOf(error, stack);
          if (!ref.mounted && !stopped()) return;
          AppLog.info('purchase check not sent: ${f.describe()}');
          if (uploadInProgressWait(f, waits) case final wait?) {
            waits++;
            await Future.any([sleep(wait), cancel.whenCancel]);
            continue; // same job; a cancelled token ends it with its reason
          }
          if (stopped()) {
            // The answer was lost: the same key names the check, if any.
            final lost = f.mayHaveArrived || f is NoNetworkFailure || f is ApiUnreachableFailure;
            if (lost && !repeated && !cancel.isCancelled) {
              repeated = true;
              continue;
            }
            return _readRecent();
          }
          state = _afterFailure(job, f);
          return;
        }
      }
    } finally {
      untie();
      if (identical(_cancel, cancel)) _cancel = null;
    }
  }

  void _readRecent() {
    if (ref.mounted) unawaited(ref.read(recentChecksProvider.notifier).refresh());
  }

  NewCheckState _afterFailure(UploadJob job, ApiFailure f) {
    if (f is SessionEndedFailure) return const NewCheckState(); // the router leaves for sign-in
    // How many are left today may have changed.
    _readRecent();
    if (rejectionFor(f) case final reject?) return NewCheckState(reject: reject, failure: f);
    if (f is ApiHttpFailure && f.code == ApiErrorCode.featureDisabled) {
      ref.read(featureSwitchesProvider.notifier).switchedOff(AppFeature.buyingAdvisor);
      return const NewCheckState(); // the page says it is off
    }
    // Premium-only, too few clothes: the same photo cannot help now.
    if (!f.retryable) return NewCheckState(failure: f);
    return NewCheckState(phase: NewCheckPhase.failed, photo: job.image.bytes, job: job, failure: f);
  }
}
