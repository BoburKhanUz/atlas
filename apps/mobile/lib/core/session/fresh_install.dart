import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:path_provider/path_provider.dart';

import '../logging/app_log.dart';
import 'token_store.dart';

/// Whether a platform keeps the secure store after the app is deleted. The
/// iPhone's Keychain does: a reinstall, also by the next owner of a phone
/// that was given away, would find the earlier session and sign them in.
/// Android deletes the Keystore-wrapped values with the app (and they are
/// excluded from backup and device transfer).
bool needsFreshInstallGuard(TargetPlatform platform) => platform == TargetPlatform.iOS;

/// Tells this install apart from an earlier one: a marker that is deleted
/// together with the app.
abstract interface class InstallMarker {
  Future<bool> exists();
  Future<void> create();
}

/// A file in the app's own Application Support folder, which is removed when
/// the app is deleted. An iCloud backup restored onto another phone brings
/// the file but not the Keychain items (`…ThisDeviceOnly`), so nothing is
/// left to wipe there.
class FileInstallMarker implements InstallMarker {
  const FileInstallMarker();

  static const fileName = 'lookly.install';

  Future<File> _file() async => File('${(await getApplicationSupportDirectory()).path}/$fileName');

  @override
  Future<bool> exists() async => (await _file()).exists();

  @override
  Future<void> create() async {
    final file = await _file();
    await file.parent.create(recursive: true);
    await file.writeAsString('1', flush: true);
  }
}

/// The install could not be told apart from an earlier one, so nothing in
/// the secure store is used in this run (the next run checks again).
class FreshInstallCheckFailed implements Exception {
  const FreshInstallCheckFailed(this.cause);
  final Object cause;

  @override
  String toString() => 'FreshInstallCheckFailed(${cause.runtimeType})';
}

/// The secure store, wiped once when the app runs for the first time after
/// it was installed, before anything is read from it. Every call waits for
/// that check, which runs once per run. If the check fails, every call of
/// this run fails too: the session controller then reports that storage is
/// unavailable instead of using a session an earlier install left.
class FreshInstallGuardedStore implements SecureKeyValueStore {
  FreshInstallGuardedStore({required this.inner, required this.marker, required this.wipeAll});

  final SecureKeyValueStore inner;
  final InstallMarker marker;

  /// Deletes every value the app keeps in the secure store.
  final Future<void> Function() wipeAll;

  late final Future<void> _checked = _check();

  Future<void> _check() async {
    final bool known;
    try {
      known = await marker.exists();
    } on Object catch (e) {
      AppLog.warn('the install marker could not be read (${e.runtimeType})');
      throw FreshInstallCheckFailed(e);
    }
    if (known) return;
    try {
      await wipeAll();
    } on Object catch (e) {
      AppLog.warn('what an earlier install left could not be deleted (${e.runtimeType})');
      throw FreshInstallCheckFailed(e);
    }
    AppLog.info('a fresh install: the secure store was emptied');
    try {
      await marker.create();
    } on Object catch (e) {
      // The store is empty now, so this run is safe; the next run wipes again.
      AppLog.warn('the install marker could not be written (${e.runtimeType})');
    }
  }

  @override
  Future<String?> read(String key) async {
    await _checked;
    return inner.read(key);
  }

  @override
  Future<void> write(String key, String value) async {
    await _checked;
    return inner.write(key, value);
  }

  @override
  Future<void> delete(String key) async {
    await _checked;
    return inner.delete(key);
  }
}
