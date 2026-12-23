import '../../../core/l10n/l10n.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/phone/phone_code_flow.dart';
import '../../../core/profile/providers.dart';
import '../providers.dart';

/// Linking a phone number to the signed-in account from the profile (M8
/// stories 15–17): the shared code flow with the profile's two server calls.
/// A session that ended or a consent to give again are handled by the
/// app's session machinery, as for every profile request: the router moves
/// the user to sign-in or the consent screen.
class PhoneLinkFlow extends PhoneCodeFlow {
  @override
  Future<PhoneCodeSent> sendCode(String phone) => ref.read(phoneLinkRepositoryProvider).requestCode(phone);

  @override
  Future<bool> checkCode(String phone, String code) async {
    // The flow stays alive until the profile has learned of the link, even
    // if its screens close meanwhile (the app's session machinery can move
    // the user away while the request runs).
    final alive = ref.keepAlive();
    try {
      await ref.read(phoneLinkRepositoryProvider).verify(phone, code);
      // The profile as the server now has it, so the profile shows the
      // number. A failed read does not undo the link: the profile loads
      // again. The profile is read afresh after each wait, as it is rebuilt
      // when the user or the session changes.
      try {
        final profile = await ref.read(profileRepositoryProvider).get();
        if (ref.mounted) ref.read(profileProvider.notifier).replace(profile);
      } catch (error, stack) {
        final f = failureOf(error, stack);
        AppLog.info('profile not re-read after linking a phone: ${f.describe()}');
        if (ref.mounted) ref.invalidate(profileProvider);
      }
      return true;
    } finally {
      alive.close();
    }
  }

  @override
  String get switchedOffText => phoneLinkOffMessage;
}

/// Told when the owner switched SMS off during the linking.
String get phoneLinkOffMessage => AppStrings.current.phoneLinkOff;
