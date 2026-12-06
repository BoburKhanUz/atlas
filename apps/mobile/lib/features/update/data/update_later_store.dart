import '../../../core/logging/app_log.dart';
import '../../../core/session/token_store.dart';

/// "Keyinroq" on the optional update: which released version the user put
/// off, and when (docs/plan/P0-app-policy.md, decision 4). One value per
/// install, in the app's secure key-value store (not backed up).
class UpdateLaterStore {
  UpdateLaterStore(this._kv);
  final SecureKeyValueStore _kv;

  static const storageKey = 'atlas.update.later.v1';

  /// The version put off and when (UTC), or null: none, unreadable or not
  /// in this format.
  Future<({String version, DateTime at})?> read() async {
    try {
      final raw = await _kv.read(storageKey).timeout(const Duration(seconds: 5));
      final parts = raw?.split('|');
      if (parts == null || parts.length != 2 || parts[0].isEmpty) return null;
      final at = DateTime.tryParse(parts[1]);
      return at == null ? null : (version: parts[0], at: at.toUtc());
    } on Object catch (e) {
      AppLog.warn('update reminder unreadable (${e.runtimeType})');
      return null;
    }
  }

  Future<void> save(String version, DateTime at) async {
    try {
      await _kv.write(storageKey, '$version|${at.toUtc().toIso8601String()}').timeout(const Duration(seconds: 5));
    } on Object catch (e) {
      AppLog.warn('update reminder not saved (${e.runtimeType})');
    }
  }
}
