import 'package:flutter/foundation.dart';

/// The caller's Premium as the server answers it (B11, docs/plan/B11.md,
/// `GET /api/v1/subscription`). The app's own model: screens never see the
/// generated one.
enum PremiumTier { free, premium }

/// none: never had Premium; trial: in the free trial; active: a paid
/// Premium runs; expired: the last one ended by time; refunded: the last one
/// was taken back.
enum PremiumState { none, trial, active, expired, refunded }

/// What gave the Premium, as the app is told: the trial, a payment on the
/// website (the app is not told how), or a store subscription.
enum PremiumSource { trial, website, googlePlay, appStore }

enum PremiumPlan { trial, monthly, yearly }

/// A feature the admin panel can make Premium-only.
enum PremiumFeature { colorProfile, wardrobeInsights, unlimitedWardrobe, calendar, buyingAdvisor }

/// Daily AI limits per kind and how many wardrobe items can be added
/// ([wardrobeItems] null: no limit of the tier's own).
@immutable
final class TierLimits {
  const TierLimits({
    required this.stylistChat,
    required this.outfitExplanation,
    required this.clothingAnalysis,
    required this.colorAnalysis,
    required this.purchaseCheck,
    required this.wardrobeItems,
  });

  final int stylistChat;
  final int outfitExplanation;
  final int clothingAnalysis;
  final int colorAnalysis;

  /// Checks of a garment before buying it (BA2).
  final int purchaseCheck;
  final int? wardrobeItems;

  @override
  bool operator ==(Object other) =>
      other is TierLimits &&
      other.stylistChat == stylistChat &&
      other.outfitExplanation == outfitExplanation &&
      other.clothingAnalysis == clothingAnalysis &&
      other.colorAnalysis == colorAnalysis &&
      other.purchaseCheck == purchaseCheck &&
      other.wardrobeItems == wardrobeItems;

  @override
  int get hashCode =>
      Object.hash(stylistChat, outfitExplanation, clothingAnalysis, colorAnalysis, purchaseCheck, wardrobeItems);
}

/// The store products Premium is sold as: Google Play's subscription and its
/// base plan per plan, the App Store's product per plan.
@immutable
final class StoreProductIds {
  const StoreProductIds({
    required this.googlePlaySubscription,
    required this.googlePlayMonthly,
    required this.googlePlayYearly,
    required this.appStoreMonthly,
    required this.appStoreYearly,
  });

  final String googlePlaySubscription;
  final String googlePlayMonthly;
  final String googlePlayYearly;
  final String appStoreMonthly;
  final String appStoreYearly;

  @override
  bool operator ==(Object other) =>
      other is StoreProductIds &&
      other.googlePlaySubscription == googlePlaySubscription &&
      other.googlePlayMonthly == googlePlayMonthly &&
      other.googlePlayYearly == googlePlayYearly &&
      other.appStoreMonthly == appStoreMonthly &&
      other.appStoreYearly == appStoreYearly;

  @override
  int get hashCode =>
      Object.hash(googlePlaySubscription, googlePlayMonthly, googlePlayYearly, appStoreMonthly, appStoreYearly);
}

/// The caller's entitlement. While [paymentsEnabled] is false nothing is
/// sold and nothing is locked: the app shows nothing of Premium.
@immutable
final class Entitlement {
  const Entitlement({
    required this.paymentsEnabled,
    required this.tier,
    required this.state,
    required this.source,
    required this.plan,
    required this.endsAt,
    required this.autoRenew,
    required this.trialAvailable,
    required this.trialDays,
    required this.limits,
    required this.premiumLimits,
    required this.lockedFeatures,
    required this.premiumFeatures,
    required this.storeAccountToken,
    required this.storeProducts,
  });

  final bool paymentsEnabled;
  final PremiumTier tier;
  final PremiumState state;
  final PremiumSource? source;
  final PremiumPlan? plan;

  /// When the Premium running now ends, or when the last one ended.
  final DateTime? endsAt;

  /// A store subscription that will renew by itself.
  final bool autoRenew;
  final bool trialAvailable;

  /// The trial's length in days, as the server says; null for a length this
  /// app does not know (the trial is then offered without a number).
  final int? trialDays;

  /// The caller's own limits now.
  final TierLimits limits;

  /// What Premium gives; null while payments are off.
  final TierLimits? premiumLimits;
  final Set<PremiumFeature> lockedFeatures;

  /// What only Premium has now (the paywall lists them).
  final List<PremiumFeature> premiumFeatures;

  /// Given to the store with every purchase (Google's obfuscatedAccountId,
  /// StoreKit's appAccountToken).
  final String? storeAccountToken;
  final StoreProductIds storeProducts;

  bool get isPremium => tier == PremiumTier.premium;

  /// The paywall's offer is for this user: payments are on and Premium is
  /// not running (a trial may still be followed by a purchase).
  bool get canBuy => paymentsEnabled && (!isPremium || state == PremiumState.trial);

  @override
  bool operator ==(Object other) =>
      other is Entitlement &&
      other.paymentsEnabled == paymentsEnabled &&
      other.tier == tier &&
      other.state == state &&
      other.source == source &&
      other.plan == plan &&
      other.endsAt == endsAt &&
      other.autoRenew == autoRenew &&
      other.trialAvailable == trialAvailable &&
      other.trialDays == trialDays &&
      other.limits == limits &&
      other.premiumLimits == premiumLimits &&
      setEquals(other.lockedFeatures, lockedFeatures) &&
      listEquals(other.premiumFeatures, premiumFeatures) &&
      other.storeAccountToken == storeAccountToken &&
      other.storeProducts == storeProducts;

  @override
  int get hashCode => Object.hash(
    paymentsEnabled,
    tier,
    state,
    source,
    plan,
    endsAt,
    autoRenew,
    trialAvailable,
    trialDays,
    limits,
    premiumLimits,
    Object.hashAllUnordered(lockedFeatures),
    Object.hashAll(premiumFeatures),
    storeAccountToken,
    storeProducts,
  );
}
