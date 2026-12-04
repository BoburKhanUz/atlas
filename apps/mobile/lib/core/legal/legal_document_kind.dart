/// The two legal documents of `GET /api/v1/legal`. Shared: the router, the
/// legal pages, registration, Profile and About link to them.
enum LegalDocumentKind {
  privacy('Maxfiylik siyosati'),
  terms('Foydalanish shartlari');

  const LegalDocumentKind(this.label);

  /// Shown before the document has loaded (links, app bar).
  final String label;
}
