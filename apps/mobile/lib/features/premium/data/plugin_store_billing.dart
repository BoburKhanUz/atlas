import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart' show PurchaseStateWrapper;
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

import '../../../core/logging/app_log.dart';
import '../../../core/subscription/entitlement.dart';
import 'store_billing.dart';

/// [StoreBilling] through the official `in_app_purchase` plugin (ADR 0019):
/// Google Play Billing on Android, StoreKit 2 on the iPhone.
///
/// - Android: the purchase carries the user's store account token as
///   `obfuscatedAccountId`; the app never acknowledges a purchase
///   (`completePurchase` would): the server does, after it verified it
///   (docs/plan/B11.md).
/// - iPhone: the token is StoreKit's `appAccountToken`; a transaction is
///   finished only after the server recorded it ([finish]).
class PluginStoreBilling implements StoreBilling {
  PluginStoreBilling({InAppPurchase? plugin, TargetPlatform? target})
    : _target = target ?? defaultTargetPlatform,
      _pluginOrNull = plugin;

  final TargetPlatform _target;
  InAppPurchase? _pluginOrNull;

  /// Made on first use: creating it registers the platform's store.
  InAppPurchase get _plugin => _pluginOrNull ??= InAppPurchase.instance;

  /// A store call that does not answer within this is a failure.
  static const callTimeout = Duration(seconds: 30);

  /// How long a restore's list may follow the end of the restore call.
  static const restoreListWait = Duration(seconds: 5);

  @override
  StorePlatform? get platform => switch (_target) {
    TargetPlatform.android => StorePlatform.googlePlay,
    TargetPlatform.iOS => StorePlatform.appStore,
    _ => null,
  };

  @override
  Stream<List<StorePurchase>> get purchases {
    if (platform == null) return const Stream.empty();
    return _plugin.purchaseStream.map((list) => [for (final p in list) _purchase(p)]);
  }

  @override
  Future<bool> isAvailable() async {
    if (platform == null) return false;
    try {
      return await _plugin.isAvailable().timeout(callTimeout);
    } on Object catch (e) {
      AppLog.warn('store availability not known (${e.runtimeType})');
      return false;
    }
  }

  @override
  Future<List<StoreOffer>> offers(StoreProductIds ids) async {
    final store = platform;
    if (store == null) throw const StoreFailure(StoreFailureKind.unavailable);
    final ProductDetailsResponse r;
    try {
      r = await _plugin
          .queryProductDetails(switch (store) {
            StorePlatform.googlePlay => {ids.googlePlaySubscription},
            StorePlatform.appStore => {ids.appStoreMonthly, ids.appStoreYearly},
          })
          .timeout(callTimeout);
    } on TimeoutException {
      throw const StoreFailure(StoreFailureKind.timeout);
    } on PlatformException catch (e) {
      throw StoreFailure(StoreFailureKind.failed, e.code);
    }
    if (r.error case final error?) throw StoreFailure(StoreFailureKind.failed, error.code);
    return switch (store) {
      StorePlatform.googlePlay => _googleOffers(r.productDetails, ids),
      StorePlatform.appStore => [
        for (final (plan, id) in [(PremiumPlan.monthly, ids.appStoreMonthly), (PremiumPlan.yearly, ids.appStoreYearly)])
          if (r.productDetails.where((d) => d.id == id).firstOrNull case final d?)
            StoreOffer(plan: plan, productId: d.id, price: d.price, handle: d),
      ],
    };
  }

  /// Google Play lists one entry per offer of the subscription: each plan
  /// is its base plan's own offer (no offer id), not a promotion of it.
  static List<StoreOffer> _googleOffers(List<ProductDetails> details, StoreProductIds ids) => [
    for (final (plan, basePlan) in [
      (PremiumPlan.monthly, ids.googlePlayMonthly),
      (PremiumPlan.yearly, ids.googlePlayYearly),
    ])
      if (details.whereType<GooglePlayProductDetails>().where((d) {
            final index = d.subscriptionIndex;
            final offers = d.productDetails.subscriptionOfferDetails;
            if (d.id != ids.googlePlaySubscription || index == null || offers == null) return false;
            return offers[index].basePlanId == basePlan && offers[index].offerId == null;
          }).firstOrNull
          case final d?)
        StoreOffer(plan: plan, productId: d.id, price: d.price, handle: d),
  ];

