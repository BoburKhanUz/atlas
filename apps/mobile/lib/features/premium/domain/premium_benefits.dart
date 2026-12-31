import 'package:flutter/foundation.dart';

import '../../../core/subscription/entitlement.dart';

/// The AI kinds with a daily limit per tier.
enum AiKind { stylistChat, outfitExplanation, clothingAnalysis, colorAnalysis, purchaseCheck }

/// One line of what Premium gives (the paywall's list).
@immutable
sealed class PremiumBenefit {
  const PremiumBenefit();
}

/// A feature only Premium has now; for the unlimited wardrobe, the free
/// limit the user has now ([freeLimit], null when not known).
final class FeatureBenefit extends PremiumBenefit {
  const FeatureBenefit(this.feature, {this.freeLimit});
  final PremiumFeature feature;
  final int? freeLimit;

  @override
  bool operator ==(Object other) => other is FeatureBenefit && other.feature == feature && other.freeLimit == freeLimit;

  @override
  int get hashCode => Object.hash(feature, freeLimit);

  @override
  String toString() => 'FeatureBenefit($feature, freeLimit: $freeLimit)';
}

/// A higher daily AI limit: Premium's [premium] a day, against the
/// user's [free] (null when the user is Premium already).
final class LimitBenefit extends PremiumBenefit {
  const LimitBenefit(this.kind, {required this.premium, this.free});
  final AiKind kind;
  final int premium;
  final int? free;

  @override
  bool operator ==(Object other) =>
      other is LimitBenefit && other.kind == kind && other.premium == premium && other.free == free;

  @override
  int get hashCode => Object.hash(kind, premium, free);

  @override
  String toString() => 'LimitBenefit($kind, premium: $premium, free: $free)';
}

int _of(TierLimits l, AiKind kind) => switch (kind) {
  AiKind.stylistChat => l.stylistChat,
  AiKind.outfitExplanation => l.outfitExplanation,
  AiKind.clothingAnalysis => l.clothingAnalysis,
  AiKind.colorAnalysis => l.colorAnalysis,
  AiKind.purchaseCheck => l.purchaseCheck,
};

/// What Premium gives this user, from the server's answer alone: the
/// unlimited wardrobe, then each AI kind whose Premium limit is higher than
/// the free one, then the other features only Premium has now, in the
/// server's order. A Premium user's own
/// limits are Premium's, so each kind is listed with its Premium limit only.
/// Nothing while payments are off (no Premium limits are answered then), and
/// nothing of the colour profile or the buying check while it is switched off
/// ([colorProfile], [buyingAdvisor]).
List<PremiumBenefit> premiumBenefits(Entitlement e, {required bool colorProfile, required bool buyingAdvisor}) {
  bool kindOn(AiKind k) => switch (k) {
    AiKind.colorAnalysis => colorProfile,
    AiKind.purchaseCheck => buyingAdvisor,
    _ => true,
  };
  bool featureOn(PremiumFeature f) => switch (f) {
    PremiumFeature.colorProfile => colorProfile,
    PremiumFeature.buyingAdvisor => buyingAdvisor,
    PremiumFeature.unlimitedWardrobe => false, // the first line already
    _ => true,
  };
  final premium = e.premiumLimits;
  if (!e.paymentsEnabled || premium == null) return const [];
  return [
    if (e.premiumFeatures.contains(PremiumFeature.unlimitedWardrobe))
      FeatureBenefit(PremiumFeature.unlimitedWardrobe, freeLimit: e.isPremium ? null : e.limits.wardrobeItems),
    for (final kind in AiKind.values.where(kindOn))
      if (e.isPremium)
        LimitBenefit(kind, premium: _of(premium, kind))
      else if (_of(premium, kind) > _of(e.limits, kind))
        LimitBenefit(kind, premium: _of(premium, kind), free: _of(e.limits, kind)),
    for (final f in e.premiumFeatures)
      if (featureOn(f)) FeatureBenefit(f),
  ];
}
