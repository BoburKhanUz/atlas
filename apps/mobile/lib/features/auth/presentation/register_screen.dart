import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/design/tokens.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/session/auth_state.dart';
import '../../../core/session/providers.dart';
import '../../../core/widgets/form_scaffold.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../legal/data/legal_repository.dart' show LegalBundle;
import '../../legal/presentation/consent_checkbox_field.dart';
import '../../legal/providers.dart';
import '../domain/birth_date_rules.dart';
import 'auth_messages.dart';
import 'birth_date_field.dart';
import 'password_rules.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _consent = GlobalKey<FormFieldState<bool>>();
  DateTime? _birthDate;
  final _birthDateKey = GlobalKey();
  bool _loadingLegal = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    final birthDate = _birthDate;
    // Under 13: the field says so; nothing is sent.
    if (birthDate != null && !oldEnough(birthDate, tashkentToday(ref.read(birthDateClockProvider)()))) {
      final field = _birthDateKey.currentContext;
      if (field != null) await Scrollable.ensureVisible(field, duration: AtlasMotion.of(context, AtlasMotion.normal));
      return;
    }
    setState(() => _error = null);
    TextInput.finishAutofillContext();
    final name = _name.text.trim();
    try {
      // The version of the documents behind the links is the one accepted.
      if (ref.read(legalDocumentsProvider).hasError) ref.invalidate(legalDocumentsProvider);
      setState(() => _loadingLegal = true);
      final LegalBundle legal;
      try {
        legal = await ref.read(legalDocumentsProvider.future);
      } finally {
        if (mounted) setState(() => _loadingLegal = false);
      }
      if (!mounted) return;
      await ref
          .read(sessionControllerProvider)
          .register(
            email: _email.text.trim(),
            password: _password.text,
            name: name.isEmpty ? null : name,
            acceptedLegalVersion: legal.version,
            birthDate: _birthDate,
          );
    } on StateError {
      // A sign-in is already running.
    } catch (error, stack) {
      final f = failureOf(error, stack);
      if (!mounted) return;
      if (f is ApiHttpFailure && f.fieldErrors.any((e) => e.path == 'acceptedLegalVersion')) {
        // The documents changed since they were loaded: load the new ones and ask again.
        ref.invalidate(legalDocumentsProvider);
        _consent.currentState?.didChange(false);
      }
      setState(() => _error = authFailureMessage(f));
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = ref.watch(authStateProvider) is Authenticating || _loadingLegal;
    // Loaded with the screen, so the links open at once and submit has the version.
    ref.watch(legalDocumentsProvider);
    return AuthFormScaffold(
      onBack: busy ? null : () => context.canPop() ? context.pop() : context.go(AtlasRoutes.login),
      title: 'Hisob yaratish',
      subtitle: 'Bir daqiqada tayyor: kiyimlaringizni qo‘shing va birinchi obrazni oling.',
      notice: _error == null ? null : AuthNotice(message: _error!),
      formKey: _form,
      fields: [
        TextFormField(
          key: const Key('register.name'),
          controller: _name,
          enabled: !busy,
          autofillHints: const [AutofillHints.name],
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          decoration: authFieldDecoration(label: 'Ism (ixtiyoriy)', glyph: LucideGlyph.userRound),
          validator: AuthValidators.name,
        ),
        TextFormField(
          key: const Key('register.email'),
          controller: _email,
          enabled: !busy,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          autocorrect: false,
          textInputAction: TextInputAction.next,
          decoration: authFieldDecoration(label: 'Email', glyph: LucideGlyph.mail),
          validator: AuthValidators.email,
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PasswordFormField(
              key: const Key('register.password'),
              controller: _password,
              enabled: !busy,
              autofillHints: const [AutofillHints.newPassword],
              validator: AuthValidators.newPassword,
            ),
            PasswordRules(controller: _password),
          ],
        ),
        BirthDateField(key: _birthDateKey, enabled: !busy, onChanged: (v) => _birthDate = v),
      ],
      children: [
        const SizedBox(height: AtlasSpacing.sm),
        KeyedSubtree(
          key: const Key('register.consent'),
          child: ConsentCheckboxField(
            key: _consent,
            label: consentSentence,
            title: LegalConsentLabel(onOpen: (kind) => context.push(AtlasRoutes.legal(kind))),
            requiredMessage: 'Ro‘yxatdan o‘tish uchun Foydalanish shartlari va Maxfiylik siyosatiga rozilik bering.',
            enabled: !busy,
          ),
        ),
        const SizedBox(height: AtlasSpacing.md),
        LooklyPillButton(
          key: const Key('register.submit'),
          label: 'Ro‘yxatdan o‘tish',
          expand: true,
          loading: busy,
          onPressed: _submit,
        ),
        const SizedBox(height: AtlasSpacing.sm),
        AuthSwitchLink(
          actionKey: const Key('register.toLogin'),
          question: 'Hisobingiz bormi?',
          action: 'Kirish',
          onPressed: busy ? null : () => context.go(AtlasRoutes.login),
        ),
      ],
    );
  }
}
