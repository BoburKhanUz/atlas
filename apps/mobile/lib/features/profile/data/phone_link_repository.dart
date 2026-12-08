import 'package:atlas_api/atlas_api.dart' show PhoneCodeRequest, PhoneLinkVerifyRequest;

import '../../../core/network/api_client.dart';
import '../../../core/phone/phone_code_flow.dart' show PhoneCodeSent;

/// Linking a phone number to the signed-in account (B9): an SMS code to the
/// number, then the code. Each is ONE request, never retried automatically
/// (a second send would cost an SMS and restart the wait). Throws
/// `ApiFailure`.
class PhoneLinkRepository {
  PhoneLinkRepository(this._client);
  final AtlasApiClient _client;

  /// `POST /api/v1/profile/phone/code` for [phone] (`+998…`).
  Future<PhoneCodeSent> requestCode(String phone) async {
    final r = await _client.call(
      (api) => api.getProfileApi().requestPhoneLinkCode(phoneCodeRequest: PhoneCodeRequest((b) => b..phone = phone)),
    );
    return PhoneCodeSent(
      phone: r.phone,
      resendAfter: Duration(seconds: r.resendAfterSeconds),
    );
  }

  /// `POST /api/v1/profile/phone/verify`: links [phone] with [code] and
  /// returns the number now linked.
  Future<String> verify(String phone, String code) async {
    final r = await _client.call(
      (api) => api.getProfileApi().verifyPhoneLink(
        phoneLinkVerifyRequest: PhoneLinkVerifyRequest(
          (b) => b
            ..phone = phone
            ..code = code,
        ),
      ),
    );
    return r.phone;
  }
}
