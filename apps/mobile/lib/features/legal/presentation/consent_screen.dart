import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/legal/ai_consent_boxes.dart';
import '../../../core/legal/ai_consents.dart';
import '../../../core/legal/consent_checkbox_field.dart';
import '../../../core/legal/consent_gate.dart';
import '../../../core/legal/providers.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/profile/age_pause.dart';
import '../../../core/profile/birth_date_field.dart';
import '../../../core/session/providers.dart';
import '../../../core/widgets/auth_illustration.dart';
import '../../../core/widgets/form_scaffold.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lucide_icon.dart';
import 'consent_controller.dart';

/// The step before the app (`ConsentGate`): the privacy policy or the terms
/// of use changed since the user accepted them, or the account has no birth
/// date. Nothing else of the app works until they are accepted
/// (POST /api/v1/legal/consent); the user may also sign out, or decline by
/// deleting the account. Someone under 18 can only do the last two.
class ConsentScreen extends ConsumerWidget {
  const ConsentScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gate = ref.watch(consentGateProvider);
    return ListenableBuilder(
      listenable: gate,
      builder: (_, _) => switch (gate.age) {
        AgeStatus.underAge => const _UnderAge(),
        AgeStatus.missing => const _ConsentForm(birthDateMissing: true),
        AgeStatus.ok => const _ConsentForm(birthDateMissing: false),
      },
    );
  }
}

/// Registration's look with the logo alone (there is nothing to go back to)
/// and a document on the mockups' circle (the owner's choice, 2026-12-22).
AuthFormScaffold _page({
  required String title,
  required String subtitle,
  Widget? notice,
  required List<Widget> children,
}) => AuthFormScaffold(
  header: const AuthLogoHeader.logoOnly(logoKey: Key('consent.logo')),
  leading: const AuthIllustration.glyph(LucideGlyph.fileText, pictureKey: Key('consent.illustration')),
  title: title,
  subtitle: subtitle,
  notice: notice,
  children: children,
);

/// The account's birth date is of someone under 18.
class _UnderAge extends StatelessWidget {
  const _UnderAge();

  @override
  Widget build(BuildContext context) => _page(
    title: context.l10n.consentUnderAgeTitle,
    subtitle: context.l10n.consentUnderAgeSubtitle,
    children: [_WaysOut(deleteLabel: context.l10n.profileDeleteAccount)],
  );
}

/// Signing out and deleting the account.
class _WaysOut extends ConsumerWidget {
  const _WaysOut({required this.deleteLabel, this.enabled = true});
  final String deleteLabel;
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Center(
        child: AuthTextLink(
          key: const Key('consent.signOut'),
          label: context.l10n.profileSignOut,
          onPressed: enabled ? () => ref.read(sessionControllerProvider).logout() : null,
        ),
      ),
      TextButton(
        key: const Key('consent.delete'),
        onPressed: enabled ? () => context.push(AtlasRoutes.profileDelete) : null,
        style: TextButton.styleFrom(foregroundColor: context.palette.error),
        child: Text(deleteLabel),
      ),
    ],
  );
}

class _ConsentForm extends ConsumerStatefulWidget {
  const _ConsentForm({required this.birthDateMissing});

  /// The account has no birth date: it is asked for here.
  final bool birthDateMissing;

  @override
  ConsumerState<_ConsentForm> createState() => _ConsentFormState();
}

class _ConsentFormState extends ConsumerState<_ConsentForm> with RechecksAgePause {
  final _form = GlobalKey<FormState>();
  final _consent = GlobalKey<FormFieldState<bool>>();
  final _underAgeKey = GlobalKey();
  final _birthDateKey = GlobalKey();
  final _aiConsents = AiConsentBoxes.keys();
  DateTime? _birthDate;

  /// "Qabul qilaman" was tapped without a birth date: the field asks for it.
  bool _birthDateAsked = false;

  @override
  void initState() {
    super.initState();
    // New texts end the AI consents given to the old ones: what is offered
    // here follows the server's word now, not what was read before.
    // After this build: the screen below may still be listening to it.
    unawaited(
      Future.microtask(() {
        if (mounted) ref.invalidate(aiConsentsProvider);
      }),
    );
  }

