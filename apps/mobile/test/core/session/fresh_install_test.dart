import 'dart:io';

import 'package:atlas_mobile/core/session/fresh_install.dart';
import 'package:atlas_mobile/core/session/providers.dart';
import 'package:atlas_mobile/core/session/token_store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_session.dart';

/// An install marker kept in memory, with switchable failures.
class _Marker implements InstallMarker {
  bool present = false;
  bool failChecks = false;
  bool failCreates = false;
  int checks = 0;

  @override
  Future<bool> exists() async {
    checks++;
    if (failChecks) throw StateError('no file system');
    return present;
  }

  @override
  Future<void> create() async {
    if (failCreates) throw StateError('read-only');
    present = true;
  }
}

void main() {
  late MemorySecureStore inner;
  late _Marker marker;
  late int wipes;
  late bool failWipes;
  late FreshInstallGuardedStore store;

  setUp(() {
    // What an earlier install of the app left in the iPhone's Keychain.
    inner = MemorySecureStore()..values.addAll({TokenStore.key: 'old session', 'atlas.intro.v1': 'seen'});
    marker = _Marker();
    wipes = 0;
    failWipes = false;
    store = FreshInstallGuardedStore(
      inner: inner,
      marker: marker,
      wipeAll: () async {
        wipes++;
        if (failWipes) throw StateError('keychain locked');
        inner.values.clear();
      },
    );
  });

  test('a fresh install wipes what an earlier install left before anything is read', () async {
    expect(await store.read(TokenStore.key), isNull);
    expect(await store.read('atlas.intro.v1'), isNull);
    expect(wipes, 1);
    expect(marker.present, isTrue);
  });

  test('the same install keeps its values', () async {
    marker.present = true;
    expect(await store.read(TokenStore.key), 'old session');
    expect(wipes, 0);
  });

  test('the check runs once per run, also for calls at the same time', () async {
    final reads = await Future.wait([store.read(TokenStore.key), store.read('atlas.intro.v1'), store.read('x')]);
    expect(reads, [null, null, null]);
    await store.write(TokenStore.key, 'new session');
    await store.delete('x');
    expect(await store.read(TokenStore.key), 'new session');
    expect(marker.checks, 1);
    expect(wipes, 1);
  });

  test('a wipe that fails refuses every call of this run and leaves no marker, so the next run tries again', () async {
    failWipes = true;
    await expectLater(store.read(TokenStore.key), throwsA(isA<FreshInstallCheckFailed>()));
    await expectLater(store.write(TokenStore.key, 'new'), throwsA(isA<FreshInstallCheckFailed>()));
    await expectLater(store.delete(TokenStore.key), throwsA(isA<FreshInstallCheckFailed>()));
    expect(marker.present, isFalse);
    expect(inner.values[TokenStore.key], 'old session');
  });

  test(
    'an unreadable marker refuses the calls; the session store reports storage unavailable, never the old session',
    () async {
      marker.failChecks = true;
      final tokens = TokenStore(store);
      await expectLater(tokens.read(), throwsA(isA<TokenStorageException>()));
      expect(wipes, 0);
    },
  );

  test('a marker that cannot be written still leaves the wiped store usable in this run', () async {
    marker.failCreates = true;
    expect(await store.read(TokenStore.key), isNull);
    await store.write(TokenStore.key, 'new session');
    expect(await store.read(TokenStore.key), 'new session');
    expect(wipes, 1);
  });

  test('only the iPhone needs the guard: Android deletes its stored values with the app', () {
    expect(needsFreshInstallGuard(TargetPlatform.iOS), isTrue);
    expect(needsFreshInstallGuard(TargetPlatform.android), isFalse);
  });

  test('the app guards the secure store on the iPhone and uses it directly on Android', () {
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final ios = ProviderContainer();
    addTearDown(ios.dispose);
    expect(ios.read(secureKeyValueStoreProvider), isA<FreshInstallGuardedStore>());

    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final android = ProviderContainer();
    addTearDown(android.dispose);
    expect(android.read(secureKeyValueStoreProvider), isA<PlatformSecureKeyValueStore>());
  });

  group('FileInstallMarker', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    late Directory support;

    setUp(() {
      // A folder that does not exist yet, as on a fresh install.
      support = Directory('${Directory.systemTemp.createTempSync('lookly-marker').path}/Application Support');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'getApplicationSupportDirectory') return support.path;
        return null;
      });
    });
    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
      support.parent.deleteSync(recursive: true);
    });

    test('is missing on a fresh install and present once created, in the app support folder', () async {
      const marker = FileInstallMarker();
      expect(await marker.exists(), isFalse);
      await marker.create();
      expect(await marker.exists(), isTrue);
      expect(File('${support.path}/${FileInstallMarker.fileName}').existsSync(), isTrue);
    });
  });
}
