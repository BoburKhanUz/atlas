import '../../../core/contact_code/contact_channel.dart';
import '../../../core/contact_code/contact_code_flow.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/network/api_failure.dart';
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

  @override
  Future<ContactCodeSent> sendCode(String contact) =>
      ref.read(contactLinkRepositoryProvider).requestCode(channel, contact);

  @override
  Future<bool> checkCode(String contact, String code) async {
    // The flow stays alive until the profile has learned of the link, even
    // if its screens close meanwhile (the app's session machinery can move
    // the user away while the request runs).
    final alive = ref.keepAlive();
    try {
      await ref.read(contactLinkRepositoryProvider).verify(channel, contact, code);
      // The profile as the server now has it, so "Kirish usullari" shows the
      // number or the address. A failed read does not undo the link: the
      // profile loads again. The profile is read afresh after each wait, as
      // it is rebuilt when the user or the session changes.
      try {
        final profile = await ref.read(profileRepositoryProvider).get();
        if (ref.mounted) ref.read(profileProvider.notifier).replace(profile);
      } catch (error, stack) {
        final f = failureOf(error, stack);
        AppLog.info('profile not re-read after linking the ${channel.name}: ${f.describe()}');
        if (ref.mounted) ref.invalidate(profileProvider);
      }
      return true;
    } finally {
      alive.close();
    }
  }

  @override
  String get switchedOffText => contactLinkOffMessage(channel);
}

/// Told when the server stopped sending [channel]'s codes during the linking.
String contactLinkOffMessage(ContactChannel channel) => switch (channel) {
  ContactChannel.phone => AppStrings.current.phoneLinkOff,
  ContactChannel.email => AppStrings.current.emailLinkOff,
};
