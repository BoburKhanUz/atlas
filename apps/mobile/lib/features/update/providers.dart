import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_policy/providers.dart';
import '../../core/network/providers.dart';
import '../../core/session/providers.dart';
import 'app_update_gate.dart';
import 'data/update_later_store.dart';
import 'optional_update_offer.dart';

final appUpdateGateProvider = Provider<AppUpdateGate>((ref) {
  final policy = ref.watch(appPolicyRepositoryProvider);
  final gate = AppUpdateGate(check: policy.get, refusals: ref.watch(updateRefusalsProvider).stream);
  ref.onDispose(gate.dispose);
  return gate;
});

/// The clock behind "Keyinroq" (3 days); tests replace it.
final updateClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

final optionalUpdateOfferProvider = Provider<OptionalUpdateOffer>((ref) {
  final offer = OptionalUpdateOffer(
    gate: ref.watch(appUpdateGateProvider),
    store: UpdateLaterStore(ref.watch(secureKeyValueStoreProvider)),
    clock: ref.watch(updateClockProvider),
  );
  ref.onDispose(offer.dispose);
  return offer;
});
