import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/phone/leave_when_switched_off.dart';
import '../../../core/phone/phone_code_flow.dart';
import '../../../core/phone/phone_entry_view.dart';
import '../../../core/widgets/atlas_brand.dart';
import '../../../core/widgets/form_scaffold.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../providers.dart';
import 'phone_sign_in_art.dart';
import 'sign_in_options.dart';
import 'signed_out_notice.dart';

/// The phone sign-in's first step (the owner's mockup
/// `design/m8-phone-sign-in.jpg`): the Lookly logo, the phone picture, the
/// number after a fixed `+998`, "Kod olish",
/// then "yoki", the e-mail sign-in and the legal line. While SMS sign-in is
/// on it is the first screen (R3), so it has no back button, and it says why
/// the user is signed out as the e-mail sign-in does.
class PhoneSignInScreen extends ConsumerWidget {
  const PhoneSignInScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    leaveWhenSmsSwitchedOff(context, ref, message: PhoneCodeFlow.switchedOffMessage, to: AtlasRoutes.login);
    final busy = ref.watch(phoneSignInFlowProvider.select((s) => s.busy));
    void toEmail() => context.go(AtlasRoutes.login);
    return PhoneEntryView(
      flow: phoneSignInFlowProvider,
      header: Center(child: AtlasLogo(size: AuthFormScaffold.logoSize(context))),
      // The picture's circle, as tall as the mockup's beside the title; smaller
      // on a short screen or with large text so the field starts on the first screen.
      leading: PhoneSignInArt(size: AuthFormScaffold.compact(context) ? 84 : 120),
      title: 'Telefon raqam bilan kirish',
      subtitle: 'Raqamingizga SMS kod yuboramiz.',
      notice: signedOutNotice(ref, supportKeyPrefix: 'phone.support'),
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
