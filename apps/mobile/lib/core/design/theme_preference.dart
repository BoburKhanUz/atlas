import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../logging/app_log.dart';
import '../session/providers.dart';
import '../session/token_store.dart';

/// The look the user chose in the profile (stage M4).
enum ThemePreference {
  /// Follow the phone's light or dark appearance (the default).
  system(ThemeMode.system),
  light(ThemeMode.light),
  dark(ThemeMode.dark);

  const ThemePreference(this.mode);

  final ThemeMode mode;

  /// Its name in the app's language.
  String get label => switch (this) {
    system => AppStrings.current.themeSystem,
    light => AppStrings.current.themeLight,
    dark => AppStrings.current.themeDark,
  };

  static ThemePreference? decode(String? raw) {
    for (final p in values) {
      if (p.name == raw) return p;
    }
    return null;
  }
}

/// The stored choice as `main()` read it before the first frame, so the app
/// opens in the chosen look rather than in the phone's first; null when it
/// could not be read in time (the controller then reads it itself).
final startupThemePreferenceProvider = Provider<ThemePreference?>((ref) => null);

/// Reads the stored choice for [startupThemePreferenceProvider]: nothing
/// stored follows the phone; a failure or no answer within [timeout] is null.
Future<ThemePreference?> readStartupThemePreference(
  SecureKeyValueStore store, {
  Duration timeout = const Duration(milliseconds: 500),
}) async {
  try {
    final raw = await store.read(ThemePreferenceController.storageKey).timeout(timeout);
    return ThemePreference.decode(raw) ?? ThemePreference.system;
  } on Object catch (e) {
    AppLog.warn('theme choice not read at start (${e.runtimeType})');
    return null;
  }
}

/// The theme choice, kept on this phone in the app's key-value store (a
/// phone setting, not an account's: it stays after signing out and is not
/// sent to the server).
///
/// It starts with the choice read at start-up; without one it follows the
/// phone and applies the stored choice once it is read, a choice the user
/// makes meanwhile winning. A value that cannot be read follows the phone;
/// one that cannot be saved still applies until the app closes.
class ThemePreferenceController extends Notifier<ThemePreference> {
  static const storageKey = 'atlas.theme.v1';

  bool _chosen = false;

  @override
  ThemePreference build() {
    final known = ref.read(startupThemePreferenceProvider);
    if (known != null) return known;
    unawaited(_load());
    return ThemePreference.system;
  }

  Future<void> _load() async {
    String? raw;
    try {
      raw = await ref.read(secureKeyValueStoreProvider).read(storageKey).timeout(const Duration(seconds: 5));
    } on Object catch (e) {
      AppLog.warn('theme choice unreadable (${e.runtimeType})');
    }
    if (!ref.mounted || _chosen) return;
    state = ThemePreference.decode(raw) ?? ThemePreference.system;
  }

  /// The user's choice: applies at once, then is stored.
  Future<void> choose(ThemePreference preference) async {
    _chosen = true;
    state = preference;
    try {
      await ref
          .read(secureKeyValueStoreProvider)
          .write(storageKey, preference.name)
          .timeout(const Duration(seconds: 5));
    } on Object catch (e) {
      AppLog.warn('theme choice not saved (${e.runtimeType})');
    }
  }
}

final themePreferenceProvider = NotifierProvider<ThemePreferenceController, ThemePreference>(
  ThemePreferenceController.new,
);