  @override
  Future<void> buy(StoreOffer offer, {required String accountToken}) async {
    final details = offer.handle;
    if (platform == null || details is! ProductDetails) throw const StoreFailure(StoreFailureKind.unavailable);
    final bool started;
    try {
      started = await _plugin
          .buyNonConsumable(
            purchaseParam: PurchaseParam(productDetails: details, applicationUserName: accountToken),
          )
          .timeout(platform == StorePlatform.appStore ? const Duration(minutes: 10) : callTimeout);
    } on TimeoutException {
      throw const StoreFailure(StoreFailureKind.timeout);
    } on PlatformException catch (e) {
      // StoreKit: a transaction of this product is still unfinished, so the
      // user has it already.
      if (e.code == 'storekit_duplicate_product_object') {
        throw StoreFailure(StoreFailureKind.alreadyOwned, e.code);
      }
      throw StoreFailure(StoreFailureKind.failed, e.code);
    }
    if (started) return;
    // Google Play refused to open its sheet: most often the user already has
    // the subscription.
    if (platform == StorePlatform.googlePlay && await _ownedOnGooglePlay(offer.productId)) {
      throw const StoreFailure(StoreFailureKind.alreadyOwned);
    }
    throw const StoreFailure(StoreFailureKind.failed);
  }

  Future<bool> _ownedOnGooglePlay(String productId) async {
    try {
      final past = await _plugin
          .getPlatformAddition<InAppPurchaseAndroidPlatformAddition>()
          .queryPastPurchases()
          .timeout(callTimeout);
      return past.pastPurchases.any((p) => p.productID == productId);
    } on Object catch (e) {
      AppLog.warn('past store purchases not read (${e.runtimeType})');
      return false;
    }
  }

  @override
  Future<List<StorePurchase>> restore() async {
    if (platform == null) throw const StoreFailure(StoreFailureKind.unavailable);
    // Both stores answer a restore with one list on the purchase stream
    // (possibly empty), every purchase in it marked restored.
    final list = Completer<List<StorePurchase>>();
    final sub = _plugin.purchaseStream.listen((purchases) {
      if (!list.isCompleted && purchases.every((p) => p.status == PurchaseStatus.restored)) {
        list.complete([for (final p in purchases) _purchase(p)]);
      }
    });
    try {
      try {
        await _plugin.restorePurchases().timeout(callTimeout);
      } on TimeoutException {
        throw const StoreFailure(StoreFailureKind.timeout);
      } on Object catch (e) {
        // StoreKit 2 sends the purchases it could verify, then reports the
        // others as an error (`storekit2_restore_failed`); the two come on
        // separate channels, so the error can arrive first. Those it sent
        // count: the list is waited for as after a success.
        final code = e is PlatformException ? e.code : '${e.runtimeType}';
        AppLog.info('store restore reported an error ($code)');
        return await list.future.timeout(
          restoreListWait,
          onTimeout: () => throw StoreFailure(StoreFailureKind.failed, code),
        );
      }
      return await list.future.timeout(
        restoreListWait,
        onTimeout: () => throw const StoreFailure(StoreFailureKind.timeout),
      );
    } finally {
      await sub.cancel();
    }
  }

  @override
  Future<void> finish(StorePurchase purchase) async {
    // Google Play: the server acknowledges; acknowledging here would let a
    // purchase the server never saw count as delivered.
    if (platform != StorePlatform.appStore) return;
    final details = purchase.handle;
    if (details is! PurchaseDetails || !details.pendingCompletePurchase) return;
    await _plugin.completePurchase(details).timeout(callTimeout);
  }

  static StorePurchase _purchase(PurchaseDetails p) {
    final token = p.verificationData.serverVerificationData;
    return StorePurchase(
      status: switch (p.status) {
        // Google Play lists a purchase still waiting for its payment among
        // the restored ones: it is told as pending, never sent.
        _
            when p is GooglePlayPurchaseDetails &&
                p.billingClientPurchase.purchaseState == PurchaseStateWrapper.pending =>
          StorePurchaseStatus.pending,
        PurchaseStatus.pending => StorePurchaseStatus.pending,
        PurchaseStatus.purchased => StorePurchaseStatus.purchased,
        PurchaseStatus.restored => StorePurchaseStatus.restored,
        PurchaseStatus.canceled => StorePurchaseStatus.cancelled,
        PurchaseStatus.error => StorePurchaseStatus.failed,
      },
      productId: p.productID,
      verification: token.isEmpty ? null : token,
      // Google Play's answer when the user already has the subscription.
      alreadyOwned: p.error?.message.contains('itemAlreadyOwned') ?? false,
      handle: p,
    );
  }
}
