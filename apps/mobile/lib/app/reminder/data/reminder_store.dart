import '../../../core/logging/app_log.dart';
import '../../../core/session/local_user_data.dart';
import '../../../core/session/token_store.dart';
import '../domain/reminder.dart';

/// The reminder settings of one account on this phone, in the app's secure
/// key-value store (not backed up; removed with the account).
class ReminderStore {
  ReminderStore(this._kv);
  final SecureKeyValueStore _kv;

  /// The stored settings (the initial ones when none are stored), or null
  /// when they cannot be read now.
  Future<ReminderSettings?> read(String userId) async {
    try {
      final raw = await _kv.read(LocalUserData.reminderKey(userId)).timeout(const Duration(seconds: 5));
      return ReminderSettings.decode(raw);
    } on Object catch (e) {
      AppLog.warn('reminder settings unreadable (${e.runtimeType})');
      return null;
    }
  }

  /// Returns whether they were saved; a failure is logged (type only).
  Future<bool> save(String userId, ReminderSettings settings) async {
    try {
      await _kv.write(LocalUserData.reminderKey(userId), settings.encode()).timeout(const Duration(seconds: 5));
      return true;
    } on Object catch (e) {
      AppLog.warn('reminder settings not saved (${e.runtimeType})');
      return false;
    }
  }
}
