import 'package:atlas_api/atlas_api.dart'
    as api
    show MethodProofChannel, MethodProofCodeRequest, MethodProofVerifyRequest;

import '../../../core/contact_code/contact_channel.dart';
import '../../../core/contact_code/contact_code_flow.dart' show ContactCodeSent;
import '../../../core/network/api_client.dart';

/// What a proof of a way to sign in can be now (the server's answer).
class MethodProofOptions {
  const MethodProofOptions({required this.required, required this.contacts, required this.telegram});

  /// A change would be refused now.
  final bool required;

  /// The account's confirmed number and address a code can be sent to now.
  final Map<ContactChannel, String> contacts;

  /// A Telegram account is linked: signing in through it again is a proof.
  final bool telegram;
}

/// Protecting the account (docs/plan/AP-account-protection.md): the proof of a
/// way to sign in before one changes, and signing the other devices out. Each
/// call is ONE request, never retried automatically. Throws `ApiFailure`.
class AccountProtectionRepository {
  AccountProtectionRepository(this._client);
  final AtlasApiClient _client;

  Future<MethodProofOptions> proof() async {
    final r = await _client.call((a) => a.getProfileApi().getMethodProof());
    return MethodProofOptions(
      required: r.required_,
      contacts: {ContactChannel.phone: ?r.phone, ContactChannel.email: ?r.email},
      telegram: r.telegram,
    );
  }

  /// Sends a code to the account's own number or address.
  Future<ContactCodeSent> requestCode(ContactChannel channel) async {
    final r = await _client.call(
      (a) => a.getProfileApi().requestMethodProofCode(
        methodProofCodeRequest: api.MethodProofCodeRequest((b) => b..channel = _wire(channel)),
      ),
    );
    return ContactCodeSent(
      contact: r.sentTo,
      resendAfter: Duration(seconds: r.resendAfterSeconds),
    );
  }

  Future<void> verify(ContactChannel channel, String code) => _client.call(
    (a) => a.getProfileApi().verifyMethodProof(
      methodProofVerifyRequest: api.MethodProofVerifyRequest(
        (b) => b
          ..channel = _wire(channel)
          ..code = code,
      ),
    ),
  );

  /// Ends every session of the account but this one.
  Future<void> signOutOthers() => _client.call((a) => a.getProfileApi().signOutOtherDevices());

  static api.MethodProofChannel _wire(ContactChannel channel) => switch (channel) {
    ContactChannel.phone => api.MethodProofChannel.phone,
    ContactChannel.email => api.MethodProofChannel.email,
  };
}
