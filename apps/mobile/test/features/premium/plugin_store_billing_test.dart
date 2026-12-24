// The adapter over the official in_app_purchase plugin (ADR 0019) against a
// fake of the plugin's platform: which offer is sold, what the purchase
// carries, and that the app never acknowledges a Google Play purchase.
import 'dart:async';

import 'package:atlas_mobile/core/subscription/entitlement.dart';
import 'package:atlas_mobile/features/premium/data/plugin_store_billing.dart';
import 'package:atlas_mobile/features/premium/data/store_billing.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:in_app_purchase_platform_interface/in_app_purchase_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import '../../support/premium_fixtures.dart';

const _ids = StoreProductIds(
  googlePlaySubscription: googleSubscription,
  googlePlayMonthly: 'monthly',
  googlePlayYearly: 'yearly',
  appStoreMonthly: appleMonthly,
  appStoreYearly: appleYearly,
);

class _FakePlatform extends InAppPurchasePlatform with MockPlatformInterfaceMixin {
  final updates = StreamController<List<PurchaseDetails>>.broadcast();
  List<ProductDetails> products = const [];
  final bought = <PurchaseParam>[];
  final completed = <PurchaseDetails>[];
  bool startBuy = true;
  Object? buyError;

  /// What a restore sends on the stream (null: nothing).
  List<PurchaseDetails>? restoreList = const [];
  int restores = 0;

  @override
  Stream<List<PurchaseDetails>> get purchaseStream => updates.stream;

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<ProductDetailsResponse> queryProductDetails(Set<String> identifiers) async => ProductDetailsResponse(
    productDetails: [
      for (final p in products)
        if (identifiers.contains(p.id)) p,
    ],
    notFoundIDs: const [],
  );

  @override
  Future<bool> buyNonConsumable({required PurchaseParam purchaseParam}) async {
    bought.add(purchaseParam);
    if (buyError case final e?) throw e;
    return startBuy;
  }

  @override
  Future<void> completePurchase(PurchaseDetails purchase) async => completed.add(purchase);

  /// Thrown by a restore before its list arrives (StoreKit 2 reports the
  /// transactions it could not verify on another channel than the list).
  Object? restoreError;

  @override
  Future<void> restorePurchases({String? applicationUserName}) async {
    restores++;
    if (restoreError case final e?) {
      if (restoreList case final list?) Timer.run(() => updates.add(list));
      throw e;
    }
    if (restoreList case final list?) updates.add(list);
  }
}

PurchaseDetails _details(
  PurchaseStatus status, {
  String productId = googleSubscription,
  String token = 'gp-token-1',
  bool pendingComplete = false,
  IAPError? error,
}) =>
    PurchaseDetails(
        purchaseID: '2000000123',
        productID: productId,
        verificationData: PurchaseVerificationData(
          localVerificationData: '',
          serverVerificationData: token,
          source: 'test',
        ),
        transactionDate: '0',
        status: status,
      )
      ..pendingCompletePurchase = pendingComplete
      ..error = error;

ProductDetails _apple(String id, String price) =>
    ProductDetails(id: id, title: id, description: '', price: price, rawPrice: 1, currencyCode: 'UZS');

/// Google Play's subscription with these base plans and offers, as the
/// plugin lists it (one entry per offer).
List<GooglePlayProductDetails> _google(List<(String basePlan, String? offer, String price)> offers) =>
    GooglePlayProductDetails.fromProductDetails(
      ProductDetailsWrapper(
        description: '',
        name: 'Premium',
        productId: googleSubscription,
        productType: ProductType.subs,
        title: 'Premium',
        subscriptionOfferDetails: [
          for (final (basePlan, offer, price) in offers)
            SubscriptionOfferDetailsWrapper(
              basePlanId: basePlan,
              offerId: offer,
              offerTags: const [],
              offerIdToken: 'token-$basePlan-$offer',
              pricingPhases: [
                PricingPhaseWrapper(
                  billingCycleCount: 0,
                  billingPeriod: basePlan == 'yearly' ? 'P1Y' : 'P1M',
                  formattedPrice: price,
                  priceAmountMicros: 1,
                  priceCurrencyCode: 'UZS',
                  recurrenceMode: RecurrenceMode.infiniteRecurring,
                ),
              ],
            ),
        ],
      ),
    );

