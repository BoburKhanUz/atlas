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
import '../../../core/network/api_error_code.dart';
import '../../../core/network/api_failure.dart';
import '../data/pending_upload_store.dart';
import '../providers.dart';
import 'upload_steps.dart';

/// Several photos from the gallery, sent one after another without a
/// preview each (docs/plan/R1.md):
///
///   idle → running (one photo at a time; waiting while the server asks)
///        → done (a summary unless every photo was added)
///
/// Each photo is the ordinary upload with its own Idempotency-Key and the
/// recovery record of the single flow, written before it is sent and
/// cleared when the server has it or refused it. Photos are read only when
/// their turn comes.
enum BatchPhase { idle, running, waiting, done }

enum BatchItemStatus {
  /// Not handled yet.
  queued,
  sending,
  added,

  /// Needs another photo ([BatchItem.reject] says why).
  refused,

  /// Could not be sent ([BatchItem.failure]); "Qayta urinish" sends it again
  /// under the same key, then the photos still queued.
  failed,

  /// Never reached the server: the day's limit was reached
  /// ([BatchItem.reject] is [RejectReason.aiQuota]), the free wardrobe is
  /// full ([RejectReason.wardrobeFull]) or the user cancelled.
  notSent,

  /// Cancelled while its request was out: the server may have it anyway.
  cancelled,
}

@immutable
class BatchItem {
  const BatchItem(this.name, {this.status = BatchItemStatus.queued, this.reject, this.failure});
  final String name;
  final BatchItemStatus status;
  final RejectReason? reject;
  final ApiFailure? failure;

  /// This photo with [status] (and only the reason given with it).
  BatchItem withStatus(BatchItemStatus status, {RejectReason? reject, ApiFailure? failure}) =>
      BatchItem(name, status: status, reject: reject, failure: failure);
}

@immutable
class BatchAddState {
  BatchAddState({
    this.phase = BatchPhase.idle,
    List<BatchItem> items = const [],
    this.dropped = 0,
    this.stopping = false,
    this.current,
  }) : items = List.unmodifiable(items);

  final BatchPhase phase;
  final List<BatchItem> items;

  /// Photos chosen past the limit, never sent.
  final int dropped;

  /// "Bekor qilish" was pressed; the run ends after the current step.
  final bool stopping;

  /// The photo being sent, as prepared (null when none).
  final Uint8List? current;

  bool get active => phase != BatchPhase.idle;
  bool get busy => phase == BatchPhase.running || phase == BatchPhase.waiting;
  int get added => items.where((i) => i.status == BatchItemStatus.added).length;

  /// Photos the run has finished with, either way.
  int get handled =>
      items.where((i) => i.status != BatchItemStatus.queued && i.status != BatchItemStatus.sending).length;

  /// 1-based position of the photo being sent (0 when none).
  int get position => items.indexWhere((i) => i.status == BatchItemStatus.sending) + 1;

  /// A photo failed for a reason worth trying again.
  bool get canRetry => phase == BatchPhase.done && items.any((i) => i.status == BatchItemStatus.failed);

  /// Every chosen photo is in the wardrobe: nothing to explain.
  bool get allAdded =>
      phase == BatchPhase.done && dropped == 0 && items.every((i) => i.status == BatchItemStatus.added);

  BatchAddState copyWith({BatchPhase? phase, List<BatchItem>? items, bool? stopping, Uint8List? current}) =>
      BatchAddState(
        phase: phase ?? this.phase,
        items: items ?? this.items,
        dropped: dropped,
        stopping: stopping ?? this.stopping,
        current: current ?? this.current,
      );

  BatchAddState withoutCurrent() => BatchAddState(phase: phase, items: items, dropped: dropped, stopping: stopping);
}

class BatchAddController extends Notifier<BatchAddState> {
  /// At most this many photos from one choice: the server's limit on one
  /// user's photos analysing at once.
  static const maxPhotos = 10;

  /// RATE_LIMITED (the user's photos still analysing): waits of Retry-After
  /// (at most [maxWait]; [maxWait] without one), at most [maxRateWaits] per
  /// photo.
  static const maxRateWaits = 10;
  static const maxWait = Duration(seconds: 30);

  /// The photos not read yet, by position.
  final _unread = <int, GalleryPhoto>{};

