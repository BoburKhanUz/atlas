import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/providers.dart';
import 'app_update_gate.dart';

final appUpdateGateProvider = Provider<AppUpdateGate>((ref) {
  final client = ref.watch(atlasApiClientProvider);
  final gate = AppUpdateGate(
    check: () async => (await client.call((api) => api.getServiceApi().getAppVersion())).minimumVersion,
    refusals: ref.watch(updateRefusalsProvider).stream,
  );
  ref.onDispose(gate.dispose);
  return gate;
});
