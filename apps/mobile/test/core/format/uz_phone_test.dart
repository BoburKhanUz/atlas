import 'package:atlas_mobile/core/format/uz_phone.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a +998 number is grouped the way people write it', () {
    expect(formatUzPhone('+998901234567'), '+998 90 123 45 67');
    expect(formatUzPhone('+998330000001'), '+998 33 000 00 01');
  });

  test('anything else is shown exactly as the server sent it', () {
    for (final raw in ['', '+99890123456', '+9989012345678', '998901234567', '+7 900 123 45 67', '+998 90 123 45 67']) {
      expect(formatUzPhone(raw), raw, reason: raw);
    }
  });

  group('typing a number after the fixed +998 (M8)', () {
    test('the nine digits are kept from any usual form, pasted ones included', () {
      for (final (typed, digits) in [
        ('901234567', '901234567'),
        ('90 123 45 67', '901234567'),
        ('90-123-45-67', '901234567'),
        ('(90) 123 45 67', '901234567'),
        ('+998 90 123 45 67', '901234567'),
        ('998901234567', '901234567'),
        ('+998901234567', '901234567'),
        ('90123', '90123'),
        ('', ''),
        ('abc', ''),
      ]) {
        expect(uzPhoneLocalDigits(typed), digits, reason: typed);
      }
    });

    test('more digits than an Uzbek number has are not one: never cut down to a different number', () {
      for (final typed in [
        '9012345678', // a tenth digit
        '8 90 123 45 67', // a trunk prefix
        '+7 900 123 45 67', // another country
        '+998 90 123 45 678', // +998 and ten digits
        '+44 20 7946 0958',
      ]) {
        expect(uzPhoneLocalDigits(typed), isNull, reason: typed);
        expect(uzPhoneE164(typed), isNull, reason: typed);
      }
    });

    test('digits are grouped as they are typed: 90 123 45 67', () {
      for (final (digits, shown) in [
        ('', ''),
        ('9', '9'),
        ('90', '90'),
        ('901', '90 1'),
        ('90123', '90 123'),
        ('901234', '90 123 4'),
        ('9012345', '90 123 45'),
        ('90123456', '90 123 45 6'),
        ('901234567', '90 123 45 67'),
      ]) {
        expect(groupUzPhoneLocal(digits), shown, reason: digits);
      }
    });

    test('only nine digits make a number to send, as +998 and them', () {
      expect(uzPhoneE164('901234567'), '+998901234567');
      expect(uzPhoneE164('90 123 45 67'), '+998901234567');
      expect(uzPhoneE164('+998 90 123 45 67'), '+998901234567');
      for (final short in ['', '9012345', '90123456']) {
        expect(uzPhoneE164(short), isNull, reason: short);
      }
    });

    test('the input formatter groups what is typed and keeps the cursor at the end', () {
      const formatter = UzPhoneInputFormatter();
      final v = formatter.formatEditUpdate(
        TextEditingValue.empty,
        const TextEditingValue(text: '+998901234567', selection: TextSelection.collapsed(offset: 13)),
      );
      expect(v.text, '90 123 45 67');
      expect(v.selection, const TextSelection.collapsed(offset: 12));
      final deleted = formatter.formatEditUpdate(
        const TextEditingValue(text: '90 123 4', selection: TextSelection.collapsed(offset: 8)),
        const TextEditingValue(text: '90 123 ', selection: TextSelection.collapsed(offset: 7)),
      );
      expect(deleted.text, '90 123');
    });

    test('the input formatter refuses a tenth digit and a pasted foreign number: the field keeps what it had', () {
      const formatter = UzPhoneInputFormatter();
      const before = TextEditingValue(text: '90 123 45 67', selection: TextSelection.collapsed(offset: 12));
      for (final pasted in ['90 123 45 678', '+7 900 123 45 67', '8 90 123 45 67']) {
        final v = formatter.formatEditUpdate(
          before,
          TextEditingValue(
            text: pasted,
            selection: TextSelection.collapsed(offset: pasted.length),
          ),
        );
        expect(v, before, reason: pasted);
      }
    });
  });
}
