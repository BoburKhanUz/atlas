import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_policy/providers.dart';
import '../../core/network/providers.dart';
import '../../core/subscription/entitlement.dart';
import '../../core/subscription/providers.dart';
import '../../core/widgets/signed_image.dart';
import 'data/purchase_check_repository.dart';
import 'domain/purchase_check.dart';
import 'presentation/check_controller.dart';
import 'presentation/discarded_checks.dart';
import 'presentation/new_check_controller.dart';
import 'presentation/recent_checks_controller.dart';

final purchaseCheckRepositoryProvider = Provider<PurchaseCheckRepository>(
  (ref) => PurchaseCheckRepository(ref.watch(atlasApiClientProvider)),
);

/// The checks of the last 7 days and today's remaining number. No automatic
/// retry: the page shows a failure with its own "Qayta urinish".
final recentChecksProvider = AsyncNotifierProvider.autoDispose<RecentChecksController, RecentChecks>(
  RecentChecksController.new,
  retry: (_, _) => null,
);

/// The checks being deleted that no list shows any more.
final discardedChecksProvider = NotifierProvider<DiscardedChecks, Set<String>>(DiscardedChecks.new);

/// The photo being taken and sent; dropped with its page.
final newCheckProvider = NotifierProvider.autoDispose<NewCheckController, NewCheckState>(NewCheckController.new);

/// One check, on its page and its correction page.
final checkProvider = NotifierProvider.autoDispose.family<CheckController, CheckViewState, String>(CheckController.new);

/// The picture of an owned item of a kind ("Sizda bor" beside what an outfit
/// lacks); null when there is none or it could not be read.
final ownedPictureProvider = FutureProvider.autoDispose.family<SignedImageRef?, KeyKind>(
  (ref, kind) => ref.watch(purchaseCheckRepositoryProvider).ownedPicture(kind),
  retry: (_, _) => null,
);

/// Whether a new check can be made: the owner's switch is on.
final buyingOnProvider = Provider<bool>((ref) => ref.watch(featureSwitchesProvider.select((f) => f.buyingAdvisor)));

/// Checks are for Premium and the user has none: the page offers it.
final buyingLockedProvider = Provider<bool>(
  (ref) => ref.watch(
    subscriptionProvider.select((s) => s.entitlement?.lockedFeatures.contains(PremiumFeature.buyingAdvisor) ?? false),
  ),
);

/// The time the recent checks' days are counted from, and the next midnight
/// their daily number is read again at.
final buyingClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);
