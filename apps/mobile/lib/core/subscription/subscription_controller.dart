import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../logging/app_log.dart';
import '../network/api_failure.dart';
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

/// The signed-in user's Premium (B11): read when first watched for a user
/// (the tab shell watches it, so at every start), after every purchase, trial
/// and restore (their answers carry it, [replace]), and on [refresh]. Nothing
/// is read while signed out. A failed read keeps what was known; with
/// nothing known, payments count as off.
class SubscriptionController extends Notifier<SubscriptionViewState> {
  @override
  SubscriptionViewState build() {
    final user = ref.watch(authStateProvider.select((s) => s.user?.id));
    ref.watch(userDataReloadsProvider); // read again after the maintenance mode
    if (user == null) return const SubscriptionViewState(status: SubscriptionStatus.signedOut);
    unawaited(Future.microtask(_load));
    return const SubscriptionViewState();
  }

  /// Reads it again; one read at a time.
  Future<void> refresh() async {
    if (state.status == SubscriptionStatus.signedOut || _loading != null) return _loading;
    state = SubscriptionViewState(status: SubscriptionStatus.loading, entitlement: state.entitlement);
    await _load();
  }

  /// The entitlement a purchase, trial or restore answered.
  void replace(Entitlement entitlement) =>
      state = SubscriptionViewState(status: SubscriptionStatus.ready, entitlement: entitlement);

  Future<void>? _loading;

  Future<void> _load() {
    return _loading ??= () async {
      try {
        final e = await ref.read(subscriptionRepositoryProvider).get();
        if (!ref.mounted) return;
        state = SubscriptionViewState(status: SubscriptionStatus.ready, entitlement: e);
      } catch (error, stack) {
        final f = failureOf(error, stack);
        if (!ref.mounted) return;
        AppLog.info('subscription not read: ${f.describe()}');
        state = SubscriptionViewState(status: SubscriptionStatus.failed, entitlement: state.entitlement, failure: f);
      } finally {
        _loading = null;
      }
    }();
  }
}
