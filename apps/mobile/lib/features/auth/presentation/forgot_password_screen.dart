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

/// The password reset's first step (B9): the address a six-digit code goes
/// to. The answer never says whether the account exists; the code and the
/// new password are typed on [codeRoute], above this screen.
///
/// From the sign-in ([signedIn] false) the user types the address. From the
/// password change in the profile ([signedIn] true) it is the account's own,
/// filled in and not editable: the reset then signs this phone out too, as
/// it does every other session of the account.
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({
    super.key,
    this.codeRoute = AtlasRoutes.forgotPasswordCode,
    this.signedIn = false,
    this.accountEmail,
  });

  final String codeRoute;
  final bool signedIn;

  /// Signed in: the account's address, as the profile has it.
  final String? accountEmail;

  @override
  ConsumerState<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _form = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.signedIn ? widget.accountEmail ?? '' : '');

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    final open = await ref
        .read(forgotPasswordControllerProvider.notifier)
        .requestCode(_email.text, ownAccount: widget.signedIn);
    if (open && mounted) await context.push(widget.codeRoute);
  }

  void _back() => context.canPop() ? context.pop() : context.go(AtlasRoutes.login);

  @override
  Widget build(BuildContext context) {
    if (widget.signedIn && widget.accountEmail == null) {
      // No address to reset (the profile is not loaded; the row that leads
      // here needs one): back to where the user came from.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.canPop() ? context.pop() : context.go(AtlasRoutes.profile);
      });
      return const SizedBox.shrink();
    }
    final ForgotPasswordState(:busy, :error) = ref.watch(forgotPasswordControllerProvider);
    return AuthFormScaffold(
      // Registration's look: the chevron and the Lookly logo, and the
      // envelope of `design/m8-password-reset-code.jpg` (the owner's choice, 2026-12-22).
      header: AuthLogoHeader(logoKey: const Key('forgot.logo'), onBack: busy ? null : _back),
      leading: const AuthIllustration(AuthIllustration.resetEnvelope, pictureKey: Key('forgot.illustration')),
      title: 'Parolni tiklash',
      subtitle: widget.signedIn
          ? 'Hisobingiz manziliga 6 xonali kod yuboramiz: u bilan yangi parol o‘rnatasiz.'
          : 'Email manzilingizni kiriting: unga 6 xonali kod yuboramiz, u bilan yangi parol o‘rnatasiz.',
      notice: error == null ? null : AuthNotice(key: const Key('forgot.error'), message: error),
      formKey: _form,
      fields: [
        TextFormField(
          key: const Key('forgot.email'),
          controller: _email,
          enabled: !busy,
          readOnly: widget.signedIn,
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
        const SizedBox(height: AtlasSpacing.md),
        LooklyPillButton(
          key: const Key('forgot.submit'),
          label: 'Kod yuborish',
          large: true,
          expand: true,
          loading: busy,
          onPressed: _submit,
        ),
        if (!widget.signedIn) ...[
          const SizedBox(height: AtlasSpacing.sm),
          Center(
            child: AuthTextLink(
              key: const Key('forgot.toLogin'),
              label: 'Kirishga qaytish',
              onPressed: busy ? null : _back,
            ),
          ),
        ],
      ],
    );
  }
}