  Future<void> _accept({bool ageConfirmed = false}) async {
    if (ref.read(consentControllerProvider).busy) return;
    final birthDate = widget.birthDateMissing ? _birthDate : null;
    final incomplete = widget.birthDateMissing && birthDate == null;
    setState(() => _birthDateAsked = incomplete);
    final valid = _form.currentState?.validate() ?? false;
    if (!valid || incomplete) {
      // The first of what is missing: the date stands above the boxes.
      await _show(incomplete ? _birthDateKey : _consent);
      return;
    }
    final outcome = await ref
        .read(consentControllerProvider.notifier)
        .accept(birthDate: birthDate, ageConfirmed: ageConfirmed, consents: AiConsentBoxes.ticked(_aiConsents));
    if (!mounted || birthDate == null) return;
    switch (outcome) {
      case ConsentOutcome.done:
        return;
      case ConsentOutcome.confirmAge:
        if (await confirmBirthDate(context, birthDate) && mounted) await _accept(ageConfirmed: true);
      case ConsentOutcome.tooYoung:
        // Who Lookly is for stands above the form once it is drawn.
        await WidgetsBinding.instance.endOfFrame;
        if (mounted) await _show(_underAgeKey);
    }
  }

  /// Brings what stopped the form into view (it may be scrolled away).
  Future<void> _show(GlobalKey key) async {
    final target = key.currentContext;
    if (target == null || !target.mounted) return;
    await Scrollable.ensureVisible(target, duration: AtlasMotion.of(context, AtlasMotion.normal));
  }

  @override
  Widget build(BuildContext context) {
    final consent = ref.watch(consentControllerProvider);
    final busy = consent.busy;
    final error = consent.error;
    final missing = widget.birthDateMissing;
    // Under 18 was confirmed on this phone within a day: no other date is taken.
    final paused = missing && (ref.watch(agePauseProvider).value ?? false);
    // A consent still in force is not asked for again; not known: both are.
    final purposes = ref.watch(aiConsentsProvider).consents?.missing ?? ConsentPurpose.values;
    // The texts changed again after the boxes were ticked: the new ones are accepted again.
    ref.listen(consentControllerProvider.select((s) => s.consentResets), (_, _) {
      _consent.currentState?.didChange(false);
      AiConsentBoxes.untick(_aiConsents);
    });
    // Loaded with the screen, so the links open at once and accepting has the version.
    ref.watch(legalDocumentsProvider);
    return _page(
      title: missing ? context.l10n.consentAgeTitle : context.l10n.consentTitle,
      subtitle: missing ? context.l10n.consentAgeSubtitle : context.l10n.consentSubtitle,
      notice: paused
          ? KeyedSubtree(
              key: _underAgeKey,
              child: AuthNotice(key: const Key('consent.underAge'), message: tooYoungMessage),
            )
          : error == null
          ? null
          : AuthNotice(key: const Key('consent.error'), message: error),
      children: [
        Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (missing) ...[
                KeyedSubtree(
                  key: _birthDateKey,
                  child: BirthDateField(
                    keyPrefix: 'consent',
                    neutral: true,
                    value: _birthDate,
                    enabled: !busy && !paused,
                    errorText: _birthDateAsked ? context.l10n.birthRequired : null,
                    onChanged: (v) => setState(() {
                      _birthDate = v;
                      _birthDateAsked = false;
                    }),
                  ),
                ),
                const SizedBox(height: AtlasSpacing.md),
              ],
              KeyedSubtree(
                key: const Key('consent.accepted'),
                child: ConsentCheckboxField(
                  key: _consent,
                  label: consentSentence,
                  title: LegalConsentLabel(onOpen: (kind) => context.push(AtlasRoutes.legal(kind))),
                  requiredMessage: context.l10n.consentRequired,
                  enabled: !busy && !paused,
                ),
              ),
              if (purposes.isNotEmpty)
                AiConsentBoxes(
                  keyPrefix: 'consent',
                  fields: _aiConsents,
                  purposes: purposes,
                  enabled: !busy && !paused,
                ),
            ],
          ),
        ),
        const SizedBox(height: AtlasSpacing.lg),
        LooklyPillButton(
          key: const Key('consent.accept'),
          label: context.l10n.consentAccept,
          large: true,
          expand: true,
          loading: busy,
          onPressed: paused ? null : _accept,
        ),
        const SizedBox(height: AtlasSpacing.sm),
        _WaysOut(deleteLabel: context.l10n.consentDecline, enabled: !busy),
      ],
    );
  }
}
