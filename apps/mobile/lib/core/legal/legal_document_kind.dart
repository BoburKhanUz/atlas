import 'package:flutter/widgets.dart' show InlineSpan, TextSpan;

import '../l10n/l10n.dart';

/// The two legal documents of `GET /api/v1/legal`. Shared: the router, the
/// legal pages, the sign-in, the consent step, Profile and About link to them.
enum LegalDocumentKind {
  privacy,
  terms;

  /// Shown before the document has loaded (links, app bar).
  String get label => switch (this) {
    privacy => AppStrings.current.legalPrivacy,
    terms => AppStrings.current.legalTerms,
  };

  /// The document as a link inside a sentence (legalAgreeLine,
  /// legalConsent), its ending included.
  String get link => switch (this) {
    privacy => AppStrings.current.legalPrivacyLink,
    terms => AppStrings.current.legalTermsLink,
  };
}

/// A sentence that names both documents (legalAgreeLine, legalConsent) as
/// spans: [sentence] gets a marker for each document, which becomes
/// [link] of it; the words around them plain spans.
List<InlineSpan> legalSentenceSpans(
  String Function(String terms, String privacy) sentence,
  InlineSpan Function(LegalDocumentKind kind) link,
) {
  const termsMark = '\u0001';
  const privacyMark = '\u0002';
  final text = sentence(termsMark, privacyMark);
  final spans = <InlineSpan>[];
  final buffer = StringBuffer();
  for (final char in text.split('')) {
    final kind = switch (char) {
      termsMark => LegalDocumentKind.terms,
      privacyMark => LegalDocumentKind.privacy,
      _ => null,
    };
    if (kind == null) {
      buffer.write(char);
      continue;
    }
    if (buffer.isNotEmpty) spans.add(TextSpan(text: buffer.toString()));
    buffer.clear();
    spans.add(link(kind));
  }
  if (buffer.isNotEmpty) spans.add(TextSpan(text: buffer.toString()));
  return spans;
}
