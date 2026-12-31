import 'package:flutter/gestures.dart' show TapGestureRecognizer;
import 'package:material_ui/material_ui.dart';

import '../../../core/design/palette.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/legal/legal_document_kind.dart';

/// "Davom etib, Foydalanish shartlari va Maxfiylik siyosatiga rozilik
/// bildirasiz." under the sign-in, both documents as links ([onOpen]).
/// It informs: a new account still accepts the texts on the consent screen,
/// which records the version (docs/plan/M8.md, Decisions). The links are
/// spans of one text, so it wraps like a sentence and each is read as a link.
class SignInLegalLine extends StatefulWidget {
  const SignInLegalLine({super.key, required this.onOpen});

  /// Null while the links do nothing: a code is being asked for, and its
  /// answer would close the document under the reader.
  final ValueChanged<LegalDocumentKind>? onOpen;

  @override
  State<SignInLegalLine> createState() => _SignInLegalLineState();
}

class _SignInLegalLineState extends State<SignInLegalLine> {
  late final _taps = {
    for (final kind in LegalDocumentKind.values) kind: TapGestureRecognizer()..onTap = () => widget.onOpen?.call(kind),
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
    final style = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: context.palette.textSecondary, fontSize: 13, height: 1.5);
    TextSpan link(LegalDocumentKind kind) => TextSpan(
      text: kind.link,
      recognizer: widget.onOpen == null ? null : _taps[kind],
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
        // The whole word is the link, ending included, as in the mockup.
        children: legalSentenceSpans(context.l10n.legalAgreeLine, link),
      ),
    );
  }
}
