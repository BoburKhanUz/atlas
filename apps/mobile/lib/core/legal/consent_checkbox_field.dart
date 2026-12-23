import 'package:flutter/gestures.dart' show TapGestureRecognizer;
import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/tokens.dart';
import 'legal_document_kind.dart';

/// The consent of registration and of the changed texts (owner decision,
/// 2026-12-03, from `design/m8-register-short.jpg`): the documents, and a
/// parent's or guardian's consent for a user under 18. The box's accessible
/// name; [LegalConsentLabel] draws it with the links.
const consentSentence = 'Foydalanish shartlari va Maxfiylik siyosatiga$_consentTail';
const _consentTail = ' roziman. 18 yoshdan kichik bo‘lsam, ota-onam yoki vasiyim rozi.';

/// A required checkbox of a consent form (registration, changed legal texts):
/// validation fails until it is ticked. The box carries [label] as its
/// accessible name; [title] replaces the plain text beside it (e.g.
/// [LegalConsentLabel], whose links stay separate for a screen reader).
/// Tapping the text ticks the box too, except on a link.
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
         builder: (field) {
           final enabled = field.widget.enabled;
           void toggle(bool v) {
             field.didChange(v);
             onChanged?.call(v);
           }

           final context = field.context;
           return Column(
             crossAxisAlignment: CrossAxisAlignment.stretch,
             children: [
               Row(
                 crossAxisAlignment: CrossAxisAlignment.start,
                 children: [
                   // 48 pt to tap; the box beside the sentence's first line.
                   SizedBox.square(
                     dimension: 48,
                     child: Checkbox(
                       value: field.value ?? false,
                       semanticLabel: label,
                       onChanged: enabled ? (v) => toggle(v ?? false) : null,
                     ),
                   ),
                   Expanded(
                     child: GestureDetector(
                       behavior: HitTestBehavior.opaque,
                       excludeFromSemantics: true,
                       onTap: enabled ? () => toggle(!(field.value ?? false)) : null,
                       child: Padding(
                         padding: const EdgeInsets.only(top: 12, bottom: AtlasSpacing.xs),
                         child: DefaultTextStyle.merge(
                           style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: context.palette.ink),
                           child: title ?? ExcludeSemantics(child: Text(label)),
                         ),
                       ),
                     ),
                   ),
                 ],
               ),
               if (field.errorText case final error?)
                 Padding(
                   padding: const EdgeInsets.only(left: 48, bottom: AtlasSpacing.xs),
                   child: Text(
                     error,
                     style: Theme.of(context).textTheme.bodySmall?.copyWith(color: context.palette.error),
                   ),
                 ),
             ],
           );
         },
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
    TextSpan link(LegalDocumentKind kind, [String ending = '']) => TextSpan(
      text: '${kind.label}$ending',
      recognizer: _taps[kind],
      style: style.copyWith(
        color: context.palette.accent,
        fontWeight: FontWeight.w700,
        decoration: TextDecoration.underline,
        decorationColor: context.palette.accent.withValues(alpha: 0.4),
      ),
    );
    return Text.rich(
      TextSpan(
        children: [
          link(LegalDocumentKind.terms),
          const TextSpan(text: ' va '),
          // The whole word is the link, ending included, as in the mockup.
          link(LegalDocumentKind.privacy, 'ga'),
          const TextSpan(text: _consentTail),
        ],
      ),
    );
  }
}
