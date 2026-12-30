import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_log.dart';
import '../../../core/network/api_error_code.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/time/refresh_throttle.dart';
import '../data/outfits_repository.dart';
import '../domain/outfit.dart';
import '../providers.dart';

enum OutfitDetailStatus { loading, ready, notFound, loadFailed, deleted }

enum OutfitAction { rename, save, unsave, delete }

/// Rename: 1–80 characters after trimming (the contract allows 80; an empty
/// name cannot be sent because null fields are omitted).
abstract final class OutfitName {
  static const maxLength = 80;

  static String? valid(String input) {
    final name = input.trim();
    return name.isEmpty || name.length > maxLength ? null : name;
  }
}

@immutable
class OutfitDetailState {
  const OutfitDetailState({
    this.status = OutfitDetailStatus.loading,
    this.outfit,
    this.running,
    this.failure,
    this.feedback,
  });
  final OutfitDetailStatus status;
  final OutfitDetail? outfit;

  /// The action in flight (others are ignored meanwhile).
  final OutfitAction? running;
  final ApiFailure? failure;

  /// The like or dislike given on this visit (the server does not send it
  /// back).
  final OutfitFeedback? feedback;

  OutfitDetailState copyWith({
    OutfitDetailStatus? status,
    OutfitDetail? outfit,
    OutfitAction? Function()? running,
    ApiFailure? Function()? failure,
    OutfitFeedback? feedback,
  }) => OutfitDetailState(
    status: status ?? this.status,
    outfit: outfit ?? this.outfit,
    running: running == null ? this.running : running(),
    failure: failure == null ? this.failure : failure(),
    feedback: feedback ?? this.feedback,
  );
}

/// One stored outfit: rename, save/unsave (PATCH `isSaved`) and delete. One
/// request per action, never retried automatically; 404 → gone.
class OutfitDetailController extends Notifier<OutfitDetailState> {
  OutfitDetailController(this.id);
  final String id;

  late RefreshThrottle _images;

  /// An image expired while an action ran (a reload would be ignored then):
  /// reload when the action ends.
  bool _imagesWanted = false;

  /// The explanation was reported from this page: a read the server
  /// answered before the report was stored still shows the mark.
  bool _reportedHere = false;

  /// A reload ended while an action ran: its result was dropped (it would
  /// end the action early, and the action rebuilds from the outfit it began
  /// with). Read again when the action ends.
  bool _reloadWanted = false;

  @override
  OutfitDetailState build() {
    _images = RefreshThrottle.forSignedUrls(ref);
    Future.microtask(_load);
    return const OutfitDetailState();
  }

  /// An image's signed URL expired: reload, at most once per
  /// [signedUrlRefreshInterval] (a report inside it is done when it is over).
  Future<void> refreshImages() => _images.run(_reloadImages, later: _refreshImagesLater);

  Future<void> _reloadImages() async {
    if (state.running != null) {
      _imagesWanted = true;
      return;
    }
    await reload();
  }

  /// After an action: the reload an expired image asked for meanwhile
  /// (forced: the report was not served).
  void _afterAction() {
    if (!ref.mounted || state.status == OutfitDetailStatus.deleted || state.status == OutfitDetailStatus.notFound) {
      return;
    }
    if (_reloadWanted) {
      // A full read also renews the images.
      _reloadWanted = false;
      _imagesWanted = false;
      unawaited(reload());
      return;
    }
    if (!_imagesWanted) return;
    _imagesWanted = false;
    unawaited(_images.run(_reloadImages, later: _refreshImagesLater, force: true));
  }

  void _refreshImagesLater() {
    if (ref.mounted) unawaited(refreshImages());
  }

  Future<void> reload() async {
    if (state.running != null) return;
    if (state.outfit == null) state = const OutfitDetailState();
    await _load();
  }

  Future<void> _load() async {
    if (!ref.mounted) return;
    final changes = ref.read(calendarChangesProvider.notifier);
    final made = ref.read(generateControllerProvider.notifier);
    try {
      final outfit = await ref.read(outfitsRepositoryProvider).get(id);
      if (!ref.mounted) return;
      if (state.running != null) {
        _reloadWanted = true;
        return;
      }
      made.outfitSaved(id, saved: outfit.isSaved);
      final marked = _reportedHere && outfit.explanationByStylist && !outfit.reported;
      state = OutfitDetailState(
        status: OutfitDetailStatus.ready,
        outfit: marked ? outfit.withReported() : outfit,
        feedback: state.feedback,
      );
    } catch (error, stack) {
      final f = failureOf(error, stack);
      // Deleted elsewhere: its days went with it (told even when the page is gone).
      if (_gone(f)) {
        changes.changed();
        made.outfitGone(id);
      }
      if (!ref.mounted) return;
      if (state.running != null) {
        _reloadWanted = true;
        return;
      }
      if (_gone(f)) return _markGone(f);
      state = state.copyWith(
        status: state.outfit == null ? OutfitDetailStatus.loadFailed : OutfitDetailStatus.ready,
        failure: () => f,
      );
    }
  }

