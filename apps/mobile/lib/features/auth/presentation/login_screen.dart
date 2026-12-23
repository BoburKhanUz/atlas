import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/app_policy/providers.dart';
import '../../../core/design/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/session/auth_state.dart';
import '../../../core/session/providers.dart';
import '../../../core/widgets/form_scaffold.dart';
import '../../../core/widgets/lookly_mark.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../domain/auth_validators.dart';
import '../providers.dart';
import 'sign_in_options.dart';
import 'signed_out_notice.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    TextInput.finishAutofillContext();
    await ref.read(loginControllerProvider.notifier).submit(email: _email.text, password: _password.text);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(authStateProvider);
    final form = ref.watch(loginControllerProvider);
    final busy = state is Authenticating;
    // The phone sign-in is offered only while the owner's switch is on (M8).
    final phoneOn = ref.watch(featureSwitchesProvider.select((f) => f.smsSignIn));
    final phoneFirst = ref.watch(phoneSignInFirstProvider);
    final signedOut = signedOutNotice(ref, supportKeyPrefix: 'login.support');
    // While SMS sign-in is on the phone screen is the first one (R3): back
    // from here returns to it.
    void toPhone() => context.go(AtlasRoutes.phoneSignIn);
    return PopScope(
      canPop: !phoneFirst,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !busy) toPhone();
      },
      child: AuthFormScaffold(
        onBack: phoneFirst && !busy ? toPhone : null,
        // The mockup's name is narrower than the mark is wide: 132 pt under a
        // 112 pt mark on a 390 pt phone.
        leading: LooklyMark.signIn(
          size: AuthFormScaffold.markSize(context),
          nameSize: AuthFormScaffold.markSize(context) * 0.375,
        ),
        title: context.l10n.loginTitle,
        subtitle: context.l10n.loginSubtitle,
        notice: form.error != null
            ? AuthNotice(message: form.error!, footer: form.blocked ? supportContacts('login.support') : null)
            : signedOut,
        formKey: _form,
        fields: [
          TextFormField(
            key: const Key('login.email'),
            controller: _email,
            enabled: !busy,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            autocorrect: false,
            textInputAction: TextInputAction.next,
            decoration: authFieldDecoration(label: context.l10n.authEmail, glyph: LucideGlyph.mail),
            validator: AuthValidators.email,
          ),
          PasswordFormField(
            key: const Key('login.password'),
            controller: _password,
            enabled: !busy,
            autofillHints: const [AutofillHints.password],
            onFieldSubmitted: (_) => _submit(),
            validator: AuthValidators.loginPassword,
          ),
        ],
        children: [
          const SizedBox(height: AtlasSpacing.xxs / 2),
          Align(
            alignment: Alignment.centerRight,
            child: AuthTextLink(
              key: const Key('login.forgot'),
              label: context.l10n.authForgot,
              onPressed: busy ? null : () => context.push(AtlasRoutes.forgotPassword),
            ),
          ),
          const SizedBox(height: AtlasSpacing.xs + AtlasSpacing.sm),
          LooklyPillButton(
            key: const Key('login.submit'),
            label: context.l10n.authSignIn,
            large: true,
            expand: true,
            loading: busy,
            onPressed: _submit,
          ),
          if (phoneOn) ...[
            const SignInOrDivider(),
            LooklyPillButton(
              key: const Key('login.phone'),
              label: context.l10n.loginWithPhone,
              glyph: LucideGlyph.smartphone,
              filled: false,
              large: true,
              expand: true,
              onPressed: busy ? null : () => context.go(AtlasRoutes.phoneSignIn),
            ),
          ],
          const SizedBox(height: AtlasSpacing.md),
          AuthSwitchLink(
            actionKey: const Key('login.toRegister'),
            question: context.l10n.loginNoAccount,
            action: context.l10n.loginSignUp,
            onPressed: busy ? null : () => context.go(AtlasRoutes.register),
          ),
        ],
      ),
    );
  }
}
