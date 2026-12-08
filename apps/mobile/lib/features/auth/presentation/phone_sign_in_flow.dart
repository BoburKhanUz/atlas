import '../../../core/logging/app_log.dart';
import '../../../core/phone/phone_code_flow.dart';
import '../../../core/session/providers.dart';
import '../../../core/session/session_controller.dart' show SignInRefused;
import '../providers.dart';

/// Signing in with a phone number and an SMS code (M8): the code is asked
/// for through [PhoneSignInRepository] and checked by the session, which
/// signs in (200) or signs in a new account (201). Where the user goes next
/// is the router's: it leaves the sign-in pages once the session is
/// authenticated, and the consent gate shows a new account the legal texts.
class PhoneSignInFlow extends PhoneCodeFlow {
  @override
  Future<PhoneCodeSent> sendCode(String phone) => ref.read(phoneSignInRepositoryProvider).requestCode(phone);

  @override
  Future<bool> checkCode(String phone, String code) async {
    try {
      await ref.read(sessionControllerProvider).signInWithPhone(phone: phone, code: code);
      return true;
    } on SignInRefused catch (e) {
      // Nothing was sent: a session already exists, or another sign-in on
      // this device is running. Either way that session decides where the
      // router takes the user (as a second tap on the e-mail sign-in), so
      // this is no failure to show, and the code stays unused.
      AppLog.info('phone code not sent: ${e.reason}');
      return false;
    }
  }
}
