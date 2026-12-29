import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/app_policy/providers.dart';
import '../../../core/contact_code/contact_channel.dart';
import '../../../core/contact_code/contact_entry_view.dart';
import '../../../core/contact_code/leave_when_switched_off.dart';
import '../../../core/design/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/widgets/auth_illustration.dart';
import '../../../core/widgets/lookly_block_button.dart';
import '../providers.dart';
import 'phone_sign_in_art.dart';
import 'sign_in_flow.dart' show signInSwitchedOffMessage;
import 'sign_in_page.dart';
import 'signed_out_notice.dart';
import 'telegram_start.dart';

/// The server stopped sending [channel]'s codes while the user is signing in
/// with one: on to the first screen of the ways that are left. For both steps
/// of the sign-in.
void leaveWhenSignInSwitchedOff(BuildContext context, WidgetRef ref, ContactChannel channel) => leaveWhenSwitchedOff(
  context,
  ref,
  channel.feature,
  message: signInSwitchedOffMessage(channel),
  leave: () => context.go(firstSignInRoute(ref.read(featureSwitchesProvider))),
);

/// The one way into Lookly (docs/plan/AU-one-sign-in.md), laid out as the
/// owner's mockup `design/m8-phone-sign-in.jpg` ([SignInPage]): the number
/// after `+998 ⌄` or the e-mail address and "Kod olish", then under "yoki"
/// the other ways the server has. There is no password and no registration:
/// a new number or address makes the account. The phone number comes first
/// while SMS sign-in is on (R3), otherwise the address does; the first screen
/// says why the user is signed out, and has "Telegram orqali kirish" while
/// that is on (TG2).
class SignInScreen extends ConsumerWidget {
  const SignInScreen({super.key, required this.channel});

  final ContactChannel channel;

  /// The other of the two, with the key of its button.
  (ContactChannel, String) get _other => switch (channel) {
    ContactChannel.phone => (ContactChannel.email, 'phone.toEmail'),
    ContactChannel.email => (ContactChannel.phone, 'email.toPhone'),
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    leaveWhenSignInSwitchedOff(context, ref, channel);
    final features = ref.watch(featureSwitchesProvider);
    final (other, _) = _other;
    final otherOn = features.isOn(other.feature);
    // The first screen: the number, or the address while SMS is off.
    final first = channel == ContactChannel.phone || !otherOn;
    final starting = ref.watch(telegramSignInProvider.select((s) => s.starting));
    final view = ContactEntryView(
      flow: signInFlowProvider(channel),
      held: starting,
      notice: signedOutNotice(ref, supportKeyPrefix: '${channel.name}.support'),
      onCodeStep: () => context.go(switch (channel) {
        ContactChannel.phone => AtlasRoutes.phoneSignInCode,
        ContactChannel.email => AtlasRoutes.emailSignInCode,
      }),
      layout: (context, parts) =>
          _page(context, parts, otherOn: otherOn, telegramOn: first && features.telegramSignIn, starting: starting),
    );
    // The number is the first screen while SMS sign-in is on: back from the
    // address returns to it instead of leaving the app. No leaving while a
    // Telegram sign-in starts: its answer belongs to this screen.
    final busy = ref.watch(signInFlowProvider(channel).select((s) => s.busy)) || starting;
    return PopScope(
      canPop: first && !starting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !busy && !first) context.go(AtlasRoutes.phoneSignIn);
      },
      child: view,
    );
  }

  Widget _page(
    BuildContext context,
    ContactEntryParts parts, {
    required bool otherOn,
    required bool telegramOn,
    required bool starting,
  }) {
    final l = context.l10n;
    final keys = channel.name;
    final busy = parts.busy || starting;
    final (other, otherKey) = _other;
    final (title, line, picture) = switch (channel) {
      ContactChannel.phone => (
        l.signInTitle,
        l.phoneSmsCode,
        PhoneSignInArt(size: SignInPage.compact(context) ? 76 : 104),
      ),
      ContactChannel.email => (
        l.phoneWithEmail,
        l.emailCodeLine,
        const AuthIllustration(AuthIllustration.envelope, pictureKey: Key('email.illustration')),
      ),
    };
    return SignInPage(
      keys: keys,
      picture: picture,
      title: title,
      line: line,
      busy: busy,
      body: [
        ?parts.notice,
        parts.field,
        const SizedBox(height: AtlasSpacing.md + AtlasSpacing.xxs),
        LooklyBlockButton(
          key: Key('$keys.submit'),
          label: l.phoneGetCode,
          loading: parts.busy,
          onPressed: starting ? null : parts.submit,
        ),
      ],
      others: [
        if (telegramOn) TelegramStart(outlined: true, enabled: !parts.busy),
        if (otherOn) signInOtherWay(context, key: Key(otherKey), to: other, enabled: !busy),
      ],
    );
  }
}
