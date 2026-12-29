import '../../../core/app_policy/providers.dart';
import '../../../core/contact_code/contact_channel.dart';
import '../../../core/contact_code/contact_code_flow.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/network/api_error_code.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/session/providers.dart';
import '../../../core/session/session_controller.dart' show SignInRefused;
import '../data/telegram_attempt.dart';
import '../providers.dart';
import 'sign_in_flow.dart' show signInSwitchedOffMessage;

/// The one SMS code of a sign-in through Telegram whose number already has an
/// account (TELEGRAM_PROOF_REQUIRED, docs/plan/TG-telegram-bot.md): the
/// shared code flow, for a number only the server knows. The attempt it
/// belongs to is `TelegramSignIn`'s, which keeps where this flow stands, so
/// that it goes on after the phone ended the app.
class TelegramProofFlow extends ContactCodeFlow {
  @override
  ContactChannel get channel => ContactChannel.phone;

  @override
  ContactCodeState build() {
    final attempt = ref.read(telegramSignInProvider).attempt;
    if (attempt?.resendAt == null) return const ContactCodeState();
    // A code was asked for before the app was ended.
    return ContactCodeState(step: ContactCodeStep.enterCode, contact: attempt!.phone ?? '', resendAt: attempt.resendAt);
  }

  /// "SMS kod olish": the code step comes next, unless it was refused.
  Future<void> ask() async {
    if (await requestShared() != CodeRequestOutcome.refused) _keep();
  }

  @override
  Future<void> resend() async {
    await super.resend();
    _keep();
  }

  void _keep() {
    if (!ref.mounted || state.step != ContactCodeStep.enterCode) return;
    if (!(ref.read(telegramSignInProvider).step?.goesOn ?? false)) return;
    ref
        .read(telegramSignInProvider.notifier)
        .proofAt(TelegramStep.smsCode, phone: state.contact, resendAt: state.resendAt);
  }

  TelegramAttempt get _attempt => switch (ref.read(telegramSignInProvider).attempt) {
    final attempt? => attempt,
    // It ended while this was on screen (its time passed).
    null => throw const ApiHttpFailure(statusCode: 400, code: ApiErrorCode.telegramSignInExpired),
  };

  @override
  Future<ContactCodeSent> sendCode(String contact) async =>
      ref.read(telegramSignInRepositoryProvider).requestSmsCode(_attempt);

  @override
  Future<bool> checkCode(String contact, String code) async {
    final attempt = _attempt;
    try {
      await ref
          .read(sessionControllerProvider)
          .signInWithTelegramSms(attemptId: attempt.id, secret: attempt.secret, code: code);
      return true;
    } on SignInRefused catch (e) {
      // As in SignInFlow: the session there is decides.
      AppLog.info('Telegram SMS code not sent: ${e.reason}');
      return false;
    }
  }

  @override
  Future<bool> takes(ApiFailure failure) async {
    if (failure is! ApiHttpFailure) return false;
    final telegram = ref.read(telegramSignInProvider.notifier);
    switch (failure.code) {
      case ApiErrorCode.telegramSignInExpired:
        telegram.over();
        return true;
      case ApiErrorCode.featureDisabled:
        // Telegram or SMS: the refusal does not say which, the switches do.
        await _readSwitches();
        // With Telegram off the attempt ended and its page is left.
        if (ref.mounted && ref.read(featureSwitchesProvider).telegramSignIn) telegram.notLinked();
        return true;
      case ApiErrorCode.accountBlocked:
        telegram.discard();
        return false;
      default:
        return false;
    }
  }

  Future<void> _readSwitches() async {
    try {
      await ref.read(appPolicyRepositoryProvider).get();
    } catch (error, stack) {
      AppLog.info('feature switches not read: ${failureOf(error, stack).describe()}');
    }
  }

  @override
  String get switchedOffText => signInSwitchedOffMessage(channel);
}
