import 'dart:async';

import '../../../core/contact_code/contact_channel.dart';
import '../../../core/contact_code/contact_code_flow.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/network/request_outcome.dart';
import '../../../core/profile/profile_data.dart';
import '../../../core/profile/providers.dart';
import '../providers.dart';

/// Linking, changing or confirming the account's phone number or e-mail
/// address from "Kirish usullari" (M8 stories 15–17, AU): the shared code
/// flow with the profile's two server calls. A session that ended or a
/// consent to give again are handled by the app's session machinery, as for
/// every profile request: the router moves the user to sign-in or the
/// consent screen.
class ContactLinkFlow extends ContactCodeFlow {
  ContactLinkFlow(this.channel);

  @override
  final ContactChannel channel;

  /// The contact whose last check ended with neither its answer nor the
  /// profile to say whether it was linked: the server may have used its code.
  String? _unanswered;

  @override
  Future<ContactCodeSent> sendCode(String contact) {
    final repository = ref.read(contactLinkRepositoryProvider);
    return ref.read(methodProofGateProvider.notifier).proven(() => repository.requestCode(channel, contact));
  }

  @override
  Future<bool> checkCode(String contact, String code) async {
    // The flow stays alive until the profile has learned of the link, even
    // if its screens close meanwhile (the app's session machinery can move
    // the user away while the request runs).
    final alive = ref.keepAlive();
    try {
      try {
        final repository = ref.read(contactLinkRepositoryProvider);
        await ref.read(methodProofGateProvider.notifier).proven(() => repository.verify(channel, contact, code));
      } on ApiFailure catch (f) {
        // The answer was lost, so the code may have been accepted: the
        // profile says. So it does when a code tried again after that is
        // gone, as a used one is. Unless it shows the contact, the failure
        // stands.
        final usedBefore = _unanswered == contact && f is ApiHttpFailure && f.code == channel.expiredCode;
        if (definitelyNoEffect(f) && !usedBefore) rethrow;
        final profile = await _readProfile();
        _unanswered = profile == null ? contact : null;
        if (!_linked(profile, contact)) rethrow;
        return true;
      }
      // The profile as the server now has it, so "Kirish usullari" shows the
      // number or the address. A failed read does not undo the link.
      await _readProfile();
      return true;
    } finally {
      alive.close();
    }
  }

  /// The profile as the server now has it, also put on the screens; null when
  /// it cannot be read (it then loads again). The notifier is read afresh
  /// after the wait, as it is rebuilt when the user or the session changes.
  Future<ProfileData?> _readProfile() async {
    // A new number unlinks Telegram, and so may an address confirmed for the
    // first time.
    unawaited(ref.read(telegramLinkProvider.notifier).readAnew());
    try {
      final profile = await ref.read(profileRepositoryProvider).get();
      if (ref.mounted) ref.read(profileProvider.notifier).replace(profile);
      return profile;
    } catch (error, stack) {
      final f = failureOf(error, stack);
      AppLog.info('profile not re-read after linking the ${channel.name}: ${f.describe()}');
      if (ref.mounted) ref.invalidate(profileProvider);
      return null;
    }
  }

  /// [contact] is the account's own on [profile], an address confirmed too.
  bool _linked(ProfileData? profile, String contact) => switch (channel) {
    ContactChannel.phone => profile?.phone == contact,
    ContactChannel.email => profile?.email == contact && profile?.emailVerified == true,
  };

  @override
  String get switchedOffText => contactLinkOffMessage(channel);
}

/// Told when the server stopped sending [channel]'s codes during the linking.
String contactLinkOffMessage(ContactChannel channel) => switch (channel) {
  ContactChannel.phone => AppStrings.current.phoneLinkOff,
  ContactChannel.email => AppStrings.current.emailLinkOff,
};
