import '../../../core/format/app_date.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/subscription/entitlement.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../domain/premium_benefits.dart';
import '../domain/purchase_flow.dart';

/// The words and icons of Premium (B11), in the app's language.
abstract final class PremiumLabels {
  static AppLocalizations get _l => AppStrings.current;

  static String feature(PremiumFeature f) => switch (f) {
    PremiumFeature.colorProfile => _l.premiumFeatureColorProfile,
    PremiumFeature.wardrobeInsights => _l.premiumFeatureInsights,
    PremiumFeature.unlimitedWardrobe => _l.premiumFeatureUnlimited,
    PremiumFeature.calendar => _l.premiumFeatureCalendar,
    PremiumFeature.buyingAdvisor => _l.buyingTitle,
  };

  static String featureHint(FeatureBenefit b) => switch (b.feature) {
    PremiumFeature.colorProfile => _l.premiumFeatureColorProfileHint,
    PremiumFeature.wardrobeInsights => _l.premiumFeatureInsightsHint,
    PremiumFeature.unlimitedWardrobe when b.freeLimit != null => _l.premiumFeatureUnlimitedHint(b.freeLimit!),
    PremiumFeature.unlimitedWardrobe => _l.premiumFeatureUnlimitedPlain,
    PremiumFeature.calendar => _l.premiumFeatureCalendarHint,
    PremiumFeature.buyingAdvisor => _l.premiumFeatureBuyingHint,
  };

  static LucideGlyph featureGlyph(PremiumFeature f) => switch (f) {
    PremiumFeature.colorProfile => LucideGlyph.palette,
    PremiumFeature.wardrobeInsights => LucideGlyph.chartColumn,
    PremiumFeature.unlimitedWardrobe => LucideGlyph.shirt,
    PremiumFeature.calendar => LucideGlyph.calendar,
    PremiumFeature.buyingAdvisor => LucideGlyph.shoppingBag,
  };

  /// A daily limit of Premium: "Kuniga 50 ta stilist xabari".
  static String limit(LimitBenefit b) => switch (b.kind) {
    AiKind.stylistChat => _l.premiumLimitChat(b.premium),
    AiKind.outfitExplanation => _l.premiumLimitChoice(b.premium),
    AiKind.clothingAnalysis => _l.premiumLimitClothes(b.premium),
    AiKind.colorAnalysis => _l.premiumLimitColor(b.premium),
    AiKind.purchaseCheck => _l.premiumLimitChecks(b.premium),
  };

  /// What there is without Premium, or null for a Premium user.
  static String? limitHint(LimitBenefit b) => switch (b.free) {
    final free? => _l.premiumLimitFree(free),
    null => null,
  };

  static LucideGlyph aiGlyph(AiKind k) => switch (k) {
    AiKind.stylistChat => LucideGlyph.messageCircle,
    AiKind.outfitExplanation => LucideGlyph.sparkles,
    AiKind.clothingAnalysis => LucideGlyph.camera,
    AiKind.colorAnalysis => LucideGlyph.contrast,
    AiKind.purchaseCheck => LucideGlyph.shoppingBag,
  };

  /// The trial button: with the server's number of days when the app knows
  /// it.
  static String trial(Entitlement e) => switch (e.trialDays) {
    final days? => _l.paywallTrial(days),
    null => _l.paywallTrialPlain,
  };

  /// The end of the Premium running now, as the phone's calendar day
  /// ("5-noyabr", with the year when it is not this year's).
  static String endDate(DateTime endsAt, DateTime now) => dayMonthOrYear(endsAt.toLocal(), now.toLocal());

  /// The user's Premium on the paywall, or null when none runs.
  static String? state(Entitlement e, DateTime now) {
    final end = e.endsAt;
    if (!e.isPremium || end == null) return null;
    return e.state == PremiumState.trial
        ? _l.paywallStateTrial(endDate(end, now))
        : _l.paywallStateActive(endDate(end, now));
  }

  /// Under the profile's Premium row: the day Premium runs to, the trial it
  /// offers, or that the user's plan is the free one.
  static String profileNote(Entitlement e, DateTime now) {
    final end = e.endsAt;
    if (e.isPremium && end != null) return _l.premiumValueUntil(endDate(end, now));
    if (!e.trialAvailable) return _l.premiumValueFree;
    return switch (e.trialDays) {
      final days? => _l.premiumTrialOffer(days),
      null => _l.premiumTrialOfferPlain,
    };
  }

  static String outcome(PurchaseOutcome o) => switch (o.kind) {
    PurchaseOutcomeKind.premiumOn => _l.purchasePremiumOn,
    PurchaseOutcomeKind.trialStarted => _l.purchaseTrialStarted,
    PurchaseOutcomeKind.restored => _l.purchaseRestored,
    PurchaseOutcomeKind.nothingToRestore when o.count > 0 => _l.purchaseNothingRestored,
    PurchaseOutcomeKind.nothingToRestore => _l.purchaseNothingToRestore,
    PurchaseOutcomeKind.pending => _l.purchasePending,
    PurchaseOutcomeKind.cancelled => _l.purchaseCancelled,
    PurchaseOutcomeKind.storeFailed => _l.purchaseStoreFailed,
    PurchaseOutcomeKind.storeUnavailable => _l.paywallStoreUnavailable,
    PurchaseOutcomeKind.noAnswer => _l.purchaseNoAnswer,
    PurchaseOutcomeKind.refused => o.failure?.userMessage ?? _l.errorGeneric,
    PurchaseOutcomeKind.paymentsPaused => _l.purchasePaymentsPaused,
    PurchaseOutcomeKind.notSent => _l.purchaseNotSent(o.failure?.userMessage ?? _l.errorGeneric),
  };
}
