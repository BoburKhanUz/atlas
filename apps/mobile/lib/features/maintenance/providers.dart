import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_policy/providers.dart';
import '../../core/network/providers.dart';
import '../../core/session/providers.dart';
import 'maintenance_gate.dart';

final maintenanceGateProvider = Provider<MaintenanceGate>((ref) {
  final policy = ref.watch(appPolicyRepositoryProvider);
  final gate = MaintenanceGate(
    check: () async => (await policy.get()).maintenance,
    refusals: ref.watch(maintenanceRefusalsProvider).stream,
  );
  // When the mode ends, what the app loaded (and failed to load) meanwhile
  // is read again, as at a new start.
  var wasActive = false;
  void changed() {
    if (wasActive && !gate.active) ref.read(userDataReloadsProvider.notifier).reload();
    wasActive = gate.active;
  }

  gate.addListener(changed);
  ref.onDispose(gate.dispose);
  return gate;
});