  /// A photo that failed to send keeps its job (same key, same bytes) and
  /// its hash for the recovery record, for "Qayta urinish".
  final _kept = <int, (UploadJob, String)>{};

  /// Keys sent and then cancelled: the server may have stored them, so the
  /// wardrobe reloads when the flow closes.
  final _maybeStored = <String>{};

  /// The recovery record found when the batch started (an upload the app
  /// could not finish). Every photo is matched against it, as each photo
  /// sent replaces the single record; used once.
  PendingUpload? _recovery;

  CancelToken? _cancel;
  var _stop = false;

  /// The flow was closed ([closed]): nothing is sent any more.
  var _closed = false;

  @override
  BatchAddState build() {
    ref.onDispose(_discardUnread);
    return BatchAddState();
  }

  /// Sends the photos of [choice] (two or more), one at a time.
  Future<void> start(GalleryChoice choice) async {
    if (state.active) {
      for (final p in choice.photos) {
        unawaited(p.discard());
      }
      return;
    }
    _discardUnread();
    _kept.clear();
    _stop = false;
    _closed = false;
    final photos = choice.photos.take(maxPhotos).toList();
    var dropped = choice.dropped;
    for (final extra in choice.photos.skip(maxPhotos)) {
      dropped++;
      unawaited(extra.discard());
    }
    for (final (i, p) in photos.indexed) {
      _unread[i] = p;
    }
    state = BatchAddState(
      phase: BatchPhase.running,
      items: [for (final p in photos) BatchItem(p.name)],
      dropped: dropped,
    );
    final keep = ref.keepAlive();
    try {
      _recovery = await UploadSteps.of(ref).pending();
      if (!ref.mounted) return;
      await _run(0);
      await _keepRecovery();
    } finally {
      if (ref.mounted) keep.close();
    }
  }

  /// Sends the failed photo again under its key, then the ones still queued.
  Future<void> retry() async {
    if (!state.canRetry || _closed) return;
    _stop = false;
    final from = state.items.indexWhere((i) => i.status == BatchItemStatus.failed);
    state = state.copyWith(phase: BatchPhase.running);
    final keep = ref.keepAlive();
    try {
      await _run(from);
      await _keepRecovery();
    } finally {
      if (ref.mounted) keep.close();
    }
  }

  /// Stops the run: the request out (if any) is cancelled and may still
  /// reach the server; the photos still queued are not sent.
  void cancel() {
    if (!state.busy || _stop) return;
    _stop = true;
    state = state.copyWith(stopping: true);
    _cancel?.cancel();
  }

  /// The screen is being left (the flow ends with it): photos not read are
  /// dropped, and after a cancelled upload the wardrobe and its uploads are
  /// read again. The state is left as it is: the screen may be leaving
  /// while the navigator builds.
  void closed() {
    if (state.busy) return;
    _closed = true;
    _discardUnread();
    _kept.clear();
    if (_maybeStored.isEmpty) return;
    _maybeStored.clear();
    unawaited(ref.read(wardrobeListProvider.notifier).refresh());
    unawaited(ref.read(uploadsProvider.notifier).refresh());
  }

  /// A run that ended before the interrupted upload's photo was sent puts
  /// its record back (photos sent meanwhile replaced it), so choosing that
  /// photo again still replays it. Not after the session ended.
  Future<void> _keepRecovery() async {
    final recovery = _recovery;
    if (recovery == null || !ref.mounted || state.phase != BatchPhase.done) return;
    await UploadSteps.of(ref).restore(recovery);
  }

  void _discardUnread() {
    final unread = _unread.values.toList();
    _unread.clear();
    for (final p in unread) {
      unawaited(p.discard());
    }
  }

  Future<void> _run(int from) async {
    for (var i = from; i < state.items.length; i++) {
      if (!ref.mounted) return;
      if (_stop) return _finish(notSentFrom: i);
      final status = state.items[i].status;
      if (status != BatchItemStatus.queued && status != BatchItemStatus.failed) continue;
      final next = await _send(i);
      if (!ref.mounted) return;
      switch (next) {
        case _Next.goOn:
          continue;
        case _Next.stopAfter:
          return _finish(notSentFrom: i + 1);
        case _Next.limit:
          return _finish(notSentFrom: i + 1, reason: state.items[i].reject);
        case _Next.holdRest:
          return _finish();
        case _Next.sessionEnded:
          _discardUnread();
          _kept.clear();
          _maybeStored.clear();
          state = BatchAddState();
          return;
      }
    }
    _finish();
  }

