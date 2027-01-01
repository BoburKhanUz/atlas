// The server's entitlement as the app reads it, and what the paywall lists
// from it (B11).
import 'package:atlas_api/atlas_api.dart' show SubscriptionEntitlement, standardSerializers;
import 'package:atlas_mobile/core/subscription/entitlement.dart';
import 'package:atlas_mobile/core/subscription/subscription_repository.dart';
import 'package:atlas_mobile/features/premium/domain/premium_benefits.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/premium_fixtures.dart';

Entitlement _read(Map<String, Object?> json) =>
    entitlementFromApi(standardSerializers.deserializeWith(SubscriptionEntitlement.serializer, json)!);

void main() {
  test('the contract\'s answer read whole', () {
    final e = _read(
      (premiumJson(state: 'trial', source: 'trial', plan: 'trial', endsAt: '2026-10-12T15:00:00+05:00')['subscription']!
          as Map<String, Object?>),
    );
    expect(e.paymentsEnabled, isTrue);
    expect(
      (e.tier, e.state, e.source, e.plan),
      (PremiumTier.premium, PremiumState.trial, PremiumSource.trial, PremiumPlan.trial),
    );
    expect(e.endsAt, DateTime.utc(2026, 10, 12, 10));
    expect(e.endsAt!.isUtc, isTrue);
    expect(e.isPremium, isTrue);
    expect(e.canBuy, isTrue, reason: 'a plan can be bought during the trial');
    expect(e.storeAccountToken, storeToken);
    expect(e.storeProducts.googlePlaySubscription, googleSubscription);
    expect(e.storeProducts.appStoreYearly, appleYearly);
    expect(e.trialDays, 7);
  });

  test('the trial\'s length is the server\'s; one this app does not know reads as none', () {
    final json = entitlementJson(payments: true)..['trialDays'] = 14;
    expect(_read(json).trialDays, isNull);
    expect(_read(entitlementJson(payments: true)).trialDays, 7);
  });

  test('payments off: nothing to buy, nothing listed', () {
    final e = _read(entitlementJson());
    expect(e.paymentsEnabled, isFalse);
    expect(e.canBuy, isFalse);
    expect(e.premiumLimits, isNull);
    expect(e.storeAccountToken, isNull);
    expect(premiumBenefits(e, colorProfile: true, buyingAdvisor: false), isEmpty);
  });

  test('a free user: the unlimited wardrobe, each limit Premium raises, then the other Premium-only features', () {
    final e = _read(entitlementJson(payments: true, premiumFeatures: ['unlimitedWardrobe', 'calendar']));
    expect(e.canBuy, isTrue);
    expect(premiumBenefits(e, colorProfile: true, buyingAdvisor: false), const [
      FeatureBenefit(PremiumFeature.unlimitedWardrobe, freeLimit: 10),
      LimitBenefit(AiKind.stylistChat, premium: 50, free: 10),
      LimitBenefit(AiKind.outfitExplanation, premium: 30, free: 10),
      LimitBenefit(AiKind.clothingAnalysis, premium: 50, free: 30),
      FeatureBenefit(PremiumFeature.calendar),
    ]);
  });

  test('a Premium user: Premium\'s own limits, no free wardrobe limit', () {
    final e = _read(premiumJson()['subscription']! as Map<String, Object?>);
    expect(e.canBuy, isFalse, reason: 'an active subscription is not sold again');
    expect(premiumBenefits(e, colorProfile: true, buyingAdvisor: false), const [
      FeatureBenefit(PremiumFeature.unlimitedWardrobe),
      LimitBenefit(AiKind.stylistChat, premium: 50),
      LimitBenefit(AiKind.outfitExplanation, premium: 30),
      LimitBenefit(AiKind.clothingAnalysis, premium: 50),
      LimitBenefit(AiKind.colorAnalysis, premium: 10),
      FeatureBenefit(PremiumFeature.colorProfile),
      FeatureBenefit(PremiumFeature.wardrobeInsights),
    ]);
  });

  test('the colour profile switched off: neither it nor its daily limit is listed', () {
    final e = _read(premiumJson()['subscription']! as Map<String, Object?>);
    expect(premiumBenefits(e, colorProfile: false, buyingAdvisor: false), const [
      FeatureBenefit(PremiumFeature.unlimitedWardrobe),
      LimitBenefit(AiKind.stylistChat, premium: 50),
      LimitBenefit(AiKind.outfitExplanation, premium: 30),
      LimitBenefit(AiKind.clothingAnalysis, premium: 50),
      FeatureBenefit(PremiumFeature.wardrobeInsights),
    ]);
  });

  test('the buying check: listed with its limit and as a feature only while it is switched on (BA2)', () {
    final e = _read(entitlementJson(payments: true, premiumFeatures: ['buyingAdvisor']));
    expect(e.premiumFeatures, [PremiumFeature.buyingAdvisor]);
    expect(premiumBenefits(e, colorProfile: true, buyingAdvisor: true), const [
      LimitBenefit(AiKind.stylistChat, premium: 50, free: 10),
      LimitBenefit(AiKind.outfitExplanation, premium: 30, free: 10),
      LimitBenefit(AiKind.clothingAnalysis, premium: 50, free: 30),
      LimitBenefit(AiKind.purchaseCheck, premium: 20, free: 3),
      FeatureBenefit(PremiumFeature.buyingAdvisor),
    ]);
    expect(premiumBenefits(e, colorProfile: true, buyingAdvisor: false), const [
      LimitBenefit(AiKind.stylistChat, premium: 50, free: 10),
      LimitBenefit(AiKind.outfitExplanation, premium: 30, free: 10),
      LimitBenefit(AiKind.clothingAnalysis, premium: 50, free: 30),
    ]);
  });
}
