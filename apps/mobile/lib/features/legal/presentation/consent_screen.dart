import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/legal/consent_checkbox_field.dart';
import '../../../core/legal/providers.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/session/providers.dart';
import '../../../core/widgets/auth_illustration.dart';
import '../../../core/widgets/form_scaffold.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lucide_icon.dart';
import 'consent_controller.dart';

/// The privacy policy or the terms of use changed since the user accepted
/// them. Nothing else of the app works until they are accepted again
/// (POST /api/v1/legal/consent); the user may also sign out, or decline by
/// deleting the account.
class ConsentScreen extends ConsumerStatefulWidget {
  const ConsentScreen({super.key});

  @override
  ConsumerState<ConsentScreen> createState() => _ConsentScreenState();
}

class _ConsentScreenState extends ConsumerState<ConsentScreen> {
  final _form = GlobalKey<FormState>();
  final _consent = GlobalKey<FormFieldState<bool>>();
  Future<void> _accept() async {
    if (ref.read(consentControllerProvider).busy || !(_form.currentState?.validate() ?? false)) return;
    await ref.read(consentControllerProvider.notifier).accept();
  }

  @override
  Widget build(BuildContext context) {
    final consent = ref.watch(consentControllerProvider);
    final busy = consent.busy;
    final error = consent.error;
    // The texts changed again after the box was ticked: the new ones are accepted again.
    ref.listen(
      consentControllerProvider.select((s) => s.consentResets),
      (_, _) => _consent.currentState?.didChange(false),
    );
    // Loaded with the screen, so the links open at once and accepting has the version.
    ref.watch(legalDocumentsProvider);
    return AuthFormScaffold(
      // Registration's look with the logo alone (there is nothing to go back
      // to) and a document on the mockups' circle (the owner's choice, 2026-12-22).
      header: const AuthLogoHeader.logoOnly(logoKey: Key('consent.logo')),
      leading: const AuthIllustration.glyph(LucideGlyph.fileText, pictureKey: Key('consent.illustration')),
      title: 'Hujjatlar yangilandi',
      subtitle:
          'Maxfiylik siyosati va Foydalanish shartlari o‘zgardi. '
          'Ilovadan foydalanishni davom ettirish uchun ularni o‘qib chiqing va qabul qiling.',
      notice: error == null ? null : AuthNotice(key: const Key('consent.error'), message: error),
      children: [
        Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KeyedSubtree(
                key: const Key('consent.accepted'),
                child: ConsentCheckboxField(
                  key: _consent,
                  label: consentSentence,
                  title: LegalConsentLabel(onOpen: (kind) => context.push(AtlasRoutes.legal(kind))),
                  requiredMessage: 'Davom etish uchun Foydalanish shartlari va Maxfiylik siyosatiga rozilik bering.',
                  enabled: !busy,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AtlasSpacing.lg),
        LooklyPillButton(
          key: const Key('consent.accept'),
          label: 'Qabul qilaman',
          large: true,
          expand: true,
          loading: busy,
          onPressed: _accept,
        ),
        const SizedBox(height: AtlasSpacing.sm),
        Center(
          child: AuthTextLink(
            key: const Key('consent.signOut'),
            label: 'Chiqish',
            onPressed: busy ? null : () => ref.read(sessionControllerProvider).logout(),
          ),
        ),
        TextButton(
          key: const Key('consent.delete'),
          onPressed: busy ? null : () => context.push(AtlasRoutes.profileDelete),
          style: TextButton.styleFrom(foregroundColor: context.palette.error),
          child: const Text('Rozi emasman — hisobni o‘chirish'),
        ),
      ],
    );
  }
}