  /// Ends the run; photos from [notSentFrom] on are marked not sent (for
  /// [reason]) and dropped. Without it, queued photos stay for "Qayta urinish".
  void _finish({int? notSentFrom, RejectReason? reason}) {
    var items = state.items;
    if (notSentFrom != null) {
      items = [
        for (final (j, item) in items.indexed)
          if (j >= notSentFrom && item.status == BatchItemStatus.queued)
            item.withStatus(BatchItemStatus.notSent, reject: reason)
          else
            item,
      ];
      for (var j = notSentFrom; j < items.length; j++) {
        final p = _unread.remove(j);
        if (p != null) unawaited(p.discard());
      }
    }
    state = BatchAddState(phase: BatchPhase.done, items: items, dropped: state.dropped);
  }

  void _mark(int i, BatchItemStatus status, {RejectReason? reject, ApiFailure? failure, BatchPhase? phase}) {
    final items = [...state.items]..[i] = state.items[i].withStatus(status, reject: reject, failure: failure);
    state = state.copyWith(items: items, phase: phase);
  }

  /// Prepares (or takes back) photo [i] and sends it.
  Future<_Next> _send(int i) async {
    _mark(i, BatchItemStatus.sending, phase: BatchPhase.running);
    final steps = UploadSteps.of(ref);
    final UploadJob job;
    final String hash;
    // Whether the server may already have this key: a kept job (its send
    // failed without an answer) or the key of an interrupted upload.
    final bool earlier;
    if (_kept.remove(i) case (final keptJob, final keptHash)) {
      (job, hash, earlier) = (keptJob, keptHash, true);
    } else {
      // Queued photos stay unread until their turn.
      final photo = _unread.remove(i);
      if (photo == null) {
        _mark(i, BatchItemStatus.notSent);
        return _Next.stopAfter;
      }
      try {
        final picked = await photo.read();
        final prepared = await steps.prepare(picked);
        final (made, recovered, madeHash) = await steps.jobAgainst(prepared.preferred, _recovery);
        if (recovered) AppLog.info('batch photo matches an interrupted upload: its key is reused');
        (job, hash, earlier) = (made, madeHash, recovered);
      } on ImagePreparationException catch (e) {
        AppLog.info('batch photo rejected before upload: ${e.error.name}');
        if (ref.mounted) _mark(i, BatchItemStatus.refused, reject: rejectionOfPreparation(e.error));
        return _Next.goOn;
      } catch (error, stack) {
        logDeviceFailure('batch add: reading or preparing a photo', error, stack);
        if (ref.mounted) _mark(i, BatchItemStatus.refused, reject: RejectReason.unreadable);
        return _Next.goOn;
      }
      if (!ref.mounted) return _Next.holdRest;
    }
    if (_stop) {
      // Cancelled while the photo was being prepared: nothing was sent.
      _mark(i, BatchItemStatus.notSent);
      return _Next.stopAfter;
    }
    state = state.copyWith(current: job.image.bytes);
    try {
      return await _upload(i, job, hash, steps, earlier: earlier);
    } finally {
      if (ref.mounted) state = state.withoutCurrent();
    }
  }

