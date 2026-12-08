import 'package:atlas_api/atlas_api.dart' show PhoneCodeRequest;

import '../../../core/network/api_client.dart';
import '../../../core/phone/phone_code_flow.dart';

/// POST /api/v1/auth/phone/code (public): sends a sign-in code by SMS to an
/// Uzbek number. The answer is the same whether or not the number has an
/// account. Checking the code is the session's (`signInWithPhone`), as it
/// signs in. Throws `ApiFailure`.
class PhoneSignInRepository {
  PhoneSignInRepository(this._client);
  final AtlasApiClient _client;

  Future<PhoneCodeSent> requestCode(String phone) async {
    final sent = await _client.call(
      (api) => api.getAuthApi().requestPhoneCode(phoneCodeRequest: PhoneCodeRequest((b) => b..phone = phone)),
    );
    return PhoneCodeSent(
      phone: sent.phone,
      resendAfter: Duration(seconds: sent.resendAfterSeconds),
    );
  }
}
