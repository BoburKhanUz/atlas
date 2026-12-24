import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_log.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/subscription/entitlement.dart';
import '../../../core/subscription/providers.dart';
import '../data/store_billing.dart';
import '../providers.dart';

enum StoreOffersStatus {
  loading,
  ready,

  /// The store cannot sell here now, or has none of the products yet.
  unavailable,

  /// The store did not answer, or refused: try again.
  failed,
}

@immutable
final class StoreOffersState {
  const StoreOffersState({this.status = StoreOffersStatus.loading, this.offers = const []});
  final StoreOffersStatus status;
  final List<StoreOffer> offers;

  StoreOffer? of(PremiumPlan plan) => offers.where((o) => o.plan == plan).firstOrNull;
}

/// The store's own prices of the products the server names (the paywall's
/// plans): asked when the paywall opens, never while payments are off.
class StoreOffersController extends Notifier<StoreOffersState> {
  @override
  StoreOffersState build() {
    final ids = ref.watch(subscriptionProvider.select((s) => s.onSale ? s.entitlement?.storeProducts : null));
    if (ids != null) unawaited(Future.microtask(() => _load(ids)));
    return const StoreOffersState();
  }

  Future<void> retry() async {
    final ids = ref.read(subscriptionProvider).entitlement?.storeProducts;
    if (ids == null || state.status == StoreOffersStatus.loading) return;
    state = const StoreOffersState();
    await _load(ids);
  }

  Future<void> _load(StoreProductIds ids) async {
    final store = ref.read(storeBillingProvider);
    try {
      if (store.platform == null || !await store.isAvailable()) {
        if (ref.mounted) state = const StoreOffersState(status: StoreOffersStatus.unavailable);
        return;
      }
      final offers = await store.offers(ids);
      if (!ref.mounted) return;
      state = StoreOffersState(
        status: offers.isEmpty ? StoreOffersStatus.unavailable : StoreOffersStatus.ready,
        offers: offers,
      );
    } on StoreFailure catch (f) {
      AppLog.info('store prices not read: $f');
      if (ref.mounted) {
        state = StoreOffersState(
          status: f.kind == StoreFailureKind.unavailable ? StoreOffersStatus.unavailable : StoreOffersStatus.failed,
        );
      }
    } catch (error, stack) {
      failureOf(error, stack);
      if (ref.mounted) state = const StoreOffersState(status: StoreOffersStatus.failed);
    }
  }
}
