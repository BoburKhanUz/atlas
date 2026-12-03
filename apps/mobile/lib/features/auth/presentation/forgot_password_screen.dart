import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/design/tokens.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/widgets/form_scaffold.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../providers.dart';
import 'auth_messages.dart';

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
  bool _busy = false;
  bool _sent = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(passwordResetRepositoryProvider).requestLink(_email.text.trim());
      if (mounted) setState(() => _sent = true);
    } catch (error, stack) {
      final f = failureOf(error, stack);
      if (mounted) setState(() => _error = authFailureMessage(f));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _back() => context.canPop() ? context.pop() : context.go(AtlasRoutes.login);

  @override
  Widget build(BuildContext context) {
    return AuthFormScaffold(
      onBack: _busy ? null : _back,
      leading: const AuthIconTile(LucideGlyph.keyRound),
      title: 'Parolni tiklash',
      subtitle: _sent
          ? 'Pochtangizni tekshiring.'
          : 'Email manzilingizni kiriting: unga yangi parol o‘rnatish havolasini yuboramiz.',
      notice: _sent
          ? const AuthNotice(
              key: Key('forgot.sent'),
              tone: AuthNoticeTone.success,
              message:
                  'Agar bu email ro‘yxatdan o‘tgan bo‘lsa, unga havola yuborildi. Havolani oching va 60 daqiqa ichida '
                  'yangi parol o‘rnating, so‘ng shu ilovada yangi parol bilan kiring. Xat kelmasa, «Spam» papkasini tekshiring.',
            )
          : _error == null
          ? null
          : AuthNotice(message: _error!),
      formKey: _sent ? null : _form,
      fields: [
        if (!_sent)
          TextFormField(
            key: const Key('forgot.email'),
            controller: _email,
            enabled: !_busy,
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
        if (!_sent) ...[
          const SizedBox(height: AtlasSpacing.md),
          LooklyPillButton(
            key: const Key('forgot.submit'),
            label: 'Havola yuborish',
            expand: true,
            loading: _busy,
            onPressed: _submit,
          ),
        ],
        const SizedBox(height: AtlasSpacing.sm),
        Center(
          child: AuthTextLink(
            key: const Key('forgot.toLogin'),
            label: 'Kirishga qaytish',
            onPressed: _busy ? null : _back,
          ),
        ),
      ],
    );
  }
}
