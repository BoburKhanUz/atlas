import 'package:atlas_mobile/core/format/uzbek_date.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('"since" a month: "2026-yil noyabridan", for every month', () {
    // Worked out by hand: every month's name ends in a consonant, so the
    // possessive "-i" and the ablative "-dan" follow it.
    const expected = [
      'yanvaridan',
      'fevralidan',
      'martidan',
      'aprelidan',
      'mayidan',
      'iyunidan',
      'iyulidan',
      'avgustidan',
      'sentabridan',
      'oktabridan',
      'noyabridan',
      'dekabridan',
    ];
    for (var m = 1; m <= 12; m++) {
      expect(uzbekSinceMonth(DateTime(2026, m, 15)), '2026-yil ${expected[m - 1]}');
    }
  });
}
