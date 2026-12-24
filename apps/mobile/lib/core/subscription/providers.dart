import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../network/providers.dart';
import 'entitlement.dart';
import 'subscription_controller.dart';
import 'subscription_repository.dart';

final subscriptionRepositoryProvider = Provider<SubscriptionRepository>(
  (ref) => SubscriptionRepository(ref.watch(atlasApiClientProvider)),
);

/// The clock that dates each read of the user's Premium (for
/// [SubscriptionController.refreshIfStale]); tests move it.
final subscriptionClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// The signed-in user's Premium (B11); see [SubscriptionController].
final subscriptionProvider = NotifierProvider<SubscriptionController, SubscriptionViewState>(
  SubscriptionController.new,
);

/// Whether a refused Premium feature may offer the paywall: the owner's
/// payments switch is on and the user is not Premium. False while it is not
/// known, so the app shows exactly what it showed before B11.
final premiumOfferProvider = Provider<bool>(
  (ref) => ref.watch(subscriptionProvider.select((s) => s.onSale && s.entitlement?.tier == PremiumTier.free)),
);

/// Calls [refresh] when the user becomes Premium (a purchase, the trial, a
/// restore), so a screen that was refused PREMIUM_REQUIRED reads its section
/// again. Nothing is called while the tier is first learned.
void refreshWhenPremiumGained(Ref ref, void Function() refresh) {
  ref.listen(subscriptionProvider.select((s) => s.entitlement?.tier), (previous, next) {
    if (previous == PremiumTier.free && next == PremiumTier.premium) refresh();
  });
}
