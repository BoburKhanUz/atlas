import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../logging/app_log.dart';
import '../network/api_failure.dart';
import '../network/providers.dart';
import '../session/providers.dart';
import 'entitlement.dart';
import 'providers.dart';

enum SubscriptionStatus { signedOut, loading, ready, failed }

@immutable
class SubscriptionViewState {
  const SubscriptionViewState({this.status = SubscriptionStatus.loading, this.entitlement, this.failure});

  final SubscriptionStatus status;

  /// The last answer; kept when a refresh fails.
  final Entitlement? entitlement;
  final ApiFailure? failure;

  /// The owner's payments switch is on, as last answered. Unknown (not read
  /// yet, or never answered) counts as off: nothing of Premium shows.
  bool get onSale => entitlement?.paymentsEnabled ?? false;
}

/// The signed-in user's Premium (B11). Read:
/// - when first watched for a user (the tab shell watches it, so at every
///   start), and again after the maintenance mode (what was known is kept
///   meanwhile, so nothing of Premium flickers);
/// - after every purchase, trial and restore (their answers carry it,
///   [replace]);
/// - on [refresh] (the paywall opens, the profile is pulled down);
/// - on [refreshIfStale] (the app comes back to the screen; any request was
///   refused PREMIUM_REQUIRED or WARDROBE_LIMIT_REACHED, which says the
///   app's may be stale: a trial ended, payments switched on, Premium bought
///   on the website).
///
/// Nothing is read while signed out; an answer for an earlier user, or one
/// that started before a purchase, trial or restore answered, is dropped. A failed read keeps what was known; with nothing known, payments
/// count as off.
class SubscriptionController extends Notifier<SubscriptionViewState> {
  /// A read newer than this is not repeated by [refreshIfStale].
  static const staleAfter = Duration(seconds: 30);

  /// Bumped at every build: a read started under an earlier one (another
  /// user, signed out) is dropped. Riverpod keeps this object across builds.
  int _epoch = 0;

  /// Bumped by [replace]: a read started before it answers what held before
  /// that purchase, trial or restore, so it is dropped.
  int _replaced = 0;
  String? _user;
  Entitlement? _known;
  DateTime? _readAt;
  Future<void>? _loading;

  @override
  SubscriptionViewState build() {
    final user = ref.watch(authStateProvider.select((s) => s.user?.id));
    ref.watch(userDataReloadsProvider); // read again after the maintenance mode
    _epoch++;
    _loading = null;
    _readAt = null;
    if (user != _user) _known = null;
    _user = user;
    if (user == null) return const SubscriptionViewState(status: SubscriptionStatus.signedOut);
    final refusals = ref.watch(premiumRefusalsProvider).stream.listen((_) => unawaited(refreshIfStale()));
    ref.onDispose(refusals.cancel);
    unawaited(Future.microtask(_load));
    return SubscriptionViewState(entitlement: _known);
  }

  /// Reads it again; one read at a time.
  Future<void> refresh() async {
    if (state.status == SubscriptionStatus.signedOut || _loading != null) return _loading;
    _emit(SubscriptionViewState(status: SubscriptionStatus.loading, entitlement: state.entitlement));
    await _load();
  }

  /// Reads it again unless it was read within [staleAfter].
  Future<void> refreshIfStale() async {
    final readAt = _readAt;
    if (readAt != null && ref.read(subscriptionClockProvider)().difference(readAt) < staleAfter) return;
    await refresh();
  }

  /// The entitlement a purchase, trial or restore answered.
  void replace(Entitlement entitlement) {
    _replaced++;
    _readAt = ref.read(subscriptionClockProvider)();
    _emit(SubscriptionViewState(status: SubscriptionStatus.ready, entitlement: entitlement));
  }

  void _emit(SubscriptionViewState next) {
    _known = next.entitlement;
    state = next;
  }

  Future<void> _load() {
    final epoch = _epoch;
    final replaced = _replaced;
    bool current() => ref.mounted && epoch == _epoch;
    return _loading ??= () async {
      try {
        final e = await ref.read(subscriptionRepositoryProvider).get();
        // Older than a purchase, trial or restore answered meanwhile.
        if (!current() || replaced != _replaced) return;
        _readAt = ref.read(subscriptionClockProvider)();
        _emit(SubscriptionViewState(status: SubscriptionStatus.ready, entitlement: e));
      } catch (error, stack) {
        final f = failureOf(error, stack);
        if (!current() || replaced != _replaced) return;
        AppLog.info('subscription not read: ${f.describe()}');
        _emit(SubscriptionViewState(status: SubscriptionStatus.failed, entitlement: state.entitlement, failure: f));
      } finally {
        if (epoch == _epoch) _loading = null;
      }
    }();
  }
}
