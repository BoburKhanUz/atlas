import 'package:atlas_api/atlas_api.dart' show Language, TelegramAttemptRequest, TelegramSignInStartRequest;

import '../../../core/contact_code/contact_code_flow.dart' show ContactCodeSent;
import '../../../core/network/api_client.dart';
import '../../../core/network/api_failure.dart';
import 'telegram_attempt.dart';

/// Starts a sign-in through the Lookly Telegram bot
/// (`POST /api/v1/auth/telegram/start`) and asks for its one-time SMS proof
/// (`…/sms-code`), both public. Each is ONE request, never retried
/// automatically. Checking the codes is the session's (`signInWithTelegram`,
/// `signInWithTelegramSms`), as they sign in. Throws `ApiFailure`.
class TelegramSignInRepository {
  TelegramSignInRepository(this._client);
  final AtlasApiClient _client;

  /// [language] is the app's: the bot writes in it, and a new account gets
  /// it. [now] is when the answer's time starts to run.
  Future<TelegramAttempt> start({required String language, required DateTime Function() now}) async {
    final answer = await _client.call(
      (api) => api.getAuthApi().startTelegramSignIn(
        telegramSignInStartRequest: TelegramSignInStartRequest((b) => b..language = Language.valueOf(language)),
      ),
    );
    final url = TelegramAttempt.botLink(answer.url, id: answer.attemptId);
    if (url == null) throw const UnexpectedResponseFailure(reason: 'the link is not this attempt\'s in Telegram');
    return TelegramAttempt(
      id: answer.attemptId,
      secret: answer.secret,
      url: url,
      deadline: now().add(Duration(seconds: answer.expiresInSeconds)),
    );
  }

  Future<ContactCodeSent> requestSmsCode(TelegramAttempt attempt) async {
    final sent = await _client.call(
      (api) => api.getAuthApi().requestTelegramSmsCode(
        telegramAttemptRequest: TelegramAttemptRequest(
          (b) => b
            ..attemptId = attempt.id
            ..secret = attempt.secret,
        ),
      ),
    );
    return ContactCodeSent(
      contact: sent.phone,
      resendAfter: Duration(seconds: sent.resendAfterSeconds),
    );
  }
}
