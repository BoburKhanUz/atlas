import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_policy/app_policy.dart';
import '../../../core/app_policy/providers.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/network/api_error_code.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/network/foreground_poll.dart';
import '../domain/garment_correction.dart';
import '../domain/purchase_check.dart';
import '../providers.dart';

/// What is being sent for a check.
enum CheckAction { delete, retry, correct, add }

@immutable
class CheckViewState {
  const CheckViewState({this.check, this.failure, this.working, this.deleted = false});

  /// Null until first read.
  final PurchaseCheck? check;

  /// Why the first read failed.
  final ApiFailure? failure;
  final CheckAction? working;

  /// It was deleted here: its page closes.
  final bool deleted;

  CheckViewState copyWith({PurchaseCheck? check, CheckAction? Function()? working}) =>
      CheckViewState(check: check ?? this.check, working: working != null ? working() : this.working, deleted: deleted);
}

/// One purchase check on its page: read again after growing waits while the
/// server analyses it or writes its text (docs/plan/BA2.md), corrected,
/// analysed again, added to the wardrobe or deleted. A check whose photo was
/// not one clear garment is removed once its page, which says so, closes.
class CheckController extends Notifier<CheckViewState> {
  CheckController(this.id);
  final String id;

  static const firstWait = Duration(seconds: 2);
  static const lastWait = Duration(seconds: 30);

  /// An expired picture reloads the check at most this often.
  static const _pictureReload = Duration(seconds: 30);

  late final _poll = ForegroundPoll(first: firstWait, last: lastWait, read: () => unawaited(refresh()));

  /// Counts the reads and changes: an older answer is not applied.
  int _version = 0;
  DateTime? _pictureReloadedAt;
  var _rejected = false;

  @override
  CheckViewState build() {
    final repository = ref.watch(purchaseCheckRepositoryProvider);
    ref.onDispose(() {
      _poll.stop();
      if (_rejected) unawaited(_discard(repository.delete(id)));
    });
    unawaited(Future.microtask(refresh));
    return const CheckViewState();
  }

  static Future<void> _discard(Future<void> deletion) async {
    try {
      await deletion;
    } catch (error, stack) {
      // The server removes it after a week anyway.
      AppLog.info('rejected check not deleted: ${failureOf(error, stack).describe()}');
    }
  }

  /// Reads the check, its result worked out from the wardrobe as it is now.
  /// A failed repeat keeps what is shown.
  Future<void> refresh() async {
    if (!ref.mounted || state.deleted) return;
    _poll.cancel();
    final version = ++_version;
    if (state.failure != null) state = const CheckViewState(); // "Qayta urinish": loading again
    try {
      final check = await ref.read(purchaseCheckRepositoryProvider).get(id);
      if (!ref.mounted || version != _version) return;
      _show(check);
    } catch (error, stack) {
      final f = failureOf(error, stack);
      if (!ref.mounted || version != _version) return;
      AppLog.info('purchase check not read: ${f.describe()}');
      final gone = f is ApiHttpFailure && f.code == ApiErrorCode.notFound;
      if (state.check == null || gone) {
        _poll.stop();
        state = CheckViewState(failure: f);
      } else if (state.check!.pending) {
        _poll.next();
      }
    }
  }

  /// A picture's address ran out: the check is read again for a new one.
  void pictureExpired() {
    final now = DateTime.now();
    if (_pictureReloadedAt case final at? when now.difference(at).abs() < _pictureReload) return;
    _pictureReloadedAt = now;
    unawaited(refresh());
  }

  /// Deletes the check (also "Bekor qilish" while it is analysed). Returns
  /// the failure to show, or null.
  Future<ApiFailure?> delete() => _work(CheckAction.delete, () async {
    try {
      await ref.read(purchaseCheckRepositoryProvider).delete(id);
    } on ApiHttpFailure catch (f) {
      if (f.code != ApiErrorCode.notFound) rethrow; // already gone
    }
    if (!ref.mounted) return;
    _version++;
    _poll.stop();
    state = const CheckViewState(deleted: true);
  });

  /// "Qayta urinish" on a failed check: takes a new unit of the day's checks.
  Future<ApiFailure?> retry() => _work(CheckAction.retry, () async {
    final check = await ref.read(purchaseCheckRepositoryProvider).retry(id);
    _poll.restart();
    _changed(check);
  });

  /// Saves the user's correction; the answer carries the new result. Nothing
  /// is sent when nothing differs.
  Future<ApiFailure?> correct(GarmentCorrection correction) async {
    final garment = state.check?.garment;
    if (garment == null) return null;
    final changes = correction.changesFrom(garment);
    if (changes.isEmpty) return null;
    return _work(
      CheckAction.correct,
      () async => _changed(await ref.read(purchaseCheckRepositoryProvider).correct(id, changes)),
    );
  }

  /// "Sotib oldim": the garment becomes a wardrobe item, whose id [added]
  /// gets. A repeat answers the same item.
  Future<ApiFailure?> addToWardrobe(void Function(String itemId) added) => _work(CheckAction.add, () async {
    final itemId = await ref.read(purchaseCheckRepositoryProvider).addToWardrobe(id);
    if (ref.mounted) added(itemId);
  });

  Future<ApiFailure?> _work(CheckAction action, Future<void> Function() run) async {
    if (state.working != null) return null;
    state = state.copyWith(working: () => action);
    // The page can close meanwhile; the answer is still taken in order.
    final keep = ref.keepAlive();
    try {
      await run();
      return null;
    } catch (error, stack) {
      final f = failureOf(error, stack);
      AppLog.info('purchase check ${action.name} failed: ${f.describe()}');
      if (!ref.mounted) return f;
      switch (f) {
        case ApiHttpFailure(code: ApiErrorCode.featureDisabled):
          ref.read(featureSwitchesProvider.notifier).switchedOff(AppFeature.buyingAdvisor);
        // Another device changed it: the page shows it as it is now.
        case ApiHttpFailure(code: ApiErrorCode.conflict || ApiErrorCode.notFound):
          unawaited(refresh());
        case _:
      }
      return f;
    } finally {
      if (ref.mounted && state.working != null) state = state.copyWith(working: () => null);
      keep.close();
    }
  }

  /// An answer to a change made here: newer than any read on its way.
  void _changed(PurchaseCheck check) {
    if (!ref.mounted) return;
    _version++;
    _show(check);
  }

  void _show(PurchaseCheck check) {
    _rejected = check.state == CheckState.rejected;
    state = state.copyWith(check: check);
    if (check.pending) {
      _poll.next();
    } else {
      _poll.stop();
    }
  }
}
