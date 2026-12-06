import 'dart:async';

import 'package:atlas_mobile/core/app_policy/app_policy.dart';
import 'package:atlas_mobile/core/session/token_store.dart';
import 'package:atlas_mobile/features/update/app_update_gate.dart';
import 'package:atlas_mobile/features/update/data/update_later_store.dart';
import 'package:atlas_mobile/features/update/optional_update_offer.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_session.dart';

Future<void> _settle() async {
  for (var i = 0; i < 6; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

class _BrokenStore implements SecureKeyValueStore {
  @override
  Future<String?> read(String key) async => throw StateError('keystore');
  @override
  Future<void> write(String key, String value) async => throw StateError('keystore');
  @override
  Future<void> delete(String key) async => throw StateError('keystore');
}

/// The optional update (docs/plan/P0-app-policy.md, decision 4): a released
/// version newer than this app is offered; "Keyinroq" hides that version for
/// 3 days.
void main() {
  final now = DateTime.utc(2026, 12, 6, 9);

  Future<(OptionalUpdateOffer, SecureKeyValueStore)> offerWith({
    String? latest = '1.2.0',
    String? minimum,
    SecureKeyValueStore? store,
  }) async {
    final refusals = StreamController<void>.broadcast();
    addTearDown(refusals.close);
    final gate = AppUpdateGate(
      currentVersion: '1.1.0+12',
      check: () async => AppPolicy(minimumVersion: minimum, latestVersion: latest),
      refusals: refusals.stream,
    );
    addTearDown(gate.dispose);
    final kv = store ?? MemorySecureStore();
    final offer = OptionalUpdateOffer(gate: gate, store: UpdateLaterStore(kv), clock: () => now);
    addTearDown(offer.dispose);
    await _settle();
    return (offer, kv);
  }

  test('a newer released version is offered', () async {
    final (offer, _) = await offerWith();
    expect(offer.offeredVersion, '1.2.0');
  });

  test('nothing newer, or an app the server no longer serves: nothing is offered', () async {
    expect((await offerWith(latest: null)).$1.offeredVersion, isNull);
    expect((await offerWith(latest: '1.1.0')).$1.offeredVersion, isNull);
    expect((await offerWith(minimum: '1.2.0', latest: '1.3.0')).$1.offeredVersion, isNull);
  });

  test('"Keyinroq" hides that version and remembers when', () async {
    final (offer, kv) = await offerWith();
    var notified = 0;
    offer.addListener(() => notified++);
    await offer.later();
    expect(offer.offeredVersion, isNull);
    expect(notified, 1);
    expect(await kv.read(UpdateLaterStore.storageKey), '1.2.0|2026-12-06T09:00:00.000Z');
  });

  test('within 3 days of "Keyinroq" the same version is not offered; after them, or a newer one, it is', () async {
    for (final (stored, offered) in [
      ('1.2.0|2026-12-05T09:00:00.000Z', null), // a day ago
      ('1.2.0|2026-12-03T09:00:01.000Z', null), // just under 3 days
      ('1.2.0|2026-12-03T09:00:00.000Z', '1.2.0'), // 3 days to the second
      ('1.2.0|2026-12-01T09:00:00.000Z', '1.2.0'),
      ('1.1.5|2026-12-06T08:00:00.000Z', '1.2.0'), // another version was put off
      ('1.2.0|2026-12-07T09:00:00.000Z', null), // a clock set back: still put off, not offered early
      ('broken', '1.2.0'),
    ]) {
      final kv = MemorySecureStore();
      await kv.write(UpdateLaterStore.storageKey, stored);
      final (offer, _) = await offerWith(store: kv);
      expect(offer.offeredVersion, offered, reason: stored);
    }
  });

  test('the store sent the user away to update: not offered again while the app runs, and nothing is stored', () async {
    final (offer, kv) = await offerWith();
    offer.handled();
    expect(offer.offeredVersion, isNull);
    expect(await kv.read(UpdateLaterStore.storageKey), isNull);
  });

  test(
    'unreadable storage: the offer still shows (seeing it again is harmless); "Keyinroq" still hides it now',
    () async {
      final (offer, _) = await offerWith(store: _BrokenStore());
      expect(offer.offeredVersion, '1.2.0');
      await offer.later();
      expect(offer.offeredVersion, isNull);
    },
  );
}
