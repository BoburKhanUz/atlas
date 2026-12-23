import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/app_policy/providers.dart';
import '../../../core/design/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/legal/consent_checkbox_field.dart';
import '../../../core/legal/providers.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/password/password_rules.dart';
import '../../../core/profile/birth_date_field.dart';
import '../../../core/session/auth_state.dart';
import '../../../core/session/providers.dart';
import '../../../core/widgets/form_scaffold.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../domain/auth_validators.dart';
import '../providers.dart';
import 'register_controller.dart';
import 'sign_in_options.dart';

/// Registration (the owner's mockup `design/m8-register-short.jpg`): the
/// logo row and the clothes rack, the e-mail, the password with its rules
/// and the optional birth date each under its name, one consent box,
/// "Davom etish"; with the SMS sign-in on, "yoki" and the phone option
/// (the phone sign-in also creates new accounts). With the owner's e-mail
/// code on (B9), "Davom etish" e-mails a code and the code screen opens
/// above this one, which keeps everything typed.
class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _consent = GlobalKey<FormFieldState<bool>>();
  DateTime? _birthDate;
  final _birthDateKey = GlobalKey();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    final outcome = await ref
        .read(registerControllerProvider.notifier)
        .submit(
          email: _email.text,
          password: _password.text,
          birthDate: _birthDate,
          onGoingAhead: TextInput.finishAutofillContext,
        );
    if (!mounted) return;
    if (outcome == RegisterSubmit.codeSent) {
      await context.push(AtlasRoutes.registerCode);
      return;
    }
    // Sent or not, there is nothing more to do here: the router leaves on
    // success, and a failure is in the notifier's state.
    if (outcome != RegisterSubmit.tooYoung) return;
    // Under 13: the field says why; the page goes to it.
    final field = _birthDateKey.currentContext;
    if (field == null || !field.mounted) return;
    await Scrollable.ensureVisible(field, duration: AtlasMotion.of(context, AtlasMotion.normal));
  }

  @override
  Widget build(BuildContext context) {
    final form = ref.watch(registerControllerProvider);
    final busy = ref.watch(authStateProvider) is Authenticating || form.loadingLegal || form.requestingCode;
    // The documents changed after the box was ticked: they are accepted again.
    ref.listen(
      registerControllerProvider.select((s) => s.consentResets),
      (_, _) => _consent.currentState?.didChange(false),
    );
    // Loaded with the screen, so the links open at once and submit has the version.
    ref.watch(legalDocumentsProvider);
    final phoneOn = ref.watch(featureSwitchesProvider.select((f) => f.smsSignIn));
    final compact = AuthFormScaffold.compact(context);
    return AuthFormScaffold(
      header: AuthLogoHeader(
        logoKey: const Key('register.logo'),
        onBack: busy ? null : () => context.canPop() ? context.pop() : context.go(AtlasRoutes.login),
      ),
      // Smaller on a short phone or at large text, so the form starts
      // higher up.
      leading: Image.asset(
        'assets/illustrations/register_rack.webp',
        key: const Key('register.illustration'),
        width: compact ? 180 : 254,
        excludeFromSemantics: true,
        filterQuality: FilterQuality.medium,
      ),
      title: context.l10n.registerTitle,
      subtitle: context.l10n.registerSubtitle,
      notice: form.error == null ? null : AuthNotice(message: form.error!),
      formKey: _form,
      fieldsOnCard: false,
      fields: [
        AuthLabelledField(
          label: context.l10n.authEmail,
          child: TextFormField(
            key: const Key('register.email'),
            controller: _email,
            enabled: !busy,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            autocorrect: false,
            textInputAction: TextInputAction.next,
            decoration: authFieldDecoration(glyph: LucideGlyph.mail),
            validator: AuthValidators.email,
          ),
        ),
        AuthLabelledField(
          label: context.l10n.authPassword,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PasswordFormField(
                key: const Key('register.password'),
                controller: _password,
                enabled: !busy,
                onPage: true,
                autofillHints: const [AutofillHints.newPassword],
                validator: AuthValidators.newPassword,
              ),
              PasswordRules(controller: _password),
            ],
          ),
        ),
        BirthDateField(
          key: _birthDateKey,
          keyPrefix: 'register',
          value: _birthDate,
          enabled: !busy,
          onChanged: (v) => setState(() => _birthDate = v),
        ),
      ],
      children: [
        const SizedBox(height: AtlasSpacing.sm),
        KeyedSubtree(
          key: const Key('register.consent'),
          child: ConsentCheckboxField(
            key: _consent,
            label: consentSentence,
            title: LegalConsentLabel(onOpen: (kind) => context.push(AtlasRoutes.legal(kind))),
            requiredMessage: context.l10n.registerConsentRequired,
            enabled: !busy,
          ),
        ),
        const SizedBox(height: AtlasSpacing.md),
        LooklyPillButton(
          key: const Key('register.submit'),
          label: context.l10n.commonContinue,
          large: true,
          expand: true,
          loading: busy,
          onPressed: _submit,
        ),
        if (phoneOn) ...[
          const SignInOrDivider(),
          LooklyPillButton(
            key: const Key('register.phone'),
            label: context.l10n.authWithPhone,
            glyph: LucideGlyph.smartphone,
            filled: false,
            large: true,
            expand: true,
            onPressed: busy ? null : () => context.go(AtlasRoutes.phoneSignIn),
          ),
        ],
        const SizedBox(height: AtlasSpacing.sm),
        AuthSwitchLink(
          actionKey: const Key('register.toLogin'),
          question: context.l10n.registerHaveAccount,
          action: context.l10n.authSignIn,
          onPressed: busy ? null : () => context.go(AtlasRoutes.login),
        ),
      ],
    );
  }
}
