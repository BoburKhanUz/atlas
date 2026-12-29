import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/contact_code/code_entry_view.dart';
import '../../../core/contact_code/contact_channel.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/navigation/routes.dart';
import '../providers.dart';
import 'sign_in_screen.dart' show leaveWhenSignInSwitchedOff;

/// The sign-in's code step (the owner's mockup
/// `design/m8-sms-code-error.jpg`), for an SMS or an e-mailed code. The right
/// code needs no navigation here: the router leaves the sign-in pages once
/// the session is authenticated, and a new account goes to the consent step.
class SignInCodeScreen extends ConsumerWidget {
  const SignInCodeScreen({super.key, required this.channel});

  final ContactChannel channel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    leaveWhenSignInSwitchedOff(context, ref, channel);
    return CodeEntryView(
      flow: signInFlowProvider(channel),
      submitLabel: context.l10n.authSignIn,
      // Back to the first step below, where the number or address is still typed.
      onChangeContact: () => context.canPop()
          ? context.pop()
          : context.go(switch (channel) {
              ContactChannel.phone => AtlasRoutes.phoneSignIn,
              ContactChannel.email => AtlasRoutes.emailSignIn,
            }),
    );
  }
}
