import '../../../core/contact_code/contact_channel.dart';
import '../../../core/contact_code/contact_code_flow.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/session/providers.dart';
import '../../../core/session/session_controller.dart' show SignInRefused;
import '../providers.dart';

/// Signing in with a code sent to a phone number (M8) or an e-mail address
/// (docs/plan/AU-one-sign-in.md): the code is asked for through
/// `SignInCodeRepository` and checked by the session, which signs in (200) or
/// signs in a new account (201). Where the user goes next is the router's: it
/// leaves the sign-in pages once the session is authenticated, and the
/// consent gate asks a new account for the birth date and the consents.
class SignInFlow extends ContactCodeFlow {
  SignInFlow(this.channel);

  @override
  final ContactChannel channel;

  @override
  Future<ContactCodeSent> sendCode(String contact) =>
      ref.read(signInCodeRepositoryProvider).requestCode(channel, contact);

  @override
  Future<bool> checkCode(String contact, String code) async {
    final session = ref.read(sessionControllerProvider);
    try {
      switch (channel) {
        case ContactChannel.phone:
          await session.signInWithPhone(phone: contact, code: code);
        case ContactChannel.email:
          await session.signInWithEmail(email: contact, code: code);
      }
      return true;
    } on SignInRefused catch (e) {
      // Nothing was sent: a session already exists, or another sign-in on
      // this device is running. Either way that session decides where the
      // router takes the user, so this is no failure to show, and the code
      // stays unused.
      AppLog.info('sign-in code not sent: ${e.reason}');
      return false;
    }
  }

  @override
  String get switchedOffText => signInSwitchedOffMessage(channel);
}

/// Told when the server stopped sending [channel]'s codes meanwhile.
String signInSwitchedOffMessage(ContactChannel channel) => switch (channel) {
  ContactChannel.phone => AppStrings.current.phoneSwitchedOff,
  ContactChannel.email => AppStrings.current.emailSwitchedOff,
};
