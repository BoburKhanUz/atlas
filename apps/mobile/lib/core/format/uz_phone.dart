import 'package:flutter/services.dart';

final _uzPhone = RegExp(r'^\+998(\d{2})(\d{3})(\d{2})(\d{2})$');
final _notDigit = RegExp(r'\D');

/// An Uzbek number as people write it: `+998901234567` → `+998 90 123 45 67`.
/// Anything else is returned exactly as given.
String formatUzPhone(String e164) {
  final m = _uzPhone.firstMatch(e164);
  return m == null ? e164 : '+998 ${m[1]} ${m[2]} ${m[3]} ${m[4]}';
}

/// The digits typed after the fixed `+998` (M8): everything but digits is
/// dropped, a pasted `998` in front of more digits is the country code, and
/// at most nine digits are kept.
String uzPhoneLocalDigits(String typed) {
  var digits = typed.replaceAll(_notDigit, '');
  if (digits.length > 9 && digits.startsWith('998')) digits = digits.substring(3);
  return digits.length > 9 ? digits.substring(0, 9) : digits;
}

/// [digits] (at most nine) grouped as they are typed: `90 123 45 67`.
String groupUzPhoneLocal(String digits) {
  final out = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i == 2 || i == 5 || i == 7) out.write(' ');
    out.write(digits[i]);
  }
  return out.toString();
}

/// The number to send to the server (`+998` and nine digits), or null when
/// [typed] does not hold exactly nine digits after the country code.
String? uzPhoneE164(String typed) {
  final digits = uzPhoneLocalDigits(typed);
  return digits.length == 9 ? '+998$digits' : null;
}

/// Keeps the phone field to nine digits, grouped as [groupUzPhoneLocal]
/// does, with the cursor at the end.
class UzPhoneInputFormatter extends TextInputFormatter {
  const UzPhoneInputFormatter();

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final text = groupUzPhoneLocal(uzPhoneLocalDigits(newValue.text));
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
