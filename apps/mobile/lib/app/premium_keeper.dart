import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/subscription/providers.dart';
import '../features/premium/providers.dart';

/// Keeps the user's Premium (B11) known while the tabs show: it is read once
/// the user is in, again after a purchase, and again when the app comes back
/// to the screen (unless it was read moments ago), since it may have changed
/// meanwhile: a trial ended, the owner switched payments on, Premium bought
/// on the website. The purchase flow listens to the store's updates
/// meanwhile (a pending payment that completes, a renewal). Neither touches
/// the store while payments are off.
class PremiumKeeper extends ConsumerStatefulWidget {
  const PremiumKeeper({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<PremiumKeeper> createState() => _PremiumKeeperState();
}

class _PremiumKeeperState extends ConsumerState<PremiumKeeper> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () => unawaited(ref.read(subscriptionProvider.notifier).refreshIfStale()),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref
      ..listen(subscriptionProvider, (_, _) {})
      ..listen(premiumPurchaseProvider, (_, _) {});
    return widget.child;
  }
}
