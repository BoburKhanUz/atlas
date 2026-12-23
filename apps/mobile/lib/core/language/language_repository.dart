import 'package:dio/dio.dart';

import '../logging/app_log.dart';
import '../network/api_client.dart';
import '../network/api_failure.dart';
import '../network/interceptors.dart';
import 'app_language.dart';

/// The server's two language calls (docs/plan/M3.md, B10). They are called
/// on their paths directly: the generated client does not have them yet.
abstract interface class LanguageRepository {
  /// The language the server proposes from the country of the caller's
  /// address (`GET /api/v1/app/language`), or null when it has none.
  /// Throws an [ApiFailure] when the server cannot be asked.
  Future<AppLanguage?> proposal();

  /// Keeps [language] in the signed-in user's profile
  /// (`PATCH /api/v1/profile` with `language`), so the server's e-mails use
  /// it. Throws an [ApiFailure] when it was not saved.
  Future<void> saveToProfile(AppLanguage language);
}

class DioLanguageRepository implements LanguageRepository {
  DioLanguageRepository(this._client);
  final AtlasApiClient _client;

  static const proposalPath = '/api/v1/app/language';
  static const profilePath = '/api/v1/profile';

  @override
  Future<AppLanguage?> proposal() async {
    final response = await _client.callResponse((_) => _client.dio.get<Object>(proposalPath));
    final body = response.data;
    if (body is! Map || !body.containsKey('language')) {
      AppLog.warn('API response does not match the contract ($proposalPath)');
      throw UnexpectedResponseFailure(statusCode: response.statusCode, reason: 'body has no language');
    }
    final language = body['language'];
    return language is String ? AppLanguage.fromTag(language) : null;
  }

  @override
  Future<void> saveToProfile(AppLanguage language) => _client.callVoid(
    (_) => _client.dio.request<Object>(
      profilePath,
      data: {'language': language.name},
      options: Options(
        method: 'PATCH',
        contentType: Headers.jsonContentType,
        extra: const {
          AtlasRequestExtra.secure: [
            {'type': 'http', 'scheme': 'bearer', 'name': 'bearerAuth'},
          ],
        },
      ),
    ),
  );
}
