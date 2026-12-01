import 'package:atlas_mobile/core/config/app_version.dart';
import 'package:flutter_test/flutter_test.dart';

// The same rule as the server (apps/api/internal/appversion): major.minor.patch,
// the build number ignored, numbers compared as numbers.
void main() {
  test('reads the app version and the minimum the server names', () {
    expect(AppVersion.tryParse('0.1.0+1').toString(), '0.1.0');
    expect(AppVersion.tryParse('1.2.0').toString(), '1.2.0');
    expect(AppVersion.tryParse('10.0.3+456789012').toString(), '10.0.3');
    for (final bad in [
      '',
      '1.2',
      '1.2.0.4',
      'v1.2.0',
      '1.2.x',
      '01.2.0',
      '10000.0.0',
      '1.2.3+',
      '1.2.3-beta',
      ' 1.2.0',
    ]) {
      expect(AppVersion.tryParse(bad), isNull, reason: bad);
    }
  });

  test('older than: by numbers, the build number does not count', () {
    final minimum = AppVersion.tryParse('1.2.0')!;
    for (final (v, older) in [
      ('1.1.9+99', true),
      ('0.9.9', true),
      ('1.1.10', true),
      ('1.2.0+1', false),
      ('1.2.1', false),
      ('1.10.0', false),
      ('2.0.0', false),
    ]) {
      expect(AppVersion.tryParse(v)!.isOlderThan(minimum), older, reason: v);
    }
  });
}
