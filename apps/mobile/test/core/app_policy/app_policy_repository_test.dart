import 'package:atlas_mobile/core/app_policy/app_policy.dart';
import 'package:atlas_mobile/core/app_policy/app_policy_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';

/// GET /api/v1/app/version as the app reads it (docs/plan/P0-app-policy.md, M3).
void main() {
  test('the answer of a server without the P0 policy: the minimum only, nothing offered, no maintenance', () async {
    final h = Harness([
      JsonReply(200, {'minimumVersion': '1.0.0'}),
    ]);
    final p = await AppPolicyRepository(h.client).get();
    expect(h.sent.single.uri.path, '/api/v1/app/version');
    expect(p.minimumVersion, '1.0.0');
    expect(p.latestVersion, isNull);
    expect(p.releaseNotes, isNull);
    expect(p.storeUrl, isNull);
    expect(p.maintenance.active, isFalse);
    expect(p.maintenance.endsAt, isNull);
    expect(p.features, AppFeatures.defaults);
  });

  test('the full answer: released version, notes, store link and maintenance (times in UTC)', () async {
    final h = Harness([
      JsonReply(200, {
        'minimumVersion': null,
        'latestVersion': '1.2.0',
        'latestBuild': 15,
        'releaseNotes': 'Yangi obraz tavsiyalari.',
        'storeUrl': 'https://play.google.com/store/apps/details?id=uz.lookly.app',
        'maintenance': {
          'active': true,
          'message': 'Server yangilanmoqda.',
          'startsAt': '2026-12-06T10:00:00+05:00',
          'endsAt': '2026-12-06T07:30:00Z',
        },
      }),
    ]);
    final p = await AppPolicyRepository(h.client).get();
    expect(p.minimumVersion, isNull);
    expect(p.latestVersion, '1.2.0');
    expect(p.releaseNotes, 'Yangi obraz tavsiyalari.');
    expect(p.storeUrl, Uri.parse('https://play.google.com/store/apps/details?id=uz.lookly.app'));
    expect(p.maintenance.active, isTrue);
    expect(p.maintenance.message, 'Server yangilanmoqda.');
    expect(p.maintenance.endsAt, DateTime.utc(2026, 12, 6, 7, 30));
  });

  test('the sections switched off as the server sends them (P1.4)', () async {
    final h = Harness([
      JsonReply(200, {
        'minimumVersion': null,
        'features': {'stylist': false, 'colorProfile': true},
      }),
    ]);
    final p = await AppPolicyRepository(h.client).get();
    expect(p.features, const AppFeatures(stylist: false, colorProfile: true));
    expect(p.features.isOn(AppFeature.stylist), isFalse);
    expect(p.features.isOn(AppFeature.colorProfile), isTrue);
  });

  test('the colour profile is on only when the server says so: no `features` is off', () async {
    final h = Harness([
      JsonReply(200, {'minimumVersion': null}),
    ]);
    expect((await AppPolicyRepository(h.client).get()).features.isOn(AppFeature.colorProfile), isFalse);
    expect(AppFeatures.defaults.colorProfile, isFalse);
  });

  test('SMS sign-in is on only when the server says so: absent (an older server) is off (M8)', () async {
    final h = Harness([
      JsonReply(200, {
        'minimumVersion': null,
        'features': {'stylist': true, 'colorProfile': true, 'smsSignIn': true},
      }),
      JsonReply(200, {
        'minimumVersion': null,
        'features': {'stylist': true, 'colorProfile': true},
      }),
    ]);
    final repo = AppPolicyRepository(h.client);
    expect((await repo.get()).features, const AppFeatures(colorProfile: true, smsSignIn: true));
    expect((await repo.get()).features.isOn(AppFeature.smsSignIn), isFalse);
    expect(AppFeatures.defaults.smsSignIn, isFalse);
  });

  test('the e-mail code is on only when the server says so: absent (an older server) is off (B9)', () async {
    final h = Harness([
      JsonReply(200, {
        'minimumVersion': null,
        'features': {'stylist': true, 'colorProfile': true, 'emailSignIn': true},
      }),
      JsonReply(200, {
        'minimumVersion': null,
        'features': {'stylist': true, 'colorProfile': true, 'smsSignIn': true},
      }),
    ]);
    final repo = AppPolicyRepository(h.client);
    final on = (await repo.get()).features;
    expect(on, const AppFeatures(colorProfile: true, emailSignIn: true));
    expect(on.isOn(AppFeature.emailSignIn), isTrue);
    expect(on.without(AppFeature.emailSignIn), const AppFeatures(colorProfile: true));
    expect((await repo.get()).features.isOn(AppFeature.emailSignIn), isFalse);
    expect(AppFeatures.defaults.emailSignIn, isFalse);
  });

  test('the store reviewers\' sign-in: on only when the server says so, apart from the others (RV)', () async {
    final h = Harness([
      JsonReply(200, {
        'minimumVersion': null,
        'features': {'stylist': true, 'colorProfile': false, 'demoSignIn': true},
      }),
      JsonReply(200, {
        'minimumVersion': null,
        'features': {'stylist': true, 'colorProfile': false},
      }),
    ]);
    final repo = AppPolicyRepository(h.client);
    final on = (await repo.get()).features;
    expect(on, const AppFeatures(demoSignIn: true));
    expect(on, isNot(AppFeatures.defaults));
    expect(on.isOn(AppFeature.demoSignIn), isTrue);
    expect(on.without(AppFeature.emailSignIn), on);
    expect(on.without(AppFeature.demoSignIn), AppFeatures.defaults);
    expect((await repo.get()).features.isOn(AppFeature.demoSignIn), isFalse);
    expect(AppFeatures.defaults.demoSignIn, isFalse);
  });

  test('Telegram sign-in: on only when the server says so; an older server names nothing (TG2)', () async {
    final h = Harness([
      JsonReply(200, {
        'minimumVersion': null,
        'features': {'stylist': true, 'colorProfile': false, 'telegramSignIn': true},
      }),
      JsonReply(200, {
        'minimumVersion': null,
        'features': {'stylist': true, 'colorProfile': true, 'smsSignIn': true},
      }),
    ]);
    final repo = AppPolicyRepository(h.client);
    final on = (await repo.get()).features;
    expect(on, const AppFeatures(telegramSignIn: true));
    expect(on, isNot(AppFeatures.defaults));
    expect(on.isOn(AppFeature.telegramSignIn), isTrue);
    expect(on.without(AppFeature.telegramSignIn), AppFeatures.defaults);
    expect(on.without(AppFeature.smsSignIn), on);
    expect((await repo.get()).features.isOn(AppFeature.telegramSignIn), isFalse);
    expect(AppFeatures.defaults.telegramSignIn, isFalse);
  });

  test('Telegram notifications: on only when the server says so, apart from the sign-in (TG3)', () async {
    final h = Harness([
      JsonReply(200, {
        'minimumVersion': null,
        'features': {'stylist': true, 'colorProfile': false, 'telegramNotifications': true},
      }),
      JsonReply(200, {
        'minimumVersion': null,
        'features': {'stylist': true, 'colorProfile': false, 'telegramSignIn': true},
      }),
    ]);
    final repo = AppPolicyRepository(h.client);
    final on = (await repo.get()).features;
    expect(on, const AppFeatures(telegramNotifications: true));
    expect(on, isNot(AppFeatures.defaults));
    expect(on.isOn(AppFeature.telegramNotifications), isTrue);
    expect(on.isOn(AppFeature.telegramSignIn), isFalse);
    expect(on.without(AppFeature.telegramSignIn), on);
    expect(on.without(AppFeature.telegramNotifications), AppFeatures.defaults);
    expect((await repo.get()).features.isOn(AppFeature.telegramNotifications), isFalse);
    expect(AppFeatures.defaults.telegramNotifications, isFalse);
  });

  test('the buying check: on only when the server says so; an older server without it means off (BA2)', () async {
    final h = Harness([
      JsonReply(200, {
        'minimumVersion': null,
        'features': {'stylist': true, 'colorProfile': false, 'buyingAdvisor': true},
      }),
      JsonReply(200, {
        'minimumVersion': null,
        'features': {'stylist': true, 'colorProfile': false},
      }),
    ]);
    final repo = AppPolicyRepository(h.client);
    final on = (await repo.get()).features;
    expect(on, const AppFeatures(buyingAdvisor: true));
    expect(on, isNot(AppFeatures.defaults));
    expect(on.isOn(AppFeature.buyingAdvisor), isTrue);
    expect(on.without(AppFeature.stylist), const AppFeatures(stylist: false, buyingAdvisor: true));
    expect(on.without(AppFeature.buyingAdvisor), AppFeatures.defaults);
    expect((await repo.get()).features.isOn(AppFeature.buyingAdvisor), isFalse);
  });

  test('every answer is told to onAnswer; a failed read tells nothing', () async {
    final told = <AppPolicy>[];
    final h = Harness([
      JsonReply(200, {
        'minimumVersion': null,
        'features': {'stylist': true, 'colorProfile': false},
      }),
      JsonReply(500, errorBody('INTERNAL')),
    ]);
    final repo = AppPolicyRepository(h.client, onAnswer: told.add);
    final p = await repo.get();
    expect(told.single, same(p));
    await expectLater(repo.get(), throwsA(anything));
    expect(told, hasLength(1));
  });

  test('blank notes and a blank maintenance message read as none', () async {
    final h = Harness([
      JsonReply(200, {
        'minimumVersion': null,
        'latestVersion': '1.2.0',
        'releaseNotes': '  ',
        'maintenance': {'active': false, 'message': '', 'startsAt': null, 'endsAt': null},
      }),
    ]);
    final p = await AppPolicyRepository(h.client).get();
    expect(p.releaseNotes, isNull);
    expect(p.maintenance.message, isNull);
  });
}
