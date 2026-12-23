import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/phone/code_entry_view.dart';
import '../../../core/phone/leave_when_switched_off.dart';
import '../../../core/phone/phone_code_flow.dart';
import '../../../core/phone/phone_entry_view.dart';
import '../providers.dart';
import 'phone_link_flow.dart' show phoneLinkOffMessage;

/// Told on the profile once the number is linked.
String get phoneLinkedMessage => AppStrings.current.phoneLinked;

/// Back on the profile, told so, once the number is linked. Both screens
/// listen; only the one on top acts (the phone step stays under the code
/// step).
void _returnWhenLinked(BuildContext context, WidgetRef ref) {
  ref.listen(phoneLinkFlowProvider.select((s) => s.step), (previous, step) {
    if (step != PhoneCodeStep.done || previous == PhoneCodeStep.done) return;
    if (!(ModalRoute.isCurrentOf(context) ?? true)) return;
    HapticFeedback.lightImpact();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(phoneLinkedMessage)));
    context.go(AtlasRoutes.profile);
  });
}

/// Both link screens: back on the profile once linked, or once the owner
/// switched SMS off meanwhile.
void _leaveWhenEnded(BuildContext context, WidgetRef ref) {
  _returnWhenLinked(context, ref);
  leaveWhenSmsSwitchedOff(context, ref, message: phoneLinkOffMessage, to: AtlasRoutes.profile);
}

/// Linking a number, step one (the layout of `design/m8-phone-sign-in.jpg`
/// without the sign-in's e-mail option and legal line).
class PhoneLinkScreen extends ConsumerWidget {
  const PhoneLinkScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    _leaveWhenEnded(context, ref);
    return PhoneEntryView(
      flow: phoneLinkFlowProvider,
      title: context.l10n.profileLinkPhone,
      subtitle: context.l10n.phoneSmsCode,
      onBack: () => context.canPop() ? context.pop() : context.go(AtlasRoutes.profile),
      onCodeStep: () => context.push(AtlasRoutes.profilePhoneCode),
    );
  }
}

/// Linking a number, step two: the code (`design/m8-sms-code-error.jpg`),
/// confirmed with "Tasdiqlash".
class PhoneLinkCodeScreen extends ConsumerWidget {
  const PhoneLinkCodeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    _leaveWhenEnded(context, ref);
    return CodeEntryView(
      flow: phoneLinkFlowProvider,
      submitLabel: context.l10n.phoneLinkConfirm,
      // Back to the number, still typed on the step underneath.
      onChangeNumber: () => context.canPop() ? context.pop() : context.go(AtlasRoutes.profilePhone),
    );
  }
}
