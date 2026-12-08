import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/app_policy/providers.dart';
import '../../../core/design/tokens.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/network/user_messages.dart';
import '../../../core/session/account_maybe_deleted.dart';
import '../../../core/session/auth_state.dart';
import '../../../core/session/providers.dart';
import '../../../core/support/support_contacts.dart';
import '../../../core/widgets/form_scaffold.dart';
import '../../../core/widgets/lookly_mark.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../domain/auth_validators.dart';
import '../providers.dart';
import 'sign_in_options.dart';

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
    final reason = switch (state) {
      SessionExpired(:final reason) || Unauthenticated(:final reason) => reason,
      _ => SignedOutReason.none,
    };
    // After an account deletion that could not be confirmed, the session
    // ended: say honestly that the account may be gone.
    final maybeDeleted = ref.watch(accountMaybeDeletedProvider);
    final notice = maybeDeleted
        ? 'Hisobingiz o‘chirilgan bo‘lishi mumkin. Kira olmasangiz, u o‘chirilgan.'
        : UserMessages.forSignedOut(reason);
    // A blocked account is told how to reach support.
    const contacts = Padding(
      padding: EdgeInsets.only(top: AtlasSpacing.xxs),
      child: SupportContactLinks(keyPrefix: 'login.support'),
    );
    return AuthFormScaffold(
      leading: LooklyMark(size: AuthFormScaffold.compact(context) ? 56 : 88),
      title: 'Xush kelibsiz',
      subtitle: 'Hisobingizga kiring — garderobingiz va obrazlaringiz sizni kutmoqda.',
      notice: form.error != null
          ? AuthNotice(message: form.error!, footer: form.blocked ? contacts : null)
          : notice != null
          ? AuthNotice(
              message: notice,
              tone: AuthNoticeTone.info,
              footer: !maybeDeleted && reason == SignedOutReason.blocked ? contacts : null,
            )
          : null,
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
          decoration: authFieldDecoration(label: 'Email', glyph: LucideGlyph.mail),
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
        Align(
          alignment: Alignment.centerRight,
          child: AuthTextLink(
            key: const Key('login.forgot'),
            label: 'Parolni unutdingizmi?',
            onPressed: busy ? null : () => context.push(AtlasRoutes.forgotPassword),
          ),
        ),
        const SizedBox(height: AtlasSpacing.xs),
        LooklyPillButton(
          key: const Key('login.submit'),
          label: 'Kirish',
          expand: true,
          loading: busy,
          onPressed: _submit,
        ),
        if (phoneOn) ...[
          const SignInOrDivider(),
          LooklyPillButton(
            key: const Key('login.phone'),
            label: 'Telefon raqam bilan kirish',
            glyph: LucideGlyph.smartphone,
            filled: false,
            expand: true,
            onPressed: busy ? null : () => context.go(AtlasRoutes.phoneSignIn),
          ),
        ],
        const SizedBox(height: AtlasSpacing.sm),
        AuthSwitchLink(
          actionKey: const Key('login.toRegister'),
          question: 'Hisobingiz yo‘qmi?',
          action: 'Ro‘yxatdan o‘ting',
          onPressed: busy ? null : () => context.go(AtlasRoutes.register),
        ),
      ],
    );
  }
}
