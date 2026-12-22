import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/widgets/auth_illustration.dart';
import '../../../core/widgets/form_scaffold.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../domain/auth_validators.dart';
import '../providers.dart';
import 'forgot_password_controller.dart';

/// Requests a password reset link by e-mail. The answer never says whether
/// the account exists; the link opens the web page that sets the new password.
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_form.currentState?.validate() ?? false)) return;
    ref.read(forgotPasswordControllerProvider.notifier).submit(_email.text);
  }

  void _back() => context.canPop() ? context.pop() : context.go(AtlasRoutes.login);

  @override
  Widget build(BuildContext context) {
    final ForgotPasswordState(:busy, :sent, :error) = ref.watch(forgotPasswordControllerProvider);
    return AuthFormScaffold(
      // Registration's look: the chevron and the Lookly logo, and the
      // envelope of `design/m8-password-reset-code.jpg` (the owner's choice, 2026-12-22).
      header: AuthLogoHeader(logoKey: const Key('forgot.logo'), onBack: busy ? null : _back),
      leading: const AuthIllustration(AuthIllustration.resetEnvelope, pictureKey: Key('forgot.illustration')),
      title: 'Parolni tiklash',
      subtitle: sent
          ? 'Pochtangizni tekshiring.'
          : 'Email manzilingizni kiriting: unga yangi parol o‘rnatish havolasini yuboramiz.',
      notice: sent
          ? const AuthNotice(
              key: Key('forgot.sent'),
              tone: AuthNoticeTone.success,
              message:
                  'Agar bu email ro‘yxatdan o‘tgan bo‘lsa, unga havola yuborildi. Havolani oching va 60 daqiqa ichida '
                  'yangi parol o‘rnating, so‘ng shu ilovada yangi parol bilan kiring. Xat kelmasa, «Spam» papkasini tekshiring.',
            )
          : error == null
          ? null
          : AuthNotice(message: error),
      formKey: sent ? null : _form,
      fields: [
        if (!sent)
          TextFormField(
            key: const Key('forgot.email'),
            controller: _email,
            enabled: !busy,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            autocorrect: false,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _submit(),
            decoration: authFieldDecoration(label: 'Email', glyph: LucideGlyph.mail),
            validator: AuthValidators.email,
          ),
      ],
      children: [
        if (!sent) ...[
          const SizedBox(height: AtlasSpacing.md),
          LooklyPillButton(
            key: const Key('forgot.submit'),
            label: 'Havola yuborish',
            large: true,
            expand: true,
            loading: busy,
            onPressed: _submit,
          ),
        ],
        const SizedBox(height: AtlasSpacing.sm),
        Center(
          child: AuthTextLink(
            key: const Key('forgot.toLogin'),
            label: 'Kirishga qaytish',
            onPressed: busy ? null : _back,
          ),
        ),
      ],
    );
  }
}
