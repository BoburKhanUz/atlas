import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/providers.dart';
import 'data/plugin_store_billing.dart';
import 'data/premium_repository.dart';
import 'data/store_billing.dart';
import 'domain/purchase_flow.dart';
import 'presentation/premium_purchase_controller.dart';
import 'presentation/store_offers_controller.dart';

/// The clock behind the Premium's end dates ("5-noyabrgacha"); tests fix it.
final premiumClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// The phone's store; tests give a fake (no platform channels).
final storeBillingProvider = Provider<StoreBilling>((ref) => PluginStoreBilling());

final premiumRepositoryProvider = Provider<PremiumRepository>(
  (ref) => PremiumRepository(ref.watch(atlasApiClientProvider)),
);

/// Buying, restoring and the trial; one for the app (see
/// [PremiumPurchaseController]). The tab shell keeps it alive.
final premiumPurchaseProvider = NotifierProvider<PremiumPurchaseController, PurchaseFlowState>(
  PremiumPurchaseController.new,
);

/// The store's prices; lives while the paywall shows.
final storeOffersProvider = NotifierProvider.autoDispose<StoreOffersController, StoreOffersState>(
  StoreOffersController.new,
);
