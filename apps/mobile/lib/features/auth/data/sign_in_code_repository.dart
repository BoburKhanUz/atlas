import 'package:atlas_api/atlas_api.dart' show EmailSignInCodeRequest, PhoneCodeRequest;

import '../../../core/contact_code/contact_channel.dart';
import '../../../core/contact_code/contact_code_flow.dart' show ContactCodeSent;
import '../../../core/network/api_client.dart';

/// Asks for a sign-in code (public): `POST /api/v1/auth/phone/code` for an
/// Uzbek number, `POST /api/v1/auth/email/code` for an address. The answer is
/// the same whether or not the number or the address has an account. Each is
/// ONE request, never retried automatically (a second ask would replace the
/// code and restart the wait). Checking the code is the session's
/// (`signInWithPhone`, `signInWithEmail`), as it signs in. Throws
/// `ApiFailure`.
class SignInCodeRepository {
  SignInCodeRepository(this._client);
  final AtlasApiClient _client;

  Future<ContactCodeSent> requestCode(ContactChannel channel, String contact) async {
    switch (channel) {
      case ContactChannel.phone:
        final sent = await _client.call(
          (api) => api.getAuthApi().requestPhoneCode(phoneCodeRequest: PhoneCodeRequest((b) => b..phone = contact)),
        );
        return ContactCodeSent(
          contact: sent.phone,
          resendAfter: Duration(seconds: sent.resendAfterSeconds),
        );
      case ContactChannel.email:
        final sent = await _client.call(
          (api) => api.getAuthApi().requestEmailCode(
            emailSignInCodeRequest: EmailSignInCodeRequest((b) => b..email = contact),
          ),
        );
        return ContactCodeSent(
          contact: sent.email,
          resendAfter: Duration(seconds: sent.resendAfterSeconds),
        );
    }
  }
}
