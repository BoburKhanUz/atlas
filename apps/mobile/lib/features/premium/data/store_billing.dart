import 'package:flutter/foundation.dart';

import '../../../core/subscription/entitlement.dart';

/// Which store this app sells through.
enum StorePlatform { googlePlay, appStore }

/// One plan as the store sells it, with the store's own localized price
/// (never a price from our server: store rules).
@immutable
final class StoreOffer {
  const StoreOffer({required this.plan, required this.productId, required this.price, this.handle});

  final PremiumPlan plan;

  /// Google Play: the subscription's id; the App Store: the plan's product.
  final String productId;

  /// As the store formats it for the phone's country and language.
  final String price;

  /// The store plugin's own object, given back to it to buy.
  final Object? handle;
}

enum StorePurchaseStatus { pending, purchased, restored, cancelled, failed }

/// A purchase the store reports: one of the user's own, or the result of
/// restoring them.
@immutable
final class StorePurchase {
  const StorePurchase({
    required this.status,
    required this.productId,
    this.verification,
    this.alreadyOwned = false,
    this.handle,
  });

  final StorePurchaseStatus status;
  final String productId;

  /// What the server verifies: Google Play's purchase token, StoreKit 2's
  /// signed transaction (JWS). Never logged.
  final String? verification;

  /// The store refused because the user already has this subscription.
  final bool alreadyOwned;

  /// The store plugin's own object, given back to it to finish.
  final Object? handle;
}

enum StoreFailureKind {
  /// The store cannot sell on this phone now (no store account, billing
  /// unavailable, not a phone with a store).
  unavailable,

  /// The user already has this subscription.
  alreadyOwned,

  /// The store did not answer in time.
  timeout,

  /// Anything else the store refused.
  failed,
}

/// A store call that did not succeed. Its details stay in the log by kind;
/// the user sees a message for [kind].
final class StoreFailure implements Exception {
  const StoreFailure(this.kind, [this.code]);
  final StoreFailureKind kind;

  /// The store's own error code, for the log only.
  final String? code;

  @override
  String toString() => 'StoreFailure(${kind.name}${code == null ? '' : ', $code'})';
}

/// The phone's store (Google Play Billing, StoreKit 2) behind one interface
/// (ADR 0019): the app's code and its tests never touch the platform
/// channels themselves.
abstract interface class StoreBilling {
  /// Null on a phone without a store this app sells through.
  StorePlatform? get platform;

  /// Every purchase update the store sends: a purchase made now, one
  /// pending that completed, one left unfinished from before (StoreKit
  /// sends those at start).
  Stream<List<StorePurchase>> get purchases;

  Future<bool> isAvailable();

  /// The monthly and yearly offer for [ids], those the store has.
  Future<List<StoreOffer>> offers(StoreProductIds ids);

  /// Opens the store's purchase sheet for [offer], with the user's store
  /// account token. The result arrives on [purchases]. Throws
  /// [StoreFailure].
  Future<void> buy(StoreOffer offer, {required String accountToken});

  /// The user's subscriptions the store knows on this phone (possibly
  /// none). Throws [StoreFailure].
  Future<List<StorePurchase>> restore();

  /// Tells the store the purchase is delivered. StoreKit: the transaction
  /// is finished. Google Play: nothing; the server acknowledges it.
  Future<void> finish(StorePurchase purchase);
}
