import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/app_policy/app_policy.dart';
import '../../../core/app_policy/providers.dart';
import '../../../core/contact_code/contact_channel.dart';
import '../../../core/contact_code/email_address_field.dart';
import '../../../core/contact_code/leave_when_switched_off.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/form_scaffold.dart';
import '../../../core/widgets/labelled_field.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../providers.dart';
import 'demo_sign_in.dart' show DemoSignInState;
import 'sign_in_page.dart';

/// The store reviewers' sign-in: the e-mail address and the password of a
/// demo account (docs/plan/RV-store-reviewers.md), in the code steps' layout.
/// Open only while the owner has it switched on.
class DemoSignInScreen extends ConsumerStatefulWidget {
  const DemoSignInScreen({super.key});

  @override
  ConsumerState<DemoSignInScreen> createState() => _DemoSignInScreenState();
}

class _DemoSignInScreenState extends ConsumerState<DemoSignInScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _passwordFocus = FocusNode();
  bool _shown = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  /// To the first sign-in screen. Not a pop: the router looks again at where
  /// the user is when a switch changes, and would bring this page back.
  void _toFirstStep() => context.go(firstSignInRoute(ref.read(featureSwitchesProvider)));

  void _back() => context.canPop() ? context.pop() : _toFirstStep();

  void _submit() {
    if (!(_form.currentState?.validate() ?? false)) return;
    ref.read(demoSignInProvider.notifier).signIn(email: _email.text, password: _password.text);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    leaveWhenSwitchedOff(context, ref, AppFeature.demoSignIn, message: l.demoSignInSwitchedOff, leave: _toFirstStep);
    final DemoSignInState(:busy, :error) = ref.watch(demoSignInProvider);
    // No leaving while the request runs: its answer belongs to this screen.
    return PopScope(
      canPop: !busy,
      child: AuthFormScaffold(
        work: true,
        header: AuthLogoHeader(onBack: busy ? null : _back),
        title: l.demoSignInTitle,
        subtitle: l.demoSignInLine,
        notice: error == null ? null : AuthNotice(key: const Key('demo.error'), message: error),
        formKey: _form,
        fields: [
          EmailAddressField(
            controller: _email,
            enabled: !busy,
            validator: (value) => ContactChannel.email.problemWith(value ?? ''),
            onSubmitted: _passwordFocus.requestFocus,
          ),
          _passwordField(context, busy),
        ],
        children: [
          const SizedBox(height: 20),
          LooklyPillButton(
            key: const Key('demo.submit'),
            label: l.demoSignInSubmit,
            expand: true,
            loading: busy,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }

  Widget _passwordField(BuildContext context, bool busy) {
    final l = context.l10n;
    final p = context.palette;
    return LabelledField(
      label: l.demoSignInPassword,
      child: TextFormField(
        key: const Key('demo.password'),
        controller: _password,
        focusNode: _passwordFocus,
        enabled: !busy,
        obscureText: !_shown,
        autocorrect: false,
        enableSuggestions: false,
        // As long as the server reads.
        inputFormatters: [LengthLimitingTextInputFormatter(200)],
        textInputAction: TextInputAction.done,
        onFieldSubmitted: (_) => _submit(),
        style: Theme.of(context).textTheme.titleMedium
            ?.copyWith(fontWeight: FontWeight.w700, fontSize: 17, color: busy ? p.textSecondary : p.textPrimary),
        decoration: LabelledField.decoration(context).copyWith(
          contentPadding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.md, vertical: 15),
          suffixIcon: IconButton(
            key: const Key('demo.showPassword'),
            tooltip: _shown ? l.demoSignInHidePassword : l.demoSignInShowPassword,
            onPressed: busy ? null : () => setState(() => _shown = !_shown),
            icon: LucideIcon(_shown ? LucideGlyph.eyeOff : LucideGlyph.eye, size: 22, color: p.textSecondary),
          ),
        ),
        validator: (value) => (value ?? '').isEmpty ? l.demoSignInPasswordMissing : null,
      ),
    );
  }
}
