import 'package:atlas_api/atlas_api.dart' as api;
import 'package:built_collection/built_collection.dart';

import '../../../core/network/api_client.dart';
import '../../../core/subscription/entitlement.dart';
import '../../../core/subscription/subscription_repository.dart';
import 'store_billing.dart';

/// What a restore applied: the entitlement after it, how many purchases
/// give or extend Premium now ([restored]) and how many gave nothing
/// ([skipped]: not valid, another account's, refunded or ended).
typedef RestoreResult = ({Entitlement entitlement, int restored, int skipped});

/// The Premium calls that change something (B11): the trial, a store
/// purchase and a restore, each answering the entitlement. Throws
/// `ApiFailure`. None of them is retried by itself.
class PremiumRepository {
  PremiumRepository(this._client);
  final AtlasApiClient _client;

  /// The server's own 7-day trial (not a store trial).
  Future<Entitlement> startTrial() async {
    final r = await _client.call((a) => a.getSubscriptionApi().startSubscriptionTrial());
    return entitlementFromApi(r.subscription);
  }

  /// A purchase from [store], to be verified and applied.
  Future<Entitlement> submit(StorePlatform store, StorePurchase purchase) async {
    final token = purchase.verification;
    if (token == null) throw ArgumentError('a purchase without its verification data');
    final r = await _client.call(
      (a) => switch (store) {
        StorePlatform.googlePlay => a.getSubscriptionApi().submitGooglePurchase(
          googlePurchaseRequest: api.GooglePurchaseRequest(
            (b) => b
              ..productId = purchase.productId
              ..purchaseToken = token,
          ),
        ),
        StorePlatform.appStore => a.getSubscriptionApi().submitApplePurchase(
          applePurchaseRequest: api.ApplePurchaseRequest((b) => b..signedTransaction = token),
        ),
      },
    );
    return entitlementFromApi(r.subscription);
  }

  /// The store's purchases on this phone (1 to [maxRestore], each with its
  /// verification data), each verified on its own.
  Future<RestoreResult> restore(StorePlatform store, List<StorePurchase> purchases) async {
    final r = await _client.call(
      (a) => a.getSubscriptionApi().restorePurchases(
        restorePurchasesRequest: api.RestorePurchasesRequest(
          (b) => b
            ..platform = switch (store) {
              StorePlatform.googlePlay => api.RestorePurchasesRequestPlatformEnum.android,
              StorePlatform.appStore => api.RestorePurchasesRequestPlatformEnum.ios,
            }
            ..purchases = ListBuilder([
              for (final p in purchases)
                api.RestorePurchase(
                  (b) => switch (store) {
                    StorePlatform.googlePlay =>
                      b
                        ..productId = p.productId
                        ..purchaseToken = p.verification,
                    StorePlatform.appStore => b..signedTransaction = p.verification,
                  },
                ),
            ]),
        ),
      ),
    );
    return (entitlement: entitlementFromApi(r.subscription), restored: r.restored, skipped: r.skipped);
  }

  /// The most purchases one restore may send (the contract's `maxItems`).
  static const maxRestore = 10;
}
