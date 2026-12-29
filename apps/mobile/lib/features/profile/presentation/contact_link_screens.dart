import 'dart:async';

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/contact_code/code_entry_view.dart';
import '../../../core/contact_code/contact_channel.dart';
import '../../../core/contact_code/contact_code_flow.dart';
import '../../../core/contact_code/contact_entry_view.dart';
import '../../../core/contact_code/leave_when_switched_off.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/widgets/form_scaffold.dart';
import '../providers.dart';
import 'contact_link_flow.dart' show contactLinkOffMessage;

/// Back to "Kirish usullari", closing [channel]'s steps together: a result
/// handed from one to the other would be lost if the router looked at the
/// routes again meanwhile (it does whenever the session changes). After the
/// frame, for the same reason: the change that ends the linking can make the
/// router look, which would bring a page closed just before it back.
Future<void> _leave(BuildContext context, ContactChannel channel) async {
  final router = GoRouter.of(context);
  final steps = switch (channel) {
    ContactChannel.phone => const {AtlasRoutes.profilePhone, AtlasRoutes.profilePhoneCode},
    ContactChannel.email => const {AtlasRoutes.profileEmail, AtlasRoutes.profileEmailCode},
  };
  await WidgetsBinding.instance.endOfFrame;
  if (!context.mounted) return;
  while (steps.contains(router.state.matchedLocation)) {
    if (!router.canPop()) return router.go(AtlasRoutes.profileSignInMethods);
    router.pop();
  }
}

/// Both steps: back on "Kirish usullari", told so, once the number or the
/// address is on the account, or once the server stopped sending these codes.
/// Both listen; only the one on top acts.
void _leaveWhenEnded(BuildContext context, WidgetRef ref, ContactChannel channel) {
  ref.listen(contactLinkFlowProvider(channel).select((s) => s.step), (previous, step) {
    if (step != ContactCodeStep.done || previous == ContactCodeStep.done) return;
    if (!(ModalRoute.isCurrentOf(context) ?? true)) return;
    HapticFeedback.lightImpact();
    final l = context.l10n;
    final done = switch (channel) {
      ContactChannel.phone => l.phoneLinked,
      ContactChannel.email => l.emailConfirmed,
    };
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done)));
    unawaited(_leave(context, channel));
  });
  leaveWhenSwitchedOff(
    context,
    ref,
    channel.feature,
    message: contactLinkOffMessage(channel),
    leave: () => unawaited(_leave(context, channel)),
  );
}

/// Step one: the number or the address. It links one to an account without
/// it, or replaces the account's; [confirming] fills in the account's own
/// address, not confirmed yet.
class ContactLinkScreen extends ConsumerWidget {
  const ContactLinkScreen({super.key, required this.channel, this.confirming = false});

  final ContactChannel channel;
  final bool confirming;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    _leaveWhenEnded(context, ref, channel);
    // Confirming the account's own address for the first time takes the
    // number off it, which is said before a code is asked for; another
    // address in its place leaves the number.
    final takesPhone = switch (channel) {
      ContactChannel.phone => null,
      ContactChannel.email => ref.watch(
        profileProvider.select(
          (s) => switch (s.profile) {
            final p? when p.emailUnconfirmed && p.phone != null => channel.normalized(p.email!),
            _ => null,
          },
        ),
      ),
    };
    // Read once: the title and the filled-in address stay as they were when
    // the screen opened, also after the profile learned of the change.
    final profile = ref.read(profileProvider).profile;
    final l = context.l10n;
    final (title, subtitle, code) = switch (channel) {
      ContactChannel.phone => (
        profile?.phone == null ? l.profileLinkPhone : l.codeChangeNumber,
        l.phoneSmsCode,
        AtlasRoutes.profilePhoneCode,
      ),
      ContactChannel.email => (
        confirming
            ? l.profileConfirmEmail
            : profile?.email == null
            ? l.profileLinkEmail
            : l.codeChangeEmail,
        l.emailCodeLine,
        AtlasRoutes.profileEmailCode,
      ),
    };
    return ContactEntryView(
      flow: contactLinkFlowProvider(channel),
      title: title,
      subtitle: subtitle,
      initial: confirming ? profile?.email : null,
      notice: takesPhone == null
          ? null
          : AuthNotice(
              key: const Key('email.takesPhone'),
              message: l.emailConfirmTakesPhone,
              tone: AuthNoticeTone.info,
            ),
      noticeWhen: takesPhone == null ? null : (typed) => typed == takesPhone,
      onBack: () => context.canPop() ? context.pop() : context.go(AtlasRoutes.profileSignInMethods),
      onCodeStep: () => context.push(code),
    );
  }
}

/// Step two: the code (`design/m8-sms-code-error.jpg`), confirmed with
/// "Tasdiqlash".
class ContactLinkCodeScreen extends ConsumerWidget {
  const ContactLinkCodeScreen({super.key, required this.channel});

  final ContactChannel channel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    _leaveWhenEnded(context, ref, channel);
    return CodeEntryView(
      flow: contactLinkFlowProvider(channel),
      submitLabel: context.l10n.phoneLinkConfirm,
      // Back to the number or the address, still typed on the step underneath.
      onChangeContact: () => context.canPop()
          ? context.pop()
          : context.go(switch (channel) {
              ContactChannel.phone => AtlasRoutes.profilePhone,
              ContactChannel.email => AtlasRoutes.profileEmail,
            }),
    );
  }
}
