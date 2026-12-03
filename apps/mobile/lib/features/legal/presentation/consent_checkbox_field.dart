import 'package:flutter/gestures.dart' show TapGestureRecognizer;
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../data/legal_repository.dart' show LegalDocumentKind;

/// The consent of registration and of the changed texts (owner decision,
/// 2026-12-03, from `design/m8-register-short.jpg`): the documents, and a
/// parent's or guardian's consent for a user under 18. The box's accessible
/// name; [LegalConsentLabel] draws it with the links.
const consentSentence = 'Foydalanish shartlari va Maxfiylik siyosati$_consentTail';
const _consentTail = 'ga roziman. 18 yoshdan kichik bo‘lsam, ota-onam yoki vasiyim rozi.';

/// A required checkbox of a consent form (registration, changed legal texts):
/// validation fails until it is ticked. [title] replaces the plain [label]
/// (which stays the accessible name), e.g. with [LegalConsentLabel].
class ConsentCheckboxField extends FormField<bool> {
  ConsentCheckboxField({
    super.key,
    required String label,
    required String requiredMessage,
    Widget? title,
    ValueChanged<bool>? onChanged,
    super.enabled,
  }) : super(
         initialValue: false,
         validator: (v) => v == true ? null : requiredMessage,
         builder: (field) => CheckboxListTile(
           value: field.value ?? false,
           onChanged: field.widget.enabled
               ? (v) {
                   field.didChange(v ?? false);
                   onChanged?.call(v ?? false);
                 }
               : null,
           title: title ?? Text(label),
           subtitle: field.errorText == null
               ? null
               : Text(field.errorText!, style: const TextStyle(color: AtlasColors.error)),
           controlAffinity: ListTileControlAffinity.leading,
           // The box beside the sentence's first line, as in the mockup.
           titleAlignment: ListTileTitleAlignment.top,
           contentPadding: EdgeInsets.zero,
           visualDensity: VisualDensity.compact,
         ),
       );
}

/// The consent sentence of registration and of the changed texts
/// ([consentSentence]) with both documents as links. The links are spans of one text, so it wraps like
/// any sentence ("siyosatiga" stays one word on a narrow screen) and each
/// link is read out as a link.
class LegalConsentLabel extends StatefulWidget {
  const LegalConsentLabel({super.key, required this.onOpen});

  final ValueChanged<LegalDocumentKind> onOpen;

  @override
  State<LegalConsentLabel> createState() => _LegalConsentLabelState();
}

class _LegalConsentLabelState extends State<LegalConsentLabel> {
  late final _taps = {
    for (final kind in LegalDocumentKind.values) kind: TapGestureRecognizer()..onTap = () => widget.onOpen(kind),
  };

  @override
  void dispose() {
    for (final t in _taps.values) {
      t.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = DefaultTextStyle.of(context).style;
    TextSpan link(LegalDocumentKind kind) => TextSpan(
      text: kind.label,
      recognizer: _taps[kind],
      style: style.copyWith(
        color: AtlasColors.accent,
        fontWeight: FontWeight.w700,
        decoration: TextDecoration.underline,
        decorationColor: AtlasColors.accent.withValues(alpha: 0.4),
      ),
    );
    return Text.rich(
      TextSpan(
        children: [
          link(LegalDocumentKind.terms),
          const TextSpan(text: ' va '),
          link(LegalDocumentKind.privacy),
          const TextSpan(text: _consentTail),
        ],
      ),
    );
  }
}
