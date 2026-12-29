import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../language/providers.dart';
import '../network/providers.dart';
import 'auth_state.dart';
import 'fresh_install.dart';
import 'session_controller.dart';
import 'token_store.dart';

/// Platform secure storage (Keystore / Keychain). On the iPhone it is
/// emptied on the first run after an install, because the Keychain outlives
/// the app (`fresh_install.dart`). Tests override it.
final secureKeyValueStoreProvider = Provider<SecureKeyValueStore>((ref) => platformSecureKeyValueStore());

/// The platform store as [secureKeyValueStoreProvider] gives it. `main()`
/// makes the one instance of a run (to read the theme choice before the
/// first frame) and hands it to the provider, so the fresh-install check runs
/// once.
SecureKeyValueStore platformSecureKeyValueStore() {
  final platform = PlatformSecureKeyValueStore();
  if (!needsFreshInstallGuard(defaultTargetPlatform)) return platform;
  return FreshInstallGuardedStore(inner: platform, marker: const FileInstallMarker(), wipeAll: platform.deleteAll);
}

final tokenStoreProvider = Provider<TokenStore>((ref) => TokenStore(ref.watch(secureKeyValueStoreProvider)));

/// The one session. Restoration starts as soon as it is first read.
final sessionControllerProvider = Provider<SessionController>((ref) {
  final language = ref.watch(currentLanguageProvider);
  final controller = SessionController(
    config: ref.watch(environmentConfigProvider),
    store: ref.watch(tokenStoreProvider),
    network: ref.watch(deviceNetworkProvider),
    reachability: ref.watch(apiReachabilityProvider),
    acceptLanguage: () => language.value.name,
    updateRefusals: ref.watch(updateRefusalsProvider),
    maintenanceRefusals: ref.watch(maintenanceRefusalsProvider),
    deviceName: switch (defaultTargetPlatform) {
      TargetPlatform.android => 'Android',
      TargetPlatform.iOS => 'iPhone',
      _ => null,
    },
  );
  ref.onDispose(controller.dispose);
  unawaited(controller.restore());
  return controller;
});

/// Server time − device time, for comparing server timestamps (signed URL
/// expiry) with the device clock. Updated whenever the session changes.
final serverClockOffsetProvider = Provider<Duration>((ref) {
  ref.watch(authStateProvider);
  return ref.read(sessionControllerProvider).serverClockOffset;
});

/// The authoritative [AuthState] for widgets.
final authStateProvider = Provider<AuthState>((ref) {
  final controller = ref.watch(sessionControllerProvider);
  void changed() => ref.invalidateSelf();
  controller.addListener(changed);
  ref.onDispose(() => controller.removeListener(changed));
  return controller.state;
});

/// Bumped when everything loaded for the signed-in user must be read again,
/// as at a new start: the maintenance mode ended or the consent step was
/// passed, so what was refused meanwhile is stale. The controllers that hold the user's data watch it next to the
/// user's id and start over when either changes.
final userDataReloadsProvider = NotifierProvider<UserDataReloads, int>(UserDataReloads.new);

class UserDataReloads extends Notifier<int> {
  @override
  int build() => 0;

  void reload() => state++;
}
