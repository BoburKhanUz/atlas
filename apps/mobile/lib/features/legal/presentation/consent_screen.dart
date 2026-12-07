import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/design/tokens.dart';
import '../../../core/legal/consent_checkbox_field.dart';
import '../../../core/legal/providers.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/session/providers.dart';
import '../../../core/widgets/form_scaffold.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lucide_icon.dart';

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
  bool _busy = false;
  String? _error;

  Future<void> _accept() async {
    if (_busy || !(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // The version of the texts behind the links is the one accepted.
      if (ref.read(legalDocumentsProvider).hasError) ref.invalidate(legalDocumentsProvider);
      final legal = await ref.read(legalDocumentsProvider.future);
      await ref.read(legalRepositoryProvider).accept(version: legal.version);
      if (!mounted) return;
      ref.read(consentGateProvider).markAccepted();
    } catch (error, stack) {
      final f = failureOf(error, stack);
      if (!mounted) return;
      final outdated = f is ApiHttpFailure && f.fieldErrors.any((e) => e.path == 'acceptedLegalVersion');
      if (outdated) {
        // Changed again since they were loaded: load the new texts and ask again.
        ref.invalidate(legalDocumentsProvider);
        _consent.currentState?.didChange(false);
      }
      setState(
        () => _error = f is ApiHttpFailure && f.fieldErrors.isNotEmpty ? f.fieldErrors.first.message : f.userMessage,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Loaded with the screen, so the links open at once and accepting has the version.
    ref.watch(legalDocumentsProvider);
    return AuthFormScaffold(
      leading: const AuthIconTile(LucideGlyph.fileText),
      title: 'Hujjatlar yangilandi',
      subtitle:
          'Maxfiylik siyosati va Foydalanish shartlari o‘zgardi. '
          'Ilovadan foydalanishni davom ettirish uchun ularni o‘qib chiqing va qabul qiling.',
      notice: _error == null ? null : AuthNotice(key: const Key('consent.error'), message: _error!),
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
                  enabled: !_busy,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AtlasSpacing.lg),
        LooklyPillButton(
          key: const Key('consent.accept'),
          label: 'Qabul qilaman',
          expand: true,
          loading: _busy,
          onPressed: _accept,
        ),
        const SizedBox(height: AtlasSpacing.sm),
        Center(
          child: AuthTextLink(
            key: const Key('consent.signOut'),
            label: 'Chiqish',
            onPressed: _busy ? null : () => ref.read(sessionControllerProvider).logout(),
          ),
        ),
        TextButton(
          key: const Key('consent.delete'),
          onPressed: _busy ? null : () => context.push(AtlasRoutes.profileDelete),
          style: TextButton.styleFrom(foregroundColor: AtlasColors.error),
          child: const Text('Rozi emasman — hisobni o‘chirish'),
        ),
      ],
    );
  }
}
