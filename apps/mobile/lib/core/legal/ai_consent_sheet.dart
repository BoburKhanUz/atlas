import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/tokens.dart';
import '../l10n/l10n.dart';
import '../navigation/routes.dart';
import '../widgets/form_scaffold.dart';
import '../widgets/lookly_pill_button.dart';
import 'ai_consents.dart';
import 'consent_checkbox_field.dart';
import 'legal_document_kind.dart';
import 'legal_version.dart';
import 'providers.dart';

/// Before something that sends the user's data to the AI service: whether to
/// go ahead. When a consent is known to be missing, it is asked for here;
/// when the consents are not known (offline, a slow read) the request goes out
/// and the server decides. False for a second tap while the first one's answer
/// is awaited: one tap, one sheet.
Future<bool> ensureAiConsents(BuildContext context, WidgetRef ref) async {
  final consents = ref.read(aiConsentsProvider.notifier);
  if (consents.asking) return false;
  consents.asking = true;
  try {
    await consents.firstRead();
    if (!context.mounted) return false;
    if (!ref.read(aiConsentsProvider).knownMissing) return true;
    return await _ask(context);
  } finally {
    consents.asking = false;
  }
}

Future<bool> _ask(BuildContext context) async {
  final given = await showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    useSafeArea: true,
    showDragHandle: true,
    isScrollControlled: true,
    backgroundColor: context.palette.surface,
    barrierColor: context.palette.scrim,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (_) => const _AiConsentSheet(),
  );
  return given ?? false;
}

/// The missing consents, one unticked box each, and "Roziman".
class _AiConsentSheet extends ConsumerStatefulWidget {
  const _AiConsentSheet();

  @override
  ConsumerState<_AiConsentSheet> createState() => _AiConsentSheetState();
}

class _AiConsentSheetState extends ConsumerState<_AiConsentSheet> {
  final _form = GlobalKey<FormState>();
  String? _error;

  Future<void> _agree() async {
    final form = _form.currentState;
    if (form == null) return;
    final unticked = form.validateGranularly().firstOrNull;
    if (unticked != null) {
      // At large text the box may be scrolled away from the button.
      await Scrollable.ensureVisible(unticked.context, duration: AtlasMotion.of(context, AtlasMotion.normal));
      return;
    }
    setState(() => _error = null);
    final missing = ref.read(aiConsentsProvider).consents?.missing ?? const [];
    final failure = await ref.read(aiConsentsProvider.notifier).give(missing);
    if (!mounted) return;
    if (failure != null) {
      // The texts changed after they were loaded: the new ones are agreed to anew.
      if (legalTextsChanged(failure)) form.reset();
      setState(() => _error = failure.userMessage);
      return;
    }
    if (!ref.read(aiConsentsProvider).knownMissing) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(aiConsentsProvider);
    ref.watch(legalDocumentsProvider); // the version the consents are given to
    final text = Theme.of(context).textTheme;
    return SingleChildScrollView(
      key: const Key('aiConsent.sheet'),
      padding: EdgeInsets.fromLTRB(
        AtlasSpacing.screen,
        0,
        AtlasSpacing.screen,
        AtlasSpacing.md + MediaQuery.paddingOf(context).bottom,
      ),
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                context.l10n.aiConsentSheetTitle,
                style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800, color: context.palette.ink),
              ),
            ),
            const SizedBox(height: AtlasSpacing.xs),
            Text(
              context.l10n.aiConsentSheetBody,
              style: text.bodyMedium?.copyWith(color: context.palette.textSecondary),
            ),
            const SizedBox(height: AtlasSpacing.xs),
            for (final purpose in s.consents?.missing ?? const <ConsentPurpose>[])
              ConsentCheckboxField(
                key: Key('aiConsent.${purpose.name}'),
                label: purpose.sentence,
                requiredMessage: context.l10n.aiConsentTickAll,
                enabled: !s.changing,
              ),
            AuthTextLink(
              key: const Key('aiConsent.privacy'),
              label: LegalDocumentKind.privacy.label,
              onPressed: () => context.push(AtlasRoutes.legal(LegalDocumentKind.privacy)),
            ),
            if (_error case final error?) ...[
              const SizedBox(height: AtlasSpacing.xs),
              AuthNotice(key: const Key('aiConsent.error'), message: error),
            ],
            const SizedBox(height: AtlasSpacing.sm),
            LooklyPillButton(
              key: const Key('aiConsent.agree'),
              label: context.l10n.aiConsentAgree,
              large: true,
              expand: true,
              loading: s.changing,
              onPressed: _agree,
            ),
            const SizedBox(height: AtlasSpacing.xs),
            LooklyPillButton(
              key: const Key('aiConsent.notNow'),
              label: context.l10n.aiConsentNotNow,
              filled: false,
              large: true,
              expand: true,
              onPressed: s.changing ? null : () => Navigator.of(context).pop(false),
            ),
          ],
        ),
      ),
    );
  }
}
