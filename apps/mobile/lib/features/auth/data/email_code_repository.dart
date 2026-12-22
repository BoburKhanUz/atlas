import 'package:atlas_api/atlas_api.dart'
    show PasswordForgotRequest, PasswordResetCodeRequest, RegisterCodeRequest, EmailCodeResponse;

import '../../../core/network/api_client.dart';
import '../domain/email_code_sent.dart';

/// The e-mailed six-digit codes (B9, public endpoints): one before
/// registering, one to set a new password. Each is ONE request, never
/// retried automatically (a second ask would replace the code and restart
/// the wait). Checking the registration code is the session's
/// (`register` with `emailCode`), as it signs in. Throws `ApiFailure`.
class EmailCodeRepository {
  EmailCodeRepository(this._client);
  final AtlasApiClient _client;

  /// `POST /api/v1/auth/register/code`: CONFLICT when the address already
  /// has an account; FEATURE_DISABLED while the owner's switch is off.
  Future<EmailCodeSent> requestRegisterCode(String email) async => _sent(
    await _client.call(
      (api) => api.getAuthApi().requestRegisterCode(registerCodeRequest: RegisterCodeRequest((b) => b..email = email)),
    ),
  );

  /// `POST /api/v1/auth/password/code`: the same answer whether or not the
  /// address has an account; PASSWORD_RESET_UNAVAILABLE while the server
  /// cannot send mail.
  Future<EmailCodeSent> requestPasswordResetCode(String email) async => _sent(
    await _client.call(
      (api) => api.getAuthApi().requestPasswordResetCode(
        passwordForgotRequest: PasswordForgotRequest((b) => b..email = email),
      ),
    ),
  );

  /// `POST /api/v1/auth/password/reset-code`: sets [password] for [email]'s
  /// account with the e-mailed [code]; the server then signs out every
  /// session of that account.
  Future<void> resetPassword({required String email, required String code, required String password}) =>
      _client.callVoid(
        (api) => api.getAuthApi().resetPasswordWithCode(
          passwordResetCodeRequest: PasswordResetCodeRequest(
            (b) => b
              ..email = email
              ..code = code
              ..password = password,
          ),
        ),
      );

  static EmailCodeSent _sent(EmailCodeResponse r) => EmailCodeSent(
    email: r.email,
    resendAfter: Duration(seconds: r.resendAfterSeconds),
  );
}
