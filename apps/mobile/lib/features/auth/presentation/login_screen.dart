import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/design/tokens.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/network/user_messages.dart';
import '../../../core/session/auth_state.dart';
import '../../../core/session/providers.dart';
import '../../../core/widgets/form_scaffold.dart';
import '../../../core/widgets/lookly_mark.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../profile/providers.dart' show accountMaybeDeletedProvider;
import 'auth_messages.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() => _error = null);
    TextInput.finishAutofillContext();
    try {
      await ref.read(sessionControllerProvider).login(email: _email.text.trim(), password: _password.text);
      // The router leaves this screen when the state becomes Authenticated.
    } on StateError {
      // A sign-in is already running.
    } catch (error, stack) {
      final f = failureOf(error, stack);
      if (mounted) setState(() => _error = authFailureMessage(f));
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(authStateProvider);
    final busy = state is Authenticating;
    final reason = switch (state) {
      SessionExpired(:final reason) || Unauthenticated(:final reason) => reason,
      _ => SignedOutReason.none,
    };
    // After an account deletion that could not be confirmed, the session
    // ended: say honestly that the account may be gone.
    final notice = ref.watch(accountMaybeDeletedProvider)
        ? 'Hisobingiz o‘chirilgan bo‘lishi mumkin. Kira olmasangiz, u o‘chirilgan.'
        : UserMessages.forSignedOut(reason);
    return AuthFormScaffold(
      leading: LooklyMark(size: AuthFormScaffold.compact(context) ? 56 : 88),
      title: 'Xush kelibsiz',
      subtitle: 'Hisobingizga kiring — garderobingiz va obrazlaringiz sizni kutmoqda.',
      notice: _error != null
          ? AuthNotice(message: _error!)
          : notice != null
          ? AuthNotice(message: notice, tone: AuthNoticeTone.info)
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
