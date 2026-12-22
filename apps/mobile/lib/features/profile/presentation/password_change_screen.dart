import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/password/new_password_rules.dart';
import '../../../core/password/password_rules.dart';
import '../../../core/widgets/form_scaffold.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../providers.dart';
import 'password_change_controller.dart';

/// Changing the password while signed in (B9; the owner's mockup
/// `design/m8-password-change.jpg`): the back chevron with "Parolni
/// o‘zgartirish", the present password, the new one with its two rules and
/// its repeat, "Parolni unutdingizmi?" (the reset by code with the
/// account's address) and "Saqlash". Then "Parol o‘zgartirildi" and back to
/// the profile; this phone stays signed in.
class PasswordChangeScreen extends ConsumerStatefulWidget {
  const PasswordChangeScreen({super.key});

  @override
  ConsumerState<PasswordChangeScreen> createState() => _PasswordChangeScreenState();
}

class _PasswordChangeScreenState extends ConsumerState<PasswordChangeScreen> {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _password = TextEditingController();
  final _repeat = TextEditingController();

  @override
  void dispose() {
    _current.dispose();
    _password.dispose();
    _repeat.dispose();
    super.dispose();
  }

  void _back() => context.canPop() ? context.pop() : context.go(AtlasRoutes.profile);

  Future<void> _submit() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    TextInput.finishAutofillContext();
    await ref
        .read(passwordChangeControllerProvider.notifier)
        .submit(currentPassword: _current.text, newPassword: _password.text);
  }

  static String? _required(String? v) => (v ?? '').isEmpty ? 'Hozirgi parolni kiriting' : null;

  @override
  Widget build(BuildContext context) {
    final controller = ref.read(passwordChangeControllerProvider.notifier);
    ref.listen(passwordChangeControllerProvider.select((s) => s.done), (_, done) {
      if (!done) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(key: Key('passwordChange.done'), content: Text('Parol o‘zgartirildi')));
      _back();
    });
    final PasswordChangeState(:busy, :error, :currentPasswordError, :newPasswordError, :done) = ref.watch(
      passwordChangeControllerProvider,
    );
    final locked = busy || done;
    return PopScope(
      canPop: !busy,
      child: AuthFormScaffold(
        header: AuthTitleHeader(
          title: 'Parolni o‘zgartirish',
          titleKey: const Key('passwordChange.title'),
          onBack: busy ? null : _back,
        ),
        notice: error == null ? null : AuthNotice(key: const Key('passwordChange.error'), message: error),
        formKey: _form,
        fieldsOnCard: false,
        fields: [
          AuthLabelledField(
            label: 'Hozirgi parol',
            child: PasswordFormField(
              key: const Key('passwordChange.current'),
              controller: _current,
              enabled: !locked,
              onPage: true,
              autofillHints: const [AutofillHints.password],
              textInputAction: TextInputAction.next,
              validator: _required,
              errorText: currentPasswordError,
              onChanged: (_) => controller.currentPasswordEdited(),
            ),
          ),
          AuthLabelledField(
            label: 'Yangi parol',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PasswordFormField(
                  key: const Key('passwordChange.new'),
                  controller: _password,
                  enabled: !locked,
                  onPage: true,
                  autofillHints: const [AutofillHints.newPassword],
                  textInputAction: TextInputAction.next,
                  validator: NewPasswordRules.validate,
                  errorText: newPasswordError,
                  onChanged: (_) => controller.newPasswordEdited(),
                ),
                PasswordRules(controller: _password),
              ],
            ),
          ),
          AuthLabelledField(
            label: 'Yangi parolni takrorlang',
            child: PasswordFormField(
              key: const Key('passwordChange.repeat'),
              controller: _repeat,
              enabled: !locked,
              onPage: true,
              autofillHints: const [AutofillHints.newPassword],
              validator: (v) => NewPasswordRules.repeated(v, _password.text),
              onFieldSubmitted: (_) => _submit(),
            ),
          ),
        ],
        children: [
          const SizedBox(height: AtlasSpacing.lg),
          Center(
            child: AuthTextLink(
              key: const Key('passwordChange.forgot'),
              label: 'Parolni unutdingizmi?',
              onPressed: locked ? null : () => context.push(AtlasRoutes.profilePasswordReset),
            ),
          ),
          const SizedBox(height: AtlasSpacing.md),
          LooklyPillButton(
            key: const Key('passwordChange.submit'),
            label: 'Saqlash',
            large: true,
            expand: true,
            loading: busy,
            onPressed: done ? null : _submit,
          ),
        ],
      ),
    );
  }
}
