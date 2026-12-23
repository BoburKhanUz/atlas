import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/format/breakable.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/password/new_password_rules.dart';
import '../../../core/widgets/auth_illustration.dart';
import '../../../core/widgets/form_scaffold.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../providers.dart';
import 'email_code_entry.dart';

/// The password reset's second step (B9; the owner's mockup
/// `design/m8-password-reset-code.jpg`): the back chevron with "Parolni
/// tiklash", the envelope, the address in bold, six boxes, the resend
/// countdown, the new password and its repeat, "Parolni saqlash". Then the
/// e-mail sign-in, which says the password changed, also while the phone
/// sign-in is the first screen; from the profile ([signedIn] true) the
/// session has ended with the reset as well.
class PasswordResetCodeScreen extends ConsumerStatefulWidget {
  const PasswordResetCodeScreen({super.key, this.signedIn = false});

  final bool signedIn;

  @override
  ConsumerState<PasswordResetCodeScreen> createState() => _PasswordResetCodeScreenState();
}

class _PasswordResetCodeScreenState extends ConsumerState<PasswordResetCodeScreen> {
  final _form = GlobalKey<FormState>();
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _repeat = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    _password.dispose();
    _repeat.dispose();
    super.dispose();
  }

  void _back() {
    ref.read(forgotPasswordControllerProvider.notifier).leaveCode();
    context.canPop()
        ? context.pop()
        : context.go(widget.signedIn ? AtlasRoutes.profilePasswordReset : AtlasRoutes.forgotPassword);
  }

  Future<void> _submit() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    TextInput.finishAutofillContext();
    await ref.read(forgotPasswordControllerProvider.notifier).reset(code: _code.text, password: _password.text);
  }

  @override
  Widget build(BuildContext context) {
    final controller = ref.read(forgotPasswordControllerProvider.notifier);
    ref.listen(forgotPasswordControllerProvider.select((s) => s.code?.codeResets), (_, _) => _code.clear());
    ref.listen(forgotPasswordControllerProvider.select((s) => s.done), (_, done) {
      // The e-mail sign-in, which says the password changed. Signed in, the
      // session ended with the reset and the router has usually moved there
      // already.
      if (done) context.go(AtlasRoutes.login);
    });
    final state = ref.watch(forgotPasswordControllerProvider);
    final step = state.code;
    if (step == null) {
      // Opened without a code asked for (a restored route): the address first.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _back();
      });
      return const SizedBox.shrink();
    }
    final busy = step.busy || state.done;
    final message = step.codeRejected ? null : step.error;
    return PopScope(
      canPop: !busy,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) controller.leaveCode();
      },
      child: AuthFormScaffold(
        header: AuthTitleHeader(
          title: context.l10n.forgotTitle,
          titleKey: const Key('resetCode.title'),
          onBack: busy ? null : _back,
        ),
        leading: const AuthIllustration(AuthIllustration.resetEnvelope, pictureKey: Key('resetCode.illustration')),
        subtitleKey: const Key('resetCode.sentTo'),
        subtitleSpan: TextSpan(
          // The words around the address, the address itself in bold.
          children: spansAround(
            context.l10n.resetCodeSent,
            TextSpan(
              text: breakableEmail(step.email),
              semanticsLabel: step.email,
              style: TextStyle(fontWeight: FontWeight.w700, color: context.palette.ink),
            ),
          ),
        ),
        notice: message == null ? null : AuthNotice(key: const Key('resetCode.error'), message: message),
        formKey: _form,
        fieldsOnCard: false,
        children: [
          EmailCodeEntry(
            step: step,
            controller: _code,
            enabled: !busy,
            onEdited: controller.codeEdited,
            onResend: controller.resend,
          ),
          const SizedBox(height: AtlasSpacing.md),
          AuthLabelledField(
            label: context.l10n.passwordNew,
            child: PasswordFormField(
              key: const Key('resetCode.password'),
              controller: _password,
              enabled: !busy,
              onPage: true,
              autofillHints: const [AutofillHints.newPassword],
              textInputAction: TextInputAction.next,
              validator: NewPasswordRules.validate,
              errorText: state.passwordError,
              onChanged: (_) => controller.passwordEdited(),
            ),
          ),
          const SizedBox(height: AtlasSpacing.md),
          AuthLabelledField(
            label: context.l10n.passwordRepeat,
            child: PasswordFormField(
              key: const Key('resetCode.repeat'),
              controller: _repeat,
              enabled: !busy,
              onPage: true,
              autofillHints: const [AutofillHints.newPassword],
              validator: (v) => NewPasswordRules.repeated(v, _password.text),
              onFieldSubmitted: (_) => _submit(),
            ),
          ),
          const SizedBox(height: AtlasSpacing.lg),
          LooklyPillButton(
            key: const Key('resetCode.submit'),
            label: context.l10n.resetSave,
            large: true,
            expand: true,
            loading: busy,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}
