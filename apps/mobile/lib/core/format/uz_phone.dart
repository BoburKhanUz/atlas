final _uzPhone = RegExp(r'^\+998(\d{2})(\d{3})(\d{2})(\d{2})$');

/// An Uzbek number as people write it: `+998901234567` → `+998 90 123 45 67`.
/// Anything else is returned exactly as given.
String formatUzPhone(String e164) {
  final m = _uzPhone.firstMatch(e164);
  return m == null ? e164 : '+998 ${m[1]} ${m[2]} ${m[3]} ${m[4]}';
}
