import 'package:atlas_api/atlas_api.dart'
    show EmailLinkVerifyRequest, EmailSignInCodeRequest, PhoneCodeRequest, PhoneLinkVerifyRequest;

import '../../../core/contact_code/contact_channel.dart';
import '../../../core/contact_code/contact_code_flow.dart' show ContactCodeSent;
import '../../../core/network/api_client.dart';

/// Linking a phone number (B9) or an e-mail address (AU) to the signed-in
/// account, or replacing the one it has: a code to it, then the code. Each
/// is ONE request, never retried automatically (a second send would replace
/// the code and restart the wait). Throws `ApiFailure`.
class ContactLinkRepository {
  ContactLinkRepository(this._client);
  final AtlasApiClient _client;

  /// `POST /api/v1/profile/phone/code` or `/profile/email/code`.
  Future<ContactCodeSent> requestCode(ContactChannel channel, String contact) async {
    switch (channel) {
      case ContactChannel.phone:
        final r = await _client.call(
          (api) =>
              api.getProfileApi().requestPhoneLinkCode(phoneCodeRequest: PhoneCodeRequest((b) => b..phone = contact)),
        );
        return ContactCodeSent(
          contact: r.phone,
          resendAfter: Duration(seconds: r.resendAfterSeconds),
        );
      case ContactChannel.email:
        final r = await _client.call(
          (api) => api.getProfileApi().requestEmailLinkCode(
            emailSignInCodeRequest: EmailSignInCodeRequest((b) => b..email = contact),
          ),
        );
        return ContactCodeSent(
          contact: r.email,
          resendAfter: Duration(seconds: r.resendAfterSeconds),
        );
    }
  }

  /// `POST /api/v1/profile/phone/verify` or `/profile/email/verify`: the
  /// account now has [contact], in place of the one before.
  Future<void> verify(ContactChannel channel, String contact, String code) => switch (channel) {
    ContactChannel.phone => _client.call(
      (api) => api.getProfileApi().verifyPhoneLink(
        phoneLinkVerifyRequest: PhoneLinkVerifyRequest(
          (b) => b
            ..phone = contact
            ..code = code,
        ),
      ),
    ),
    ContactChannel.email => _client.call(
      (api) => api.getProfileApi().verifyEmailLink(
        emailLinkVerifyRequest: EmailLinkVerifyRequest(
          (b) => b
            ..email = contact
            ..code = code,
        ),
      ),
    ),
  };
}
