import 'package:atlas_api/atlas_api.dart' show PasswordChangeRequest;

import '../../../core/network/api_client.dart';

/// Changing the password of the signed-in account (B9). One request, never
/// retried automatically: a wrong present password counts against the
/// account's sign-in failure limit. Throws `ApiFailure`.
class PasswordChangeRepository {
  PasswordChangeRepository(this._client);
  final AtlasApiClient _client;

  /// `POST /api/v1/profile/password`. The server keeps this session and
  /// signs out the account's other devices.
  Future<void> change({required String currentPassword, required String newPassword}) => _client.callVoid(
    (api) => api.getProfileApi().changePassword(
      passwordChangeRequest: PasswordChangeRequest(
        (b) => b
          ..currentPassword = currentPassword
          ..newPassword = newPassword,
      ),
    ),
  );
}