  /// The user reported the outfit's explanation ("Shikoyat yuborildi"):
  /// the mark shows at once; the server's `reported` keeps it on reloads.
  void explanationReported() {
    final outfit = state.outfit;
    if (outfit == null || !outfit.explanationByStylist) return;
    _reportedHere = true;
    state = state.copyWith(outfit: outfit.withReported());
  }

  /// A report found the explanation no longer reportable (NOT_FOUND: the
  /// outfit was deleted, for example on another device): the outfit is read
  /// again, and its page closes if it is gone.
  Future<void> explanationGone() => reload();

  /// False when [name] is not valid (nothing is sent).
  Future<bool> rename(String name) async {
    final valid = OutfitName.valid(name);
    if (valid == null) return false;
    if (valid == state.outfit?.name) return true;
    await _run(OutfitAction.rename, (repo) => repo.rename(id, valid));
    return true;
  }

  /// A like or a dislike: null when sent, else why not. ONE request.
  Future<ApiFailure?> feedback(OutfitFeedback kind) async {
    try {
      await ref.read(outfitsRepositoryProvider).feedback(id, kind);
      if (ref.mounted) state = state.copyWith(feedback: kind);
      return null;
    } catch (error, stack) {
      final f = failureOf(error, stack);
      AppLog.info('feedback not sent: ${f.describe()}');
      return f;
    }
  }

  Future<void> setSaved({required bool saved}) =>
      _run(saved ? OutfitAction.save : OutfitAction.unsave, (repo) => repo.setSaved(id, saved: saved));

  Future<void> delete() async {
    final outfit = state.outfit;
    if (outfit == null || state.running != null) return;
    state = state.copyWith(running: () => OutfitAction.delete, failure: () => null);
    try {
      await _delete();
    } finally {
      _afterAction();
    }
  }

  Future<void> _delete() async {
    // Its days go with it; told even when the page is gone by then.
    final changes = ref.read(calendarChangesProvider.notifier);
    final made = ref.read(generateControllerProvider.notifier);
    try {
      await ref.read(outfitsRepositoryProvider).delete(id);
      changes.changed();
      made.outfitGone(id);
      if (!ref.mounted) return;
      ref.invalidate(outfitListProvider);
      ref.invalidate(calendarControllerProvider);
      state = state.copyWith(status: OutfitDetailStatus.deleted, running: () => null);
    } catch (error, stack) {
      final f = failureOf(error, stack);
      if (_gone(f)) {
        changes.changed();
        made.outfitGone(id);
      }
      if (!ref.mounted) return;
      if (_gone(f)) {
        // Already gone: the outcome the user wanted.
        ref.invalidate(outfitListProvider);
        ref.invalidate(calendarControllerProvider);
        state = state.copyWith(status: OutfitDetailStatus.deleted, running: () => null);
        return;
      }
      state = state.copyWith(running: () => null, failure: () => f);
    }
  }

  Future<void> _run(OutfitAction action, Future<OutfitUpdate> Function(OutfitsRepository repo) call) async {
    final outfit = state.outfit;
    if (outfit == null || state.running != null) return;
    state = state.copyWith(running: () => action, failure: () => null);
    try {
      await _action(action, outfit, call);
    } finally {
      _afterAction();
    }
  }

  Future<void> _action(
    OutfitAction action,
    OutfitDetail outfit,
    Future<OutfitUpdate> Function(OutfitsRepository repo) call,
  ) async {
    final changes = ref.read(calendarChangesProvider.notifier);
    final made = ref.read(generateControllerProvider.notifier);
    try {
      final row = await call(ref.read(outfitsRepositoryProvider));
      if (action != OutfitAction.rename) made.outfitSaved(id, saved: action == OutfitAction.save);
      // A planned day's reminder shows the outfit's name.
      if (action == OutfitAction.rename) changes.changed();
      if (!ref.mounted) return;
      ref.invalidate(outfitListProvider);
      // From the outfit as shown now: a report sent meanwhile keeps its mark.
      state = OutfitDetailState(
        status: OutfitDetailStatus.ready,
        outfit: (state.outfit ?? outfit).withUpdate(row),
        feedback: state.feedback,
      );
    } catch (error, stack) {
      final f = failureOf(error, stack);
      // Deleted elsewhere: its days went with it.
      if (_gone(f)) {
        changes.changed();
        made.outfitGone(id);
      }
      if (!ref.mounted) return;
      AppLog.info('outfit ${action.name} failed: ${f.describe()}');
      if (_gone(f)) return _markGone(f);
      state = state.copyWith(running: () => null, failure: () => f);
    }
  }

  static bool _gone(ApiFailure f) => f is ApiHttpFailure && f.code == ApiErrorCode.notFound;

  void _markGone(ApiFailure f) {
    ref.invalidate(outfitListProvider);
    // Deleted elsewhere: its days went with it.
    ref.invalidate(calendarControllerProvider);
    state = state.copyWith(status: OutfitDetailStatus.notFound, running: () => null, failure: () => f);
  }
}
