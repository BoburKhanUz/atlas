import '../logging/app_log.dart';
import 'token_store.dart';

/// Every per-user key the app keeps in secure storage, named in one place so
/// that account deletion removes exactly these for the deleted user — never
/// another user's. The features' stores read and write under these keys.
abstract final class LocalUserData {
  /// How onboarding ended on this device (the onboarding feature).
  static String onboardingMarkerKey(String userId) => 'atlas.onboarding.v1.${_safe(userId)}';

  /// The interrupted upload to resume (the wardrobe feature).
  static String pendingUploadKey(String userId) => 'atlas.upload.pending.v1.${_safe(userId)}';

  /// The manually chosen weather city.
  static String weatherCityKey(String userId) => 'atlas.weather.city.${_safe(userId)}';

  /// The morning reminder's settings (on or off, the time, the Home card).
  static String reminderKey(String userId) => 'atlas.reminder.v1.${_safe(userId)}';

  /// The app's language as last saved in this user's profile (M3): sent
  /// again only when the choice differs.
  static String languageSyncedKey(String userId) => 'atlas.language.synced.v1.${_safe(userId)}';

  /// The linking of a Telegram account that is under way (the profile).
  static String telegramLinkKey(String userId) => 'atlas.telegram.link.v1.${_safe(userId)}';

  static String _safe(String userId) => userId.replaceAll(RegExp('[^A-Za-z0-9_-]'), '_');

  static List<String> keysFor(String userId) => [
    onboardingMarkerKey(userId),
    pendingUploadKey(userId),
    weatherCityKey(userId),
    reminderKey(userId),
    languageSyncedKey(userId),
    telegramLinkKey(userId),
  ];

  /// Deletes them; a failure is logged (type only) and the rest continue.
  static Future<void> clear(SecureKeyValueStore kv, String userId) async {
    for (final key in keysFor(userId)) {
      try {
        await kv.delete(key).timeout(const Duration(seconds: 5));
      } on Object catch (e) {
        AppLog.warn('a local per-user value was not deleted (${e.runtimeType})');
      }
    }
  }
}
