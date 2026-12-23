import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../network/providers.dart';
import '../session/providers.dart';
import 'app_language.dart';
import 'app_language_controller.dart';
import 'language_repository.dart';

/// The language shown right now (read by the HTTP layer for
/// `Accept-Language` and by the app widget). Depends on nothing, so the
/// HTTP layer can read it without a cycle.
final currentLanguageProvider = Provider<CurrentLanguage>((ref) {
  final current = CurrentLanguage();
  ref.onDispose(current.dispose);
  return current;
});

/// [currentLanguageProvider]'s value, for widgets that rebuild on a change.
final appLanguageProvider = Provider<AppLanguage>((ref) {
  final current = ref.watch(currentLanguageProvider);
  void changed() => ref.invalidateSelf();
  current.addListener(changed);
  ref.onDispose(() => current.removeListener(changed));
  return current.value;
});

/// The phone's own language (its first preferred one). Tests override it.
final deviceLocaleProvider = Provider<Locale>((ref) => WidgetsBinding.instance.platformDispatcher.locale);

final languageRepositoryProvider = Provider<LanguageRepository>(
  (ref) => DioLanguageRepository(ref.watch(atlasApiClientProvider)),
);

final appLanguageControllerProvider = Provider<AppLanguageController>((ref) {
  final controller = AppLanguageController(
    store: ref.watch(secureKeyValueStoreProvider),
    session: ref.watch(sessionControllerProvider),
    current: ref.watch(currentLanguageProvider),
    repository: ref.watch(languageRepositoryProvider),
    network: ref.watch(deviceNetworkProvider),
    deviceLocale: ref.watch(deviceLocaleProvider),
    // The server's texts already loaded (weather, errors) are read again in
    // the new language.
    onChanged: () => ref.read(userDataReloadsProvider.notifier).reload(),
  );
  // A choice that could not be read at start is read again on return.
  final lifecycle = AppLifecycleListener(onResume: () => unawaited(controller.resumed()));
  ref.onDispose(lifecycle.dispose);
  ref.onDispose(controller.dispose);
  return controller;
});
