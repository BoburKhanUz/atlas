import 'package:atlas_mobile/core/app_policy/app_policy.dart';
import 'package:atlas_mobile/core/app_policy/providers.dart';
import 'package:atlas_mobile/core/network/api_failure.dart';
import 'package:atlas_mobile/core/network/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';

Map<String, Object?> _version({required bool stylist, required bool colorProfile}) => {
  'minimumVersion': null,
  'features': {'stylist': stylist, 'colorProfile': colorProfile},
};

/// Both sections on.
const _allOn = AppFeatures(colorProfile: true);

/// The sections the owner switched off (P1.4), as the app learns them.
void main() {
  late DateTime now;
  ProviderContainer containerFor(Harness h) {
    final c = ProviderContainer(
      overrides: [
        atlasApiClientProvider.overrideWithValue(h.client),
        featureSwitchesClockProvider.overrideWithValue(() => now),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  setUp(() => now = DateTime.utc(2026, 12, 7, 10));

  test('until the server answers: the stylist on, the colour profile off; a section that is on asks nothing', () async {
    final h = Harness([JsonReply(200, _version(stylist: true, colorProfile: false))]);
    final c = containerFor(h);
    final switches = c.read(featureSwitchesProvider.notifier);
    expect(switches.isOn(AppFeature.stylist), isTrue);
    expect(switches.isOn(AppFeature.colorProfile), isFalse);
    await switches.recheck(AppFeature.stylist);
    expect(h.sent, isEmpty, reason: 'the colour profile being off is no reason to ask for the stylist');
    await switches.recheck(AppFeature.colorProfile);
    expect(h.sent, hasLength(1));
    expect(switches.isOn(AppFeature.colorProfile), isFalse);
  });

  test('only the answer that says so switches the colour profile on', () async {
    final h = Harness([
      JsonReply(200, _version(stylist: true, colorProfile: true)),
      JsonReply(200, {'minimumVersion': null}),
    ]);
    final c = containerFor(h);
    await c.read(appPolicyRepositoryProvider).get();
    expect(c.read(featureSwitchesProvider), _allOn);
    await c.read(appPolicyRepositoryProvider).get(); // an answer without `features`
    expect(c.read(featureSwitchesProvider).colorProfile, isFalse);
  });

  test('any read of the app policy updates the switches (no request of their own)', () async {
    final h = Harness([JsonReply(200, _version(stylist: false, colorProfile: true))]);
    final c = containerFor(h);
    await c.read(appPolicyRepositoryProvider).get();
    expect(c.read(featureSwitchesProvider), const AppFeatures(stylist: false, colorProfile: true));
    expect(h.sent, hasLength(1));
  });

  test('a refusal switches that section off and leaves the other as it is', () {
    final c = containerFor(Harness([JsonReply(200, _version(stylist: true, colorProfile: true))]));
    c.read(featureSwitchesProvider.notifier)
      ..apply(_allOn)
      ..switchedOff(AppFeature.colorProfile);
    expect(c.read(featureSwitchesProvider), const AppFeatures());
    c.read(featureSwitchesProvider.notifier).switchedOff(AppFeature.stylist);
    expect(c.read(featureSwitchesProvider), const AppFeatures(stylist: false));
  });

  test('while off, a recheck asks the server at most every 30 s and the section comes back', () async {
    final h = Harness([JsonReply(200, _version(stylist: true, colorProfile: true))]);
    final c = containerFor(h);
    final switches = c.read(featureSwitchesProvider.notifier);
    switches.switchedOff(AppFeature.stylist);

    await switches.recheck(AppFeature.stylist); // just learned it: not asked again
    now = now.add(const Duration(seconds: 29));
    await switches.recheck(AppFeature.stylist);
    expect(h.sent, isEmpty);

    now = now.add(const Duration(seconds: 1));
    await switches.recheck(AppFeature.stylist);
    expect(h.sent.single.uri.path, '/api/v1/app/version');
    expect(c.read(featureSwitchesProvider), _allOn);
  });

  test('an "on" answer within 30 s of a refusal is older than it: that section stays off', () {
    final c = containerFor(Harness([JsonReply(200, _version(stylist: true, colorProfile: true))]));
    final switches = c.read(featureSwitchesProvider.notifier);
    switches.switchedOff(AppFeature.stylist);
    now = now.add(const Duration(seconds: 29));
    switches.apply(_allOn);
    expect(c.read(featureSwitchesProvider), const AppFeatures(stylist: false, colorProfile: true));
    switches.apply(const AppFeatures());
    expect(c.read(featureSwitchesProvider), const AppFeatures(stylist: false));
    now = now.add(const Duration(seconds: 1));
    switches.apply(_allOn);
    expect(c.read(featureSwitchesProvider), _allOn);
  });

  test('two rechecks at once ask once', () async {
    final h = Harness([JsonReply(200, _version(stylist: false, colorProfile: true))]);
    final c = containerFor(h);
    final switches = c.read(featureSwitchesProvider.notifier);
    switches.switchedOff(AppFeature.stylist);
    now = now.add(const Duration(minutes: 1));
    await Future.wait([switches.recheck(AppFeature.stylist), switches.recheck(AppFeature.stylist)]);
    expect(h.sent, hasLength(1));
    expect(c.read(featureSwitchesProvider), const AppFeatures(stylist: false, colorProfile: true));
  });

  test('a failed recheck keeps the section off and waits 30 s before the next', () async {
    final h = Harness([
      JsonReply(404, errorBody('NOT_FOUND')),
      JsonReply(200, _version(stylist: true, colorProfile: true)),
    ]);
    final c = containerFor(h);
    final switches = c.read(featureSwitchesProvider.notifier);
    switches.switchedOff(AppFeature.colorProfile);
    now = now.add(const Duration(minutes: 1));
    await switches.recheck(AppFeature.colorProfile);
    expect(c.read(featureSwitchesProvider), const AppFeatures());
    await switches.recheck(AppFeature.colorProfile);
    expect(h.sent, hasLength(1));
    now = now.add(const Duration(seconds: 30));
    await switches.recheck(AppFeature.colorProfile);
    expect(h.sent, hasLength(2));
    expect(c.read(featureSwitchesProvider), _allOn);
  });

  test('the next recheck is due 30 s after the last one asked, however long its answer took', () async {
    final h = Harness([JsonReply(200, _version(stylist: false, colorProfile: true))]);
    var t = DateTime.utc(2026, 12, 7, 10);
    final c = ProviderContainer(
      overrides: [
        atlasApiClientProvider.overrideWithValue(h.client),
        // Every read of the clock is 2 s later than the one before: the
        // answer arrives 2 s after its request went out.
        featureSwitchesClockProvider.overrideWithValue(() => t = t.add(const Duration(seconds: 2))),
      ],
    );
    addTearDown(c.dispose);
    final switches = c.read(featureSwitchesProvider.notifier);
    switches.switchedOff(AppFeature.stylist); // 10:00:02
    t = t.add(const Duration(seconds: 28));
    await switches.recheck(AppFeature.stylist); // asks at 10:00:32, the answer at 10:00:34
    expect(h.sent, hasLength(1));
    t = t.add(const Duration(seconds: 26));
    await switches.recheck(AppFeature.stylist); // 10:01:02: 30 s after the last ask
    expect(h.sent, hasLength(2));
  });

  test('a device clock set back does not hold the section off', () async {
    final h = Harness([JsonReply(200, _version(stylist: true, colorProfile: true))]);
    final c = containerFor(h);
    final switches = c.read(featureSwitchesProvider.notifier);
    switches.switchedOff(AppFeature.stylist);
    now = now.subtract(const Duration(hours: 1));
    await switches.recheck(AppFeature.stylist);
    expect(h.sent, hasLength(1), reason: 'not waiting an hour for the clock to catch up');
    expect(c.read(featureSwitchesProvider), _allOn, reason: 'the "on" is not taken as older than the refusal');
  });

  test('SMS sign-in: off until the server says on; a refusal turns it off and an answer within 30 s does not '
      'bring it back; a section\'s recheck asks nothing for it (M8)', () async {
    final h = Harness([]);
    final c = containerFor(h);
    final switches = c.read(featureSwitchesProvider.notifier);
    expect(switches.isOn(AppFeature.smsSignIn), isFalse);
    switches.apply(const AppFeatures(smsSignIn: true));
    expect(switches.isOn(AppFeature.smsSignIn), isTrue);
    switches.switchedOff(AppFeature.smsSignIn);
    expect(c.read(featureSwitchesProvider), AppFeatures.defaults);
    now = now.add(const Duration(seconds: 10));
    switches.apply(const AppFeatures(smsSignIn: true));
    expect(switches.isOn(AppFeature.smsSignIn), isFalse);
    await switches.recheck(AppFeature.stylist);
    expect(h.sent, isEmpty);
    now = now.add(const Duration(seconds: 30));
    switches.apply(const AppFeatures(smsSignIn: true));
    expect(switches.isOn(AppFeature.smsSignIn), isTrue);
  });

  group('the ways to sign in (AU)', () {
    FakeReply ways({required bool sms, required bool mail}) => JsonReply(200, {
      'minimumVersion': null,
      'features': {'stylist': true, 'colorProfile': true, 'smsSignIn': sms, 'emailSignIn': mail},
    });

    test('never answered: asked at once, even right after a section was refused; then every 30 s at most', () async {
      final h = Harness([JsonReply(404, errorBody('NOT_FOUND')), ways(sms: true, mail: false)]);
      final c = containerFor(h);
      final switches = c.read(featureSwitchesProvider.notifier)..switchedOff(AppFeature.stylist);
      expect(c.read(featureCheckProvider).known, isFalse);
      await switches.recheckSignIn();
      expect(h.sent, hasLength(1));
      expect(c.read(featureCheckProvider).known, isFalse);
      expect(c.read(featureCheckProvider).failure, isA<ApiHttpFailure>());
      await switches.recheckSignIn();
      expect(h.sent, hasLength(1), reason: 'it failed a moment ago');
      now = now.add(const Duration(seconds: 30));
      await switches.recheckSignIn();
      expect(h.sent, hasLength(2));
      expect(c.read(featureCheckProvider).known, isTrue);
      expect(c.read(featureCheckProvider).failure, isNull);
      expect(switches.isOn(AppFeature.smsSignIn), isTrue);
      now = now.add(const Duration(seconds: 29));
      await switches.recheckSignIn();
      expect(h.sent, hasLength(2), reason: 'the e-mail is off, but it was just answered');
      now = now.add(const Duration(seconds: 1));
      await switches.recheckSignIn();
      expect(h.sent, hasLength(3));
    });

    test('all three on: nothing is asked, even when the user asks', () async {
      final h = Harness([]);
      final c = containerFor(h);
      final switches = c.read(featureSwitchesProvider.notifier)
        ..apply(const AppFeatures(smsSignIn: true, emailSignIn: true, telegramSignIn: true));
      now = now.add(const Duration(minutes: 5));
      await switches.recheckSignIn();
      await switches.recheckSignIn(now: true);
      expect(h.sent, isEmpty);
    });

    test('Telegram alone is off: asked about too (TG2)', () async {
      final h = Harness([
        JsonReply(200, {
          'minimumVersion': null,
          'features': {
            'stylist': true,
            'colorProfile': true,
            'smsSignIn': true,
            'emailSignIn': true,
            'telegramSignIn': true,
          },
        }),
      ]);
      final c = containerFor(h);
      final switches = c.read(featureSwitchesProvider.notifier)
        ..apply(const AppFeatures(smsSignIn: true, emailSignIn: true));
      now = now.add(const Duration(seconds: 30));
      await switches.recheckSignIn();
      expect(h.sent, hasLength(1));
      expect(switches.isOn(AppFeature.telegramSignIn), isTrue);
    });

    test('the user asks: not held back by the 30 s, but never two at once', () async {
      final h = Harness([JsonReply(404, errorBody('NOT_FOUND')), ways(sms: true, mail: true)]);
      final c = containerFor(h);
      final switches = c.read(featureSwitchesProvider.notifier);
      await switches.recheckSignIn();
      await Future.wait([
        switches.recheckSignIn(now: true),
        switches.recheckSignIn(now: true),
        switches.recheckSignIn(),
      ]);
      expect(h.sent, hasLength(2));
      expect(switches.isOn(AppFeature.emailSignIn), isTrue);
    });
  });
}
