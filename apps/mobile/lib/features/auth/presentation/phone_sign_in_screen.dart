import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/app_policy/providers.dart';
import '../../../core/design/tokens.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/phone/phone_code_flow.dart';
import '../../../core/phone/phone_entry_view.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../providers.dart';
import 'sign_in_options.dart';

/// The phone sign-in's first step (the owner's mockup
/// `design/m8-phone-sign-in.jpg`): the number, "Kod olish", then "yoki" and
/// the way back to the e-mail sign-in, and the legal line.
class PhoneSignInScreen extends ConsumerWidget {
  const PhoneSignInScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    leaveWhenSmsSignInSwitchedOff(context, ref);
    final busy = ref.watch(phoneSignInFlowProvider.select((s) => s.busy));
    void toEmail() => context.go(AtlasRoutes.login);
    return PhoneEntryView(
      flow: phoneSignInFlowProvider,
      title: 'Telefon raqam bilan kirish',
      subtitle: 'Raqamingizga SMS kod yuboramiz.',
      onBack: toEmail,
      onCodeStep: () => context.go(AtlasRoutes.phoneSignInCode),
      children: [
        const SignInOrDivider(),
        LooklyPillButton(
          key: const Key('phone.toEmail'),
          label: 'Email bilan kirish',
          glyph: LucideGlyph.mail,
          filled: false,
          expand: true,
          onPressed: busy ? null : toEmail,
        ),
        const SizedBox(height: AtlasSpacing.md),
        PhoneSignInLegalLine(key: const Key('phone.legal'), onOpen: (kind) => context.push(AtlasRoutes.legal(kind))),
      ],
    );
  }
}

/// The owner switched SMS sign-in off while the user is on one of its
/// screens (a FEATURE_DISABLED answer, or the version check): back to the
/// e-mail sign-in, told why (docs/plan/M8.md, story 14). Only the screen on
/// top acts, as the phone screen stays under the code screen.
void leaveWhenSmsSignInSwitchedOff(BuildContext context, WidgetRef ref) {
  ref.listen(featureSwitchesProvider.select((f) => f.smsSignIn), (wasOn, on) {
    if (on || wasOn != true || !context.mounted) return;
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text(PhoneCodeFlow.switchedOffMessage)));
    context.go(AtlasRoutes.login);
  });
}
