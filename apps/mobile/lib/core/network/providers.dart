import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/environment_config.dart';
import '../language/providers.dart';
import '../session/providers.dart';
import '../session/session_interceptor.dart';
import 'access_token_source.dart';
import 'api_client.dart';
import 'connectivity.dart';

/// Overridden in main.dart (and tests) with the validated configuration.
final environmentConfigProvider = Provider<AtlasEnvironmentConfig>(
  (ref) => throw UnimplementedError('environmentConfigProvider must be overridden'),
);

/// The Bearer token comes from the secure-storage session.
final accessTokenSourceProvider = Provider<AccessTokenSource>((ref) => ref.watch(sessionControllerProvider));

final deviceNetworkProvider = Provider<DeviceNetwork>((ref) => PlatformDeviceNetwork());

final apiReachabilityProvider = Provider<ApiReachability>((ref) {
  final reachability = ApiReachability();
  ref.onDispose(reachability.dispose);
  return reachability;
});

/// CONSENT_REQUIRED answers of any request (the consent gate listens).
final consentRefusalsProvider = Provider<RefusalSignal>((ref) {
  final refusals = RefusalSignal();
  ref.onDispose(refusals.dispose);
  return refusals;
});

/// APP_UPDATE_REQUIRED answers of any request (the update gate listens).
final updateRefusalsProvider = Provider<RefusalSignal>((ref) {
  final refusals = RefusalSignal();
  ref.onDispose(refusals.dispose);
  return refusals;
});

/// PREMIUM_REQUIRED and WARDROBE_LIMIT_REACHED answers of any request (B11):
/// the user's Premium is read again (the subscription controller listens), since
/// the app's may be stale (a trial ended, payments switched on).
final premiumRefusalsProvider = Provider<RefusalSignal>((ref) {
  final refusals = RefusalSignal();
  ref.onDispose(refusals.dispose);
  return refusals;
});

/// AI_CONSENT_REQUIRED answers of any request: the app's consents are stale
/// (withdrawn on another device, lapsed) and are read again (AiConsentsController).
final aiConsentRefusalsProvider = Provider<RefusalSignal>((ref) {
  final refusals = RefusalSignal();
  ref.onDispose(refusals.dispose);
  return refusals;
});

/// MAINTENANCE answers of any request (the maintenance gate listens).
final maintenanceRefusalsProvider = Provider<RefusalSignal>((ref) {
  final refusals = RefusalSignal();
  ref.onDispose(refusals.dispose);
  return refusals;
});

final dioProvider = Provider<Dio>((ref) {
  final dio = buildAtlasDio(
    config: ref.watch(environmentConfigProvider),
    tokens: ref.watch(accessTokenSourceProvider),
    reachability: ref.watch(apiReachabilityProvider),
    acceptLanguage: _acceptLanguage(ref),
    session: (dio) => AtlasSessionInterceptor(ref.watch(sessionControllerProvider), dio),
  );
  ref.onDispose(dio.close);
  return dio;
});

/// The app's language as the server reads it, at the time of each request.
String Function() _acceptLanguage(Ref ref) {
  final current = ref.watch(currentLanguageProvider);
  return () => current.value.name;
}

final atlasApiClientProvider = Provider<AtlasApiClient>(
  (ref) => AtlasApiClient(
    dio: ref.watch(dioProvider),
    network: ref.watch(deviceNetworkProvider),
    consentRefusals: ref.watch(consentRefusalsProvider),
    updateRefusals: ref.watch(updateRefusalsProvider),
    maintenanceRefusals: ref.watch(maintenanceRefusalsProvider),
    premiumRefusals: ref.watch(premiumRefusalsProvider),
    aiConsentRefusals: ref.watch(aiConsentRefusalsProvider),
  ),
);

/// Device connectivity combined with whether the API answered recently.
final networkStatusProvider = StreamProvider<NetworkStatus>((ref) {
  final device = ref.watch(deviceNetworkProvider);
  final reachability = ref.watch(apiReachabilityProvider);
  final controller = StreamController<NetworkStatus>();
  var deviceOnline = true;
  void emit() => controller.add(combineStatus(deviceOnline: deviceOnline, apiReachable: reachability.reachable));

  final subs = [
    device.changes.listen((online) {
      deviceOnline = online;
      // Back online: give the API the benefit of the doubt until a request
      // says otherwise.
      if (online) reachability.report(reachable: true);
      emit();
    }),
    reachability.changes.listen((_) => emit()),
  ];
  unawaited(
    device.hasNetwork().then((online) {
      deviceOnline = online;
      if (!controller.isClosed) emit();
    }),
  );
  ref.onDispose(() async {
    for (final s in subs) {
      await s.cancel();
    }
    await controller.close();
  });
  return controller.stream;
});
