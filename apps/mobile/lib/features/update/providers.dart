import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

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

/// Opens a store page outside the app; false when nothing could open it.
typedef StoreLauncher = Future<bool> Function(Uri link);

final storeLauncherProvider = Provider<StoreLauncher>(
  (ref) =>
      (link) => launchUrl(link, mode: LaunchMode.externalApplication),
);
