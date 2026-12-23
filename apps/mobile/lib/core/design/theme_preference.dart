import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../logging/app_log.dart';
import '../session/providers.dart';

/// The look the user chose in the profile (stage M4).
enum ThemePreference {
  /// Follow the phone's light or dark appearance (the default).
  system('Tizim', ThemeMode.system),
  light('Yorug‘', ThemeMode.light),
  dark('Qorong‘i', ThemeMode.dark);

  const ThemePreference(this.label, this.mode);

  final String label;
  final ThemeMode mode;

  static ThemePreference? decode(String? raw) {
    for (final p in values) {
      if (p.name == raw) return p;
    }
    return null;
  }
}

/// The theme choice, kept on this phone in the app's key-value store (a
/// phone setting, not an account's: it stays after signing out and is not
/// sent to the server).
///
/// It starts by following the phone and applies the stored choice once it is
/// read; a choice the user makes meanwhile wins. A value that cannot be read
/// follows the phone; one that cannot be saved still applies until the app
/// closes.
class ThemePreferenceController extends Notifier<ThemePreference> {
  static const storageKey = 'atlas.theme.v1';

  bool _chosen = false;

  @override
  ThemePreference build() {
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