  Future<_Next> _upload(int i, UploadJob job, String hash, UploadSteps steps, {required bool earlier}) async {
    final recovery = _recovery;
    if (recovery != null && recovery.idempotencyKey == job.idempotencyKey) _recovery = null;
    await steps.remember(job, hash, recovered: recovery);
    if (!ref.mounted) return _Next.holdRest;
    final cancel = _cancel = CancelToken();
    final untie = tieUploadToSession(ref, cancel);
    final repository = ref.read(wardrobeRepositoryProvider);
    var rateWaits = 0;
    var progressWaits = 0;
    // Whether a request under this key may have been stored by the server:
    // one went out (now or [earlier]) and was not refused for sure.
    var maybeSent = earlier;
    try {
      while (true) {
        if (_stop) return await _stopped(i, job, steps, maybeSent: maybeSent);
        try {
          maybeSent = true;
          final answer = await repository.upload(job, cancelToken: cancel);
          if (!ref.mounted) return _Next.holdRest;
          await steps.forget();
          if (!ref.mounted) return _Next.holdRest;
          // The session can end after the answer arrived: the upload belongs
          // to the account that left.
          if (cancel.cancelError?.error is SessionEndedFailure) return _Next.sessionEnded;
          if (answer.replayed) AppLog.info('batch upload replayed: the server already had this photo');
          ref.read(uploadsProvider.notifier).accepted(answer.upload);
          _mark(i, BatchItemStatus.added);
          return _Next.goOn;
        } catch (error, stack) {
          final f = failureOf(error, stack);
          if (!ref.mounted) return _Next.holdRest;
          AppLog.info('batch upload failed: ${f.describe()}');
          if (f is SessionEndedFailure || cancel.cancelError?.error is SessionEndedFailure) {
            return _Next.sessionEnded;
          }
          if (_stop || f is CancelledFailure) return await _stopped(i, job, steps, maybeSent: true);
          final Duration wait;
          if (_rateWait(f, rateWaits) case final w?) {
            // Refused before anything was stored: the photos analysing are
            // too many (the server checks the key first, so an earlier
            // attempt it stored would have been replayed instead). The same
            // photo is sent again after the wait.
            maybeSent = false;
            rateWaits++;
            wait = w;
            _mark(i, BatchItemStatus.sending, phase: BatchPhase.waiting);
          } else if (uploadInProgressWait(f, progressWaits) case final w?) {
            progressWaits++;
            wait = w;
          } else {
            final reject = rejectionFor(f);
            if (reject != null) {
              await steps.forget();
              if (!ref.mounted) return _Next.holdRest;
              _mark(i, BatchItemStatus.refused, reject: reject, failure: f);
              // The day's limit and a full free wardrobe hold for every
              // photo still queued.
              return reject == RejectReason.aiQuota || reject == RejectReason.wardrobeFull ? _Next.limit : _Next.goOn;
            }
            // Network, timeout, 5xx, busy: keep the job; the user retries.
            _kept[i] = (job, hash);
            _mark(i, BatchItemStatus.failed, failure: f);
            return _Next.holdRest;
          }
          // A cancel ends the wait at once.
          await Future.any([ref.read(uploadSleepProvider)(wait), cancel.whenCancel]);
          if (!ref.mounted) return _Next.holdRest;
          if (cancel.cancelError?.error is SessionEndedFailure) return _Next.sessionEnded;
          _mark(i, BatchItemStatus.sending, phase: BatchPhase.running);
        }
      }
    } finally {
      untie();
      if (identical(_cancel, cancel)) _cancel = null;
    }
  }

  /// Photo [i] was cancelled. A request that may have been stored keeps its
  /// recovery record and reloads the wardrobe when the flow closes; one the
  /// server surely does not have is simply not sent.
  Future<_Next> _stopped(int i, UploadJob job, UploadSteps steps, {required bool maybeSent}) async {
    if (maybeSent) {
      _maybeStored.add(job.idempotencyKey);
      _mark(i, BatchItemStatus.cancelled);
      return _Next.stopAfter;
    }
    await steps.forget();
    if (ref.mounted) _mark(i, BatchItemStatus.notSent);
    return _Next.stopAfter;
  }

  /// RATE_LIMITED (the only one the upload answers is "too many photos
  /// analysing"): how long to wait, or null after [maxRateWaits].
  static Duration? _rateWait(ApiFailure f, int waits) {
    if (f is! ApiHttpFailure || f.code != ApiErrorCode.rateLimited || waits >= maxRateWaits) return null;
    final wait = f.retryAfter ?? maxWait;
    return wait > maxWait ? maxWait : wait;
  }
}

enum _Next {
  /// The next photo.
  goOn,

  /// Stop; the photos still queued are not sent.
  stopAfter,

  /// The day's limit or a full free wardrobe (the photo's reject says
  /// which): the photos still queued are not sent.
  limit,

  /// Stop; the photos still queued wait for "Qayta urinish".
  holdRest,

  sessionEnded,
}