void main() {
  late _FakePlatform platform;
  late InAppPurchase plugin;

  setUpAll(() {
    // Made with no platform registered: the fake below is the platform.
    debugDefaultTargetPlatformOverride = TargetPlatform.fuchsia;
    plugin = InAppPurchase.instance;
    debugDefaultTargetPlatformOverride = null;
  });

  setUp(() => InAppPurchasePlatform.instance = platform = _FakePlatform());

  PluginStoreBilling billing(TargetPlatform target) => PluginStoreBilling(plugin: plugin, target: target);

  test('the platform decides the store; elsewhere none, and nothing is asked', () async {
    expect(billing(TargetPlatform.android).platform, StorePlatform.googlePlay);
    expect(billing(TargetPlatform.iOS).platform, StorePlatform.appStore);
    final none = billing(TargetPlatform.linux);
    expect(none.platform, isNull);
    expect(await none.isAvailable(), isFalse);
    await expectLater(none.offers(_ids), throwsA(isA<StoreFailure>()));
  });

  group('Google Play', () {
    test('each plan is its base plan\'s own offer, never a promotion of it', () async {
      platform.products = _google([
        ('monthly', 'intro', '1 000 so‘m'),
        ('monthly', null, '49 000 so‘m'),
        ('yearly', null, '399 000 so‘m'),
        ('weekly', null, '15 000 so‘m'),
      ]);
      final offers = await billing(TargetPlatform.android).offers(_ids);
      expect(
        [for (final o in offers) (o.plan, o.productId, o.price)],
        [
          (PremiumPlan.monthly, googleSubscription, '49 000 so‘m'),
          (PremiumPlan.yearly, googleSubscription, '399 000 so‘m'),
        ],
      );
    });

    test('the purchase carries the store account token (obfuscatedAccountId)', () async {
      platform.products = _google([('monthly', null, '49 000 so‘m')]);
      final b = billing(TargetPlatform.android);
      final offer = (await b.offers(_ids)).single;
      await b.buy(offer, accountToken: storeToken);
      final param = platform.bought.single;
      expect(param.applicationUserName, storeToken);
      expect((param.productDetails as GooglePlayProductDetails).offerToken, 'token-monthly-null');
    });

    test('the app never acknowledges a purchase: the server does', () async {
      final b = billing(TargetPlatform.android);
      final purchases = <List<StorePurchase>>[];
      final sub = b.purchases.listen(purchases.add);
      addTearDown(sub.cancel);
      platform.updates.add([_details(PurchaseStatus.purchased, pendingComplete: true)]);
      await pumpEventQueue();
      final p = purchases.single.single;
      expect(p.status, StorePurchaseStatus.purchased);
      expect(p.verification, 'gp-token-1');
      await b.finish(p);
      expect(platform.completed, isEmpty, reason: 'completePurchase acknowledges on Android');
    });

    test('Google Play\'s "already owned" is told apart', () async {
      final b = billing(TargetPlatform.android);
      final purchases = <List<StorePurchase>>[];
      final sub = b.purchases.listen(purchases.add);
      addTearDown(sub.cancel);
      platform.updates.add([
        _details(
          PurchaseStatus.error,
          token: '',
          error: IAPError(source: 'google_play', code: 'purchase_error', message: 'BillingResponse.itemAlreadyOwned'),
        ),
      ]);
      await pumpEventQueue();
      final p = purchases.single.single;
      expect(p.status, StorePurchaseStatus.failed);
      expect(p.alreadyOwned, isTrue);
      expect(p.verification, isNull);
    });

    test('a sheet that does not open is a failure, never a wait', () async {
      platform
        ..products = _google([('monthly', null, '49 000 so‘m')])
        ..startBuy = false;
      final b = billing(TargetPlatform.android);
      final offer = (await b.offers(_ids)).single;
      // Past purchases cannot be read here (no Android addition): a plain failure.
      await expectLater(
        b.buy(offer, accountToken: storeToken),
        throwsA(isA<StoreFailure>().having((f) => f.kind, 'kind', StoreFailureKind.failed)),
      );
    });
  });

  group('the App Store', () {
    test('the plans are the server\'s two products with the store\'s prices', () async {
      platform.products = [_apple(appleYearly, '399 000 UZS'), _apple(appleMonthly, '49 000 UZS'), _apple('x', '1')];
      final offers = await billing(TargetPlatform.iOS).offers(_ids);
      expect(
        [for (final o in offers) (o.plan, o.productId, o.price)],
        [(PremiumPlan.monthly, appleMonthly, '49 000 UZS'), (PremiumPlan.yearly, appleYearly, '399 000 UZS')],
      );
    });

    test('the purchase carries the store account token (appAccountToken)', () async {
      platform.products = [_apple(appleMonthly, '49 000 UZS')];
      final b = billing(TargetPlatform.iOS);
      await b.buy((await b.offers(_ids)).single, accountToken: storeToken);
      expect(platform.bought.single.applicationUserName, storeToken);
    });

    test('an unfinished transaction of the product: already owned', () async {
      platform
        ..products = [_apple(appleMonthly, '49 000 UZS')]
        ..buyError = PlatformException(code: 'storekit_duplicate_product_object');
      final b = billing(TargetPlatform.iOS);
      await expectLater(
        b.buy((await b.offers(_ids)).single, accountToken: storeToken),
        throwsA(isA<StoreFailure>().having((f) => f.kind, 'kind', StoreFailureKind.alreadyOwned)),
      );
    });

    test('a transaction is finished only when the store waits for it', () async {
      final b = billing(TargetPlatform.iOS);
      final purchases = <List<StorePurchase>>[];
      final sub = b.purchases.listen(purchases.add);
      addTearDown(sub.cancel);
      platform.updates.add([
        _details(PurchaseStatus.purchased, productId: appleMonthly, token: 'jws-1', pendingComplete: true),
        _details(PurchaseStatus.restored, productId: appleMonthly, token: 'jws-2'),
      ]);
      await pumpEventQueue();
      final [waiting, done] = purchases.single;
      await b.finish(waiting);
      await b.finish(done);
      expect([for (final p in platform.completed) p.verificationData.serverVerificationData], ['jws-1']);
    });
  });

  group('restore', () {
    test('the list the store sends, possibly empty', () async {
      final b = billing(TargetPlatform.android);
      expect(await b.restore(), isEmpty);
      platform.restoreList = [_details(PurchaseStatus.restored), _details(PurchaseStatus.restored, token: 'gp-2')];
      final found = await b.restore();
      expect(
        [for (final p in found) (p.status, p.verification)],
        [(StorePurchaseStatus.restored, 'gp-token-1'), (StorePurchaseStatus.restored, 'gp-2')],
      );
    });

    test('the iPhone reports unverified transactions before the list: those it sent count', () async {
      platform
        ..restoreError = PlatformException(code: 'storekit2_restore_failed')
        ..restoreList = [_details(PurchaseStatus.restored, productId: appleYearly, token: 'jws-9')];
      final found = await billing(TargetPlatform.iOS).restore();
      expect([for (final p in found) p.verification], ['jws-9']);
    });

    test('an error with no list after it: a failure, not a wait for ever', () {
      return runZoned(
        () async {
          platform
            ..restoreError = PlatformException(code: 'storekit2_restore_failed')
            ..restoreList = null;
          await expectLater(
            billing(TargetPlatform.iOS).restore(),
            throwsA(isA<StoreFailure>().having((f) => f.kind, 'kind', StoreFailureKind.failed)),
          );
        },
        zoneSpecification: ZoneSpecification(
          createTimer: (self, parent, zone, duration, callback) => parent.createTimer(zone, Duration.zero, callback),
        ),
      );
    });

    test('Google Play lists a purchase still waiting for its payment as restored: told as pending', () async {
      platform.restoreList = [
        ...GooglePlayPurchaseDetails.fromPurchase(_googlePurchase(PurchaseStateWrapper.pending, 'gp-waiting')),
        ...GooglePlayPurchaseDetails.fromPurchase(_googlePurchase(PurchaseStateWrapper.purchased, 'gp-paid')),
      ].map((d) => d..status = PurchaseStatus.restored).toList();
      final found = await billing(TargetPlatform.android).restore();
      expect(
        [for (final p in found) (p.status, p.verification)],
        [(StorePurchaseStatus.pending, 'gp-waiting'), (StorePurchaseStatus.restored, 'gp-paid')],
      );
    });

    test('no list from the store: a timeout, not a wait for ever', () {
      return runZoned(
        () async {
          platform.restoreList = null;
          await expectLater(
            billing(TargetPlatform.android).restore(),
            throwsA(isA<StoreFailure>().having((f) => f.kind, 'kind', StoreFailureKind.timeout)),
          );
        },
        zoneSpecification: ZoneSpecification(
          // The restore's wait passes at once.
          createTimer: (self, parent, zone, duration, callback) => parent.createTimer(zone, Duration.zero, callback),
        ),
      );
    });
  });
}

/// A Google Play purchase of the subscription in [state], as the Billing
/// Library reports it.
PurchaseWrapper _googlePurchase(PurchaseStateWrapper state, String token) => PurchaseWrapper(
  orderId: 'GPA.1',
  packageName: 'uz.lookly.app',
  purchaseTime: 0,
  purchaseToken: token,
  signature: '',
  products: const [googleSubscription],
  isAutoRenewing: true,
  originalJson: '{}',
  isAcknowledged: false,
  purchaseState: state,
);
