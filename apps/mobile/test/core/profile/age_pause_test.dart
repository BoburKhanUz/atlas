import 'package:atlas_mobile/core/profile/age_pause.dart';
import 'package:atlas_mobile/core/profile/providers.dart';
import 'package:atlas_mobile/core/session/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_session.dart';

class _BrokenStore extends MemorySecureStore {
  @override
  Future<String?> read(String key) async => throw StateError('no keychain');
  @override
  Future<void> write(String key, String value) async => throw StateError('no keychain');
}

class _ReadOnlyStore extends MemorySecureStore {
  @override
  Future<void> write(String key, String value) async => throw StateError('full');
}

/// After a confirmed birth date under 18 this phone takes no other for 24 hours.
void main() {
  late DateTime now;
  setUp(() => now = DateTime.utc(2026, 12, 3, 4));

  /// The app started on [store] (again: a new container on the same store).
  ProviderContainer start(MemorySecureStore store) {
    final c = ProviderContainer(
      overrides: [
        secureKeyValueStoreProvider.overrideWithValue(store),
        birthDateClockProvider.overrideWithValue(() => now),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  test('off until a refusal; then on for 24 hours, over an app restart too', () async {
    final store = MemorySecureStore();
    final c = start(store);
    expect(await c.read(agePauseProvider.future), isFalse);
    await c.read(agePauseProvider.notifier).begin();
    expect(c.read(agePauseProvider).value, isTrue);

    now = now.add(const Duration(hours: 23, minutes: 59));
    final again = start(store);
    expect(await again.read(agePauseProvider.future), isTrue);
    now = now.add(const Duration(minutes: 1));
    expect(await again.read(agePauseProvider.notifier).active(), isFalse);
    expect(again.read(agePauseProvider).value, isFalse, reason: 'an open screen is let go');
  });

  test('a new refusal that cannot be saved holds over an old one still in storage', () async {
    final store = _ReadOnlyStore()..values['atlas.age.refused.v1'] = '2026-12-01T04:00:00.000Z';
    final c = start(store);
    expect(await c.read(agePauseProvider.future), isFalse);
    await c.read(agePauseProvider.notifier).begin();
    expect(await c.read(agePauseProvider.notifier).active(), isTrue);
  });

  test('only the time is kept, nothing about the person', () async {
    final store = MemorySecureStore();
    await start(store).read(agePauseProvider.notifier).begin();
    expect(store.values.values, ['2026-12-03T04:00:00.000Z']);
  });

  test('a clock set back does not stretch it: a refusal in the future does not count', () async {
    final store = MemorySecureStore();
    await start(store).read(agePauseProvider.notifier).begin();
    now = now.subtract(const Duration(days: 30));
    expect(await start(store).read(agePauseProvider.future), isFalse);
  });

  test('storage that does not work: the refusal still holds in this run', () async {
    final c = start(_BrokenStore());
    expect(await c.read(agePauseProvider.future), isFalse);
    await c.read(agePauseProvider.notifier).begin();
    expect(await c.read(agePauseProvider.notifier).active(), isTrue);
  });
}
