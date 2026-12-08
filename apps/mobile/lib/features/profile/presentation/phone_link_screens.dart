import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/navigation/routes.dart';
import '../../../core/phone/code_entry_view.dart';
import '../../../core/phone/phone_code_flow.dart';
import '../../../core/phone/phone_entry_view.dart';
import '../providers.dart';

/// Told on the profile once the number is linked.
const phoneLinkedMessage = 'Telefon raqami bog‘landi.';

/// Told on the profile when the owner switched SMS off during the linking.
const phoneLinkOffMessage = 'Telefon raqamni bog‘lash hozir ishlamayapti.';

/// Back on the profile, told why, once the linking ended: the number was
/// linked, or the owner switched SMS off meanwhile. Both screens listen;
/// only the one on top acts (the phone step stays under the code step).
void _returnWhenEnded(BuildContext context, WidgetRef ref) {
  ref.listen(phoneLinkFlowProvider, (previous, next) {
    final linked = next.step == PhoneCodeStep.done && previous?.step != PhoneCodeStep.done;
    final off = next.switchedOff && previous?.switchedOff != true;
    if (!(linked || off) || !(ModalRoute.isCurrentOf(context) ?? true)) return;
    if (linked) HapticFeedback.lightImpact();
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(linked ? phoneLinkedMessage : phoneLinkOffMessage)));
    context.go(AtlasRoutes.profile);
  });
}

/// Linking a number, step one (the layout of `design/m8-phone-sign-in.jpg`
/// without the sign-in's e-mail option and legal line).
class PhoneLinkScreen extends ConsumerWidget {
  const PhoneLinkScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    _returnWhenEnded(context, ref);
    return PhoneEntryView(
      flow: phoneLinkFlowProvider,
      title: 'Telefon raqamni bog‘lash',
      subtitle: 'Raqamingizga SMS kod yuboramiz.',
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
    _returnWhenEnded(context, ref);
    return CodeEntryView(
      flow: phoneLinkFlowProvider,
      submitLabel: 'Tasdiqlash',
      // Back to the number, still typed on the step underneath.
      onChangeNumber: () => context.canPop() ? context.pop() : context.go(AtlasRoutes.profilePhone),
    );
  }
}
