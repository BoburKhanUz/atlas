import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/support/support_contacts.dart';
import '../../../core/widgets/auth_illustration.dart';
import '../../../core/widgets/form_scaffold.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../providers.dart';
import 'demo_sign_in_link.dart';
import 'sign_in_closed_controller.dart' show SignInClosedState;
import 'signed_out_notice.dart';

/// Shown to a signed-out user while no way to sign in is known
/// (`SignInClosedController` says when), in place of a form that could not
/// send a code: connecting, not connected (with why), or closed for now with
/// the support contacts. "Qayta urinish" asks the server again, and so does
/// coming back to the app; the router goes on by itself once there is a way.
class SignInClosedScreen extends ConsumerStatefulWidget {
  const SignInClosedScreen({super.key});

  @override
  ConsumerState<SignInClosedScreen> createState() => _SignInClosedScreenState();
}

class _SignInClosedScreenState extends ConsumerState<SignInClosedScreen> {
  late final AppLifecycleListener _lifecycle;

  void _ask() => ref.read(signInClosedControllerProvider.notifier).ask();

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _ask);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(signInClosedControllerProvider);
    final l = context.l10n;
    final (title, body) = switch (s) {
      SignInClosedState(:final failure?) => (l.signInNotConnected, failure.userMessage),
      SignInClosedState(answered: true) => (l.signInClosedTitle, l.signInClosedBody),
      _ => (l.signInConnecting, null),
    };
    return AuthFormScaffold(
      message: true,
      header: const AuthLogoHeader.logoOnly(logoKey: Key('signInClosed.logo')),
      leading: const AuthIllustration(LucideGlyph.lock, pictureKey: Key('signInClosed.illustration')),
      title: title,
      subtitle: body,
      notice: signedOutNotice(ref, supportKeyPrefix: 'signInClosed.blocked'),
      children: [
        LooklyPillButton(
          key: const Key('signInClosed.retry'),
          label: l.commonRetry,
          expand: true,
          loading: s.asking,
          onPressed: _ask,
        ),
        if (s.answered) ...[
          const SizedBox(height: AtlasSpacing.sm),
          const Center(child: SupportContactLinks(keyPrefix: 'signInClosed.support')),
        ],
        const DemoSignInLink(),
      ],
    );
  }
}
