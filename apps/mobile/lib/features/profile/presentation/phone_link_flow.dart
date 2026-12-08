import 'dart:async';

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
    // Read before the first wait: the profile must learn of the link even
    // if this flow ends meanwhile (the app's session machinery can move the
    // user away while the request runs).
    final repository = ref.read(phoneLinkRepositoryProvider);
    final profiles = ref.read(profileRepositoryProvider);
    final profile = ref.read(profileProvider.notifier);
    await repository.verify(phone, code);
    // The profile as the server now has it, so the profile shows the
    // number. A failed read does not undo the link: the profile loads again.
    try {
      profile.replace(await profiles.get());
    } catch (error, stack) {
      final f = failureOf(error, stack);
      AppLog.info('profile not re-read after linking a phone: ${f.describe()}');
      unawaited(profile.refresh());
    }
    return true;
  }

  @override
  String get switchedOffText => phoneLinkOffMessage;
}

/// Told when the owner switched SMS off during the linking.
const phoneLinkOffMessage = 'Telefon raqamni bog‘lash hozir ishlamayapti.';
