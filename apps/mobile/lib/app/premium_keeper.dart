import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/subscription/providers.dart';
import '../features/premium/providers.dart';

/// Keeps the user's Premium (B11) known while the tabs show: it is read once
/// the user is in, and again after a purchase; the purchase flow listens to
/// the store's updates meanwhile (a pending payment that completes, a
/// renewal). Neither touches the store while payments are off.
class PremiumKeeper extends ConsumerWidget {
  const PremiumKeeper({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref
      ..listen(subscriptionProvider, (_, _) {})
      ..listen(premiumPurchaseProvider, (_, _) {});
    return child;
  }
}
