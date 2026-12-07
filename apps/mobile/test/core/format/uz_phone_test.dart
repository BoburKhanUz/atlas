import 'package:atlas_mobile/core/format/uz_phone.dart';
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
}
