import 'package:atlas_api/atlas_api.dart' show Language, ProfilePatchRequest;

import '../network/api_client.dart';
import '../network/api_failure.dart';
import 'app_language.dart';

/// The server's two language calls (docs/plan/M3.md, B10), through the
/// generated client.
abstract interface class LanguageRepository {
  /// The language the server proposes from the country of the caller's
  /// address (`GET /api/v1/app/language`), or null when it has none.
  /// Throws an [ApiFailure] when the server cannot be asked.
  Future<AppLanguage?> proposal();

  /// Keeps [language] in the signed-in user's profile
  /// (`PATCH /api/v1/profile` with `language`), so the server's e-mails use
  /// it. Returns the language the answer says the profile has now (its
  /// `user.language`), null when the answer does not say (a server older
  /// than B10). Throws an [ApiFailure] when it was not saved.
  Future<AppLanguage?> saveToProfile(AppLanguage language);
}

/// The contract's language and the app's.
extension AppLanguageWire on AppLanguage {
  Language get wire => switch (this) {
    AppLanguage.uz => Language.uz,
    AppLanguage.en => Language.en,
    AppLanguage.ru => Language.ru,
  };

  /// The app's language for a contract value; null for none, or for a value
  /// this app does not know yet.
  static AppLanguage? of(Language? wire) => switch (wire) {
    Language.uz => AppLanguage.uz,
    Language.en => AppLanguage.en,
    Language.ru => AppLanguage.ru,
    _ => null,
  };
}

class DioLanguageRepository implements LanguageRepository {
  DioLanguageRepository(this._client);
  final AtlasApiClient _client;

  static const proposalPath = '/api/v1/app/language';
  static const profilePath = '/api/v1/profile';

  @override
  Future<AppLanguage?> proposal() async {
    final r = await _client.call((api) => api.getServiceApi().getAppLanguage());
    return AppLanguageWire.of(r.language);
  }

  @override
  Future<AppLanguage?> saveToProfile(AppLanguage language) async {
    final r = await _client.call(
      (api) => api.getProfileApi().updateProfile(
        profilePatchRequest: ProfilePatchRequest((b) => b..language = language.wire),
      ),
    );
    return AppLanguageWire.of(r.user.language);
  }
}
