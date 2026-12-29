import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/app_policy/app_policy.dart';
import '../../../core/app_policy/providers.dart';
import '../../../core/contact_code/contact_channel.dart';
import '../../../core/contact_code/leave_when_switched_off.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/auth_illustration.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../providers.dart';
import 'sign_in_page.dart';
import 'signed_out_notice.dart';
import 'telegram_start.dart';

/// Telegram sign-in was switched off while the user is on one of its
/// screens: on to the first screen of what is left.
void leaveWhenTelegramSwitchedOff(BuildContext context, WidgetRef ref) => leaveWhenSwitchedOff(
  context,
  ref,
  AppFeature.telegramSignIn,
  message: context.l10n.telegramSwitchedOff,
  leave: () => context.go(firstSignInRoute(ref.read(featureSwitchesProvider))),
);

/// The first sign-in screen while the Lookly Telegram bot is the only way in
/// (no SMS and no e-mail): the sign-in's page with one button. A way that
/// comes back while it is open is offered under "yoki".
class TelegramSignInScreen extends ConsumerWidget {
  const TelegramSignInScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    leaveWhenTelegramSwitchedOff(context, ref);
    final features = ref.watch(featureSwitchesProvider);
    final starting = ref.watch(telegramSignInProvider.select((s) => s.starting));
    final l = context.l10n;
    return PopScope(
      canPop: !starting,
      child: SignInPage(
        keys: 'telegram',
        picture: const AuthIllustration.glyph(LucideGlyph.send, pictureKey: Key('telegram.illustration')),
        title: l.signInTitle,
        line: l.telegramSignInLine,
        busy: starting,
        body: [
          ?signedOutNotice(ref, supportKeyPrefix: 'telegram.support'),
          const TelegramStart(outlined: false),
        ],
        others: [
          if (features.smsSignIn)
            signInOtherWay(context, key: const Key('telegram.toPhone'), to: ContactChannel.phone, enabled: !starting),
          if (features.emailSignIn)
            signInOtherWay(context, key: const Key('telegram.toEmail'), to: ContactChannel.email, enabled: !starting),
        ],
      ),
    );
  }
}
