import 'package:flutter/gestures.dart' show TapGestureRecognizer;
import 'package:material_ui/material_ui.dart';

import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/legal/legal_document_kind.dart';

/// "—— yoki ——" between the two ways to sign in (the owner's mockup
/// `design/m8-phone-sign-in.jpg`).
class SignInOrDivider extends StatelessWidget {
  const SignInOrDivider({super.key, this.inset = 0});

  /// How far each line stops short of the edge (the phone sign-in's mockup).
  final double inset;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(vertical: AtlasSpacing.sm, horizontal: inset),
    child: Row(
      children: [
        const Expanded(child: Divider()),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.sm),
          child: Text(
            'yoki',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: context.palette.textSecondary),
          ),
        ),
        const Expanded(child: Divider()),
      ],
    ),
  );
}

/// "Davom etib, Foydalanish shartlari va Maxfiylik siyosatiga rozilik
/// bildirasiz." under the phone sign-in, both documents as links ([onOpen]).
/// It informs: a new account still accepts the texts on the consent screen,
/// which records the version (docs/plan/M8.md, Decisions). The links are
/// spans of one text, so it wraps like a sentence and each is read as a link.
class PhoneSignInLegalLine extends StatefulWidget {
  const PhoneSignInLegalLine({super.key, required this.onOpen});

  final ValueChanged<LegalDocumentKind> onOpen;

  @override
  State<PhoneSignInLegalLine> createState() => _PhoneSignInLegalLineState();
}

class _PhoneSignInLegalLineState extends State<PhoneSignInLegalLine> {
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
    final style = Theme.of(context).textTheme.bodyMedium?.copyWith(color: context.palette.signInQuiet, fontSize: 12.75);
    TextSpan link(LegalDocumentKind kind, [String ending = '']) => TextSpan(
      text: '${kind.label}$ending',
      recognizer: _taps[kind],
      style: style?.copyWith(
        color: context.palette.accent,
        fontWeight: FontWeight.w600,
        decoration: TextDecoration.underline,
        decorationColor: context.palette.accent,
      ),
    );
    return Text.rich(
      TextSpan(
        style: style,
        children: [
          const TextSpan(text: 'Davom etib, '),
          link(LegalDocumentKind.terms),
          const TextSpan(text: ' va '),
          // The whole word is the link, ending included, as in the mockup.
          link(LegalDocumentKind.privacy, 'ga'),
          const TextSpan(text: ' rozilik bildirasiz.'),
        ],
      ),
      textAlign: TextAlign.center,
    );
  }
}
