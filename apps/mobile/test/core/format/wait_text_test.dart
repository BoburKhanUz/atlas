import 'package:atlas_mobile/core/format/wait_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('waits are rounded up, never down', () {
    expect(waitText(const Duration(milliseconds: 300)), '1 soniya');
    expect(waitText(const Duration(seconds: 45)), '45 soniya');
    expect(waitText(const Duration(seconds: 59, milliseconds: 1)), '1 daqiqa');
    expect(waitText(const Duration(seconds: 61)), '2 daqiqa');
    expect(waitText(const Duration(minutes: 60)), '1 soat');
    expect(waitText(const Duration(minutes: 61)), '2 soat');
  });

  test('a RATE_LIMITED answer with its wait reads as one sentence', () {
    expect(
      tooManyTriesText(const Duration(seconds: 45)),
      'Juda ko‘p urinish. 45 soniyadan so‘ng qayta urinib ko‘ring.',
    );
    expect(tooManyTriesText(const Duration(minutes: 3)), 'Juda ko‘p urinish. 3 daqiqadan so‘ng qayta urinib ko‘ring.');
  });
}
