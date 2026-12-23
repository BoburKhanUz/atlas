import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/phone/code_entry_view.dart';
import '../../../core/phone/leave_when_switched_off.dart';
import '../../../core/phone/phone_code_flow.dart';
import '../providers.dart';

/// The phone sign-in's code step (the owner's mockup
/// `design/m8-sms-code-error.jpg`). The right code needs no navigation here:
/// the router leaves the sign-in pages once the session is authenticated,
/// and a new account without consent goes to the consent screen.
class PhoneCodeScreen extends ConsumerWidget {
  const PhoneCodeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    leaveWhenSmsSwitchedOff(context, ref, message: PhoneCodeFlow.switchedOffMessage, to: AtlasRoutes.login);
    return CodeEntryView(
      flow: phoneSignInFlowProvider,
      submitLabel: context.l10n.authSignIn,
      // Back to the phone screen below, where the number is still typed.
      onChangeNumber: () => context.canPop() ? context.pop() : context.go(AtlasRoutes.phoneSignIn),
    );
  }
}
