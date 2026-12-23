import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/format/breakable.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/session/auth_state.dart';
import '../../../core/session/providers.dart';
import '../../../core/widgets/auth_illustration.dart';
import '../../../core/widgets/form_scaffold.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../providers.dart';
import 'email_code_entry.dart';

/// Registration's code step while the owner's e-mail code is on (B9; the
/// owner's mockup `design/m8-email-code.jpg`): the back chevron and the
/// Lookly logo on one row, the envelope, "Emailingizni tasdiqlang", the
/// address in bold, six boxes, the resend countdown, "Tasdiqlash" and
/// "Emailni o‘zgartirish", which goes back to the form below with
/// everything still typed. The right code needs no navigation here: the
/// router leaves the sign-in pages once the session is authenticated.
class RegisterCodeScreen extends ConsumerStatefulWidget {
  const RegisterCodeScreen({super.key});

  @override
  ConsumerState<RegisterCodeScreen> createState() => _RegisterCodeScreenState();
}

class _RegisterCodeScreenState extends ConsumerState<RegisterCodeScreen> {
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _back() {
    ref.read(registerControllerProvider.notifier).changeEmail();
    context.canPop() ? context.pop() : context.go(AtlasRoutes.register);
  }

  Future<void> _submit() => ref.read(registerControllerProvider.notifier).verify(_code.text);

  @override
  Widget build(BuildContext context) {
    final controller = ref.read(registerControllerProvider.notifier);
    ref.listen(registerControllerProvider.select((s) => s.code?.codeResets), (_, _) => _code.clear());
    // The registration was refused in a way the form must show (the
    // documents changed, the address is taken): back to it. After the
    // frame, once the screen is no longer busy and may be left.
    ref.listen(registerControllerProvider.select((s) => s.backToForm), (_, _) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && context.canPop()) context.pop();
      });
    });
    final step = ref.watch(registerControllerProvider.select((s) => s.code));
    final signingIn = ref.watch(authStateProvider) is Authenticating;
    if (step == null) {
      // Opened without a code asked for (a restored route): the form first.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.go(AtlasRoutes.register);
      });
      return const SizedBox.shrink();
    }
    final busy = step.busy || signingIn;
    final message = step.codeRejected ? null : step.error;
    // No leaving while a request runs: its answer belongs to this screen.
    return PopScope(
      canPop: !busy,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) controller.changeEmail();
      },
      child: AuthFormScaffold(
        header: AuthLogoHeader(logoKey: const Key('registerCode.logo'), onBack: busy ? null : _back),
        leading: const AuthIllustration(AuthIllustration.resetEnvelope, pictureKey: Key('registerCode.illustration')),
        title: context.l10n.registerCodeTitle,
        subtitleKey: const Key('registerCode.sentTo'),
        subtitleSpan: TextSpan(
          children: [
            TextSpan(text: '${context.l10n.registerCodeSentTo}\n'),
            TextSpan(
              text: breakableEmail(step.email),
              semanticsLabel: step.email,
              style: TextStyle(fontWeight: FontWeight.w700, color: context.palette.ink),
            ),
          ],
        ),
        notice: message == null ? null : AuthNotice(key: const Key('registerCode.error'), message: message),
        children: [
          EmailCodeEntry(
            step: step,
            controller: _code,
            enabled: !busy,
            onEdited: controller.codeEdited,
            onResend: controller.resend,
            onSubmitted: _submit,
          ),
          const SizedBox(height: AtlasSpacing.lg),
          LooklyPillButton(
            key: const Key('registerCode.submit'),
            label: context.l10n.phoneLinkConfirm,
            large: true,
            expand: true,
            loading: busy,
            onPressed: _submit,
          ),
          const SizedBox(height: AtlasSpacing.xs),
          Center(
            child: AuthTextLink(
              key: const Key('registerCode.changeEmail'),
              label: context.l10n.registerChangeEmail,
              onPressed: busy ? null : _back,
            ),
          ),
        ],
      ),
    );
  }
}
