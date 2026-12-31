import 'package:atlas_api/atlas_api.dart' as api;

import '../network/api_client.dart';
import 'entitlement.dart';

/// Reads the caller's Premium (`GET /api/v1/subscription`, B11). Throws
/// `ApiFailure`.
class SubscriptionRepository {
  SubscriptionRepository(this._client);
  final AtlasApiClient _client;

  Future<Entitlement> get() async {
    final r = await _client.call((a) => a.getSubscriptionApi().getSubscription());
    return entitlementFromApi(r.subscription);
  }
}

/// The contract's entitlement as the app's [Entitlement]; the premium
/// feature's purchase calls answer the same model. A value the app does not
/// know reads as the plainest one: an unknown tier as free, an unknown state
/// as none, an unknown feature is left out.
Entitlement entitlementFromApi(api.SubscriptionEntitlement e) {
  TierLimits limits(api.SubscriptionLimits l) => TierLimits(
    stylistChat: l.stylistChat,
    outfitExplanation: l.outfitExplanation,
    clothingAnalysis: l.clothingAnalysis,
    colorAnalysis: l.colorAnalysis,
    purchaseCheck: l.purchaseCheck,
    wardrobeItems: l.wardrobeItems,
  );
  PremiumFeature? feature(api.PremiumFeature f) => switch (f) {
    api.PremiumFeature.colorProfile => PremiumFeature.colorProfile,
    api.PremiumFeature.wardrobeInsights => PremiumFeature.wardrobeInsights,
    api.PremiumFeature.unlimitedWardrobe => PremiumFeature.unlimitedWardrobe,
    api.PremiumFeature.calendar => PremiumFeature.calendar,
    api.PremiumFeature.buyingAdvisor => PremiumFeature.buyingAdvisor,
    _ => null,
  };
  final products = e.storeProducts;
  return Entitlement(
    paymentsEnabled: e.paymentsEnabled,
    tier: e.tier == api.SubscriptionEntitlementTierEnum.premium ? PremiumTier.premium : PremiumTier.free,
    state: switch (e.state) {
      api.SubscriptionState.trial => PremiumState.trial,
      api.SubscriptionState.active => PremiumState.active,
      api.SubscriptionState.expired => PremiumState.expired,
      api.SubscriptionState.refunded => PremiumState.refunded,
      _ => PremiumState.none,
    },
    source: switch (e.source_) {
      api.EntitlementSource.trial => PremiumSource.trial,
      api.EntitlementSource.website => PremiumSource.website,
      api.EntitlementSource.googlePlay => PremiumSource.googlePlay,
      api.EntitlementSource.appStore => PremiumSource.appStore,
      _ => null,
    },
    plan: switch (e.plan) {
      api.SubscriptionPlan.trial => PremiumPlan.trial,
      api.SubscriptionPlan.monthly => PremiumPlan.monthly,
      api.SubscriptionPlan.yearly => PremiumPlan.yearly,
      _ => null,
    },
    endsAt: e.endsAt?.toUtc(),
    autoRenew: e.autoRenew,
    trialAvailable: e.trialAvailable,
    trialDays: switch (e.trialDays) {
      api.SubscriptionEntitlementTrialDaysEnum.number7 => 7,
      _ => null,
    },
    limits: limits(e.limits),
    premiumLimits: switch (e.premiumLimits) {
      final l? => limits(l),
      null => null,
    },
    lockedFeatures: {for (final f in e.lockedFeatures) ?feature(f)},
    premiumFeatures: [for (final f in e.premiumFeatures) ?feature(f)],
    storeAccountToken: e.storeAccountToken,
    storeProducts: StoreProductIds(
      googlePlaySubscription: products.googlePlaySubscriptionId,
      googlePlayMonthly: products.googlePlayBasePlans.monthly,
      googlePlayYearly: products.googlePlayBasePlans.yearly,
      appStoreMonthly: products.appStoreProductIds.monthly,
      appStoreYearly: products.appStoreProductIds.yearly,
    ),
  );
}
