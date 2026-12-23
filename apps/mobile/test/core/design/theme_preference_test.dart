import 'dart:async';

import 'package:atlas_mobile/core/design/theme_preference.dart';
import 'package:atlas_mobile/core/session/providers.dart';
import 'package:atlas_mobile/core/session/token_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_session.dart';

/// A store whose reads answer what was stored when they started, but only
/// once the test releases them (a slow keystore).
class _HeldStore implements SecureKeyValueStore {
  _HeldStore(this.inner);
  final MemorySecureStore inner;
  final release = Completer<void>();

  @override
  Future<String?> read(String key) async {
    final value = await inner.read(key);
    await release.future;
    return value;
  }

  @override
  Future<void> write(String key, String value) => inner.write(key, value);

  @override
  Future<void> delete(String key) => inner.delete(key);
}

void main() {
  ProviderContainer containerWith(SecureKeyValueStore store) {
    final c = ProviderContainer(overrides: [secureKeyValueStoreProvider.overrideWithValue(store)]);
    addTearDown(c.dispose);
    return c;
  }

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  test('the three choices map to the theme modes and carry their Uzbek labels', () {
    expect(ThemePreference.system.mode, ThemeMode.system);
    expect(ThemePreference.light.mode, ThemeMode.light);
    expect(ThemePreference.dark.mode, ThemeMode.dark);
    expect(ThemePreference.values.map((p) => p.label), ['Tizim', 'Yorug‘', 'Qorong‘i']);
  });

  test('with nothing stored the app follows the phone', () async {
    final c = containerWith(MemorySecureStore());
    expect(c.read(themePreferenceProvider), ThemePreference.system);
    await settle();
    expect(c.read(themePreferenceProvider), ThemePreference.system);
  });

  test('a stored choice is read at start', () async {
    final store = MemorySecureStore()..values[ThemePreferenceController.storageKey] = 'dark';
    final c = containerWith(store);
    c.read(themePreferenceProvider);
    await settle();
    expect(c.read(themePreferenceProvider), ThemePreference.dark);
  });

  test('each choice applies at once and is stored on the phone', () async {
    final store = MemorySecureStore();
    final c = containerWith(store);
    c.read(themePreferenceProvider);
    await settle();
    for (final p in [ThemePreference.light, ThemePreference.dark, ThemePreference.system]) {
      await c.read(themePreferenceProvider.notifier).choose(p);
      expect(c.read(themePreferenceProvider), p);
      expect(store.values[ThemePreferenceController.storageKey], p.name);
    }
  });

  test('a new container (the app started again) reads the last choice', () async {
    final store = MemorySecureStore();
    final first = containerWith(store);
    first.read(themePreferenceProvider);
    await settle();
    await first.read(themePreferenceProvider.notifier).choose(ThemePreference.light);
    first.dispose();

    final second = containerWith(store);
    second.read(themePreferenceProvider);
    await settle();
    expect(second.read(themePreferenceProvider), ThemePreference.light);
  });

  test('an unknown stored value follows the phone', () async {
    final store = MemorySecureStore()..values[ThemePreferenceController.storageKey] = 'sepia';
    final c = containerWith(store);
    c.read(themePreferenceProvider);
    await settle();
    expect(c.read(themePreferenceProvider), ThemePreference.system);
  });

  test('an unreadable store follows the phone', () async {
    final store = MemorySecureStore()..failReads = true;
    final c = containerWith(store);
    c.read(themePreferenceProvider);
    await settle();
    expect(c.read(themePreferenceProvider), ThemePreference.system);
  });

  test('a failed save keeps the choice for this run', () async {
    final store = MemorySecureStore()..failWrites = true;
    final c = containerWith(store);
    c.read(themePreferenceProvider);
    await settle();
    await c.read(themePreferenceProvider.notifier).choose(ThemePreference.dark);
    expect(c.read(themePreferenceProvider), ThemePreference.dark);
    expect(store.values, isEmpty);
  });

  test('a choice made while the stored one is still read is not overwritten by it', () async {
    final inner = MemorySecureStore()..values[ThemePreferenceController.storageKey] = 'light';
    final held = _HeldStore(inner);
    final c = containerWith(held);
    c.read(themePreferenceProvider);
    await c.read(themePreferenceProvider.notifier).choose(ThemePreference.dark);
    held.release.complete();
    await settle();
    await settle();
    expect(c.read(themePreferenceProvider), ThemePreference.dark);
    expect(inner.values[ThemePreferenceController.storageKey], 'dark');
  });

  group('read before the first frame (main)', () {
    test('a stored choice, an unknown one or nothing', () async {
      final store = MemorySecureStore();
      expect(await readStartupThemePreference(store), ThemePreference.system);
      store.values[ThemePreferenceController.storageKey] = 'dark';
      expect(await readStartupThemePreference(store), ThemePreference.dark);
      store.values[ThemePreferenceController.storageKey] = 'sepia';
      expect(await readStartupThemePreference(store), ThemePreference.system);
    });

    test('a store that fails or does not answer in time gives no answer', () async {
      expect(await readStartupThemePreference(_FailingStore()), isNull);
      final slow = _HeldStore(MemorySecureStore()..values[ThemePreferenceController.storageKey] = 'dark');
      expect(await readStartupThemePreference(slow, timeout: const Duration(milliseconds: 20)), isNull);
    });

    test('the choice read at start is the first look, without reading again', () async {
      final store = _CountingStore();
      final c = ProviderContainer(
        overrides: [
          secureKeyValueStoreProvider.overrideWithValue(store),
          startupThemePreferenceProvider.overrideWithValue(ThemePreference.dark),
        ],
      );
      addTearDown(c.dispose);
      expect(c.read(themePreferenceProvider), ThemePreference.dark);
      await settle();
      expect(c.read(themePreferenceProvider), ThemePreference.dark);
      expect(store.reads, 0);
    });

    test('without one the controller reads the store itself', () async {
      final store = _CountingStore()..values[ThemePreferenceController.storageKey] = 'light';
      final c = containerWith(store);
      expect(c.read(themePreferenceProvider), ThemePreference.system);
      await settle();
      expect(c.read(themePreferenceProvider), ThemePreference.light);
      expect(store.reads, 1);
    });
  });
}

class _FailingStore implements SecureKeyValueStore {
  @override
  Future<String?> read(String key) async => throw StateError('keystore');

  @override
  Future<void> write(String key, String value) async => throw StateError('keystore');

  @override
  Future<void> delete(String key) async {}
}

class _CountingStore extends MemorySecureStore {
  var reads = 0;

  @override
  Future<String?> read(String key) {
    reads++;
    return super.read(key);
  }
}
