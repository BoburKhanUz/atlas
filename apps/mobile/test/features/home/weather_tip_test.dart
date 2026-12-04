import 'package:atlas_mobile/core/design/weather_visuals.dart';
import 'package:atlas_mobile/features/home/domain/weather_tip.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('rain from 50% wins over any temperature', () {
    expect(weatherTip(30, 50), 'Soyabon oling');
    expect(weatherTip(-5, 80), 'Soyabon oling');
    expect(weatherTip(30, 49), 'Yengil kiyim');
  });

  test('temperature bands at their edges (°C)', () {
    expect(weatherTip(-0.1, 0), 'Issiq kiyining');
    expect(weatherTip(0, 0), 'Palto mos keladi');
    expect(weatherTip(9.9, 0), 'Palto mos keladi');
    expect(weatherTip(10, 0), 'Kurtka mos keladi');
    expect(weatherTip(17.9, 0), 'Kurtka mos keladi');
    expect(weatherTip(18, 0), 'Yengil qatlamlar');
    expect(weatherTip(24.9, 0), 'Yengil qatlamlar');
    expect(weatherTip(25, 0), 'Yengil kiyim');
  });

  test('the temperature as on the mockup: a plus above zero, rounded first', () {
    expect(signedTemperature(8), '+8°');
    expect(signedTemperature(0.6), '+1°');
    expect(signedTemperature(0.4), '0°');
    expect(signedTemperature(-0.4), '0°');
    expect(signedTemperature(0), '0°');
    expect(signedTemperature(-3.6), '-4°');
  });

  test('the temperature as a screen reader says it: no plus, "minus" below zero', () {
    expect(spokenTemperature(8), '8 daraja');
    expect(spokenTemperature(0.4), '0 daraja');
    expect(spokenTemperature(-0.4), '0 daraja');
    expect(spokenTemperature(-3.6), 'minus 4 daraja');
  });
}
