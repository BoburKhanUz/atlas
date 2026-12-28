import 'dart:async';
import 'dart:convert';

import 'package:atlas_mobile/app/app.dart';
import 'package:atlas_mobile/core/app_policy/providers.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/session/auth_state.dart';
import 'package:atlas_mobile/features/profile/providers.dart';
import 'package:flutter/widgets.dart' show Key, Size;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../app/home/home_harness.dart';
import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import '../outfits/outfit_fixtures.dart';

const _version = '/api/v1/app/version';
const _support = '/api/v1/app/support';

/// The 503 the server answers every non-exempt mobile request with while
/// the maintenance mode is on (docs/plan/P0-app-policy.md).
JsonReply _maintenance() => JsonReply(
  503,
  errorBody('MAINTENANCE', error: 'Ilovada texnik ishlar olib borilmoqda. Birozdan so‘ng qayta urinib ko‘ring.'),
  headers: {'retry-after': '300'},
);

JsonReply _on({
  String? message = 'Server yangilanmoqda. Tez orada qaytamiz.',
  String? endsAt = '2026-12-06T09:30:00Z',
}) => JsonReply(200, {
  'minimumVersion': null,
  'maintenance': {'active': true, 'message': message, 'startsAt': null, 'endsAt': endsAt},
});

final _off = JsonReply(200, {
  'minimumVersion': null,
  'maintenance': {'active': false, 'message': null, 'startsAt': null, 'endsAt': null},
});

/// The mode over, on a server whose colour profile is on.
final _offColorProfileOn = JsonReply(200, {
  'minimumVersion': null,
  'maintenance': {'active': false, 'message': null, 'startsAt': null, 'endsAt': null},
  'features': {'stylist': true, 'colorProfile': true},
});

/// What Home reads for the signed-in user and reads again when the mode ends.
const _reloaded = [P.wardrobe, P.weather, P.profile, P.colorProfile];

final _contacts = JsonReply(200, {'email': 'support@lookly.uz', 'telegram': 'lookly_uz', 'faqUrl': null});

/// Signed in as u1; Home's first wardrobe request meets the maintenance
/// mode, later ones are answered; GET /app/version answers [versions] in
/// turn (the last one repeats).
Future<(SessionHarness, ProviderContainer)> pumpDuringMaintenance(
  WidgetTester tester, {
  List<FakeReply>? versions,
  FakeReply? support,
}) => pumpHome(
  tester,
  wardrobe: [_maintenance(), JsonReply(200, homeItems(3))],
  before: (h) {
    h.backend.script(_version, versions ?? [_on()]);
    h.backend.script(_support, [support ?? _contacts]);
  },
);

/// The real app, signed out (the sign-in screen).
Future<(SessionHarness, ProviderContainer)> pumpSignedOut(WidgetTester tester, SessionHarness h) async {
  final c = ProviderContainer(overrides: appOverrides(h));
  addTearDown(c.dispose);
  unawaited(h.session.restore());
  await tester.pumpWidget(UncontrolledProviderScope(container: c, child: const AtlasApp()));
  await settle(tester);
  return (h, c);
}

Future<void> tapCheck(WidgetTester tester) async {
  final button = find.byKey(const Key('maintenance.check'));
  await tester.ensureVisible(button);
  await tester.pump();
  await tester.tap(button);
  await settle(tester);
}

/// The maintenance mode in the app: the screen on MAINTENANCE, with the
/// owner's message, the expected end in Tashkent time and the contacts; it
/// leaves when the mode ends, and the session survives.
void main() {
  testWidgets('a MAINTENANCE answer opens the maintenance screen: message, end in Tashkent time, contacts', (
    tester,
  ) async {
    final (h, c) = await pumpDuringMaintenance(tester);
    expect(path(c), AtlasRoutes.maintenance);
    expect(find.text('Texnik tanaffus'), findsOneWidget);
    expect(find.text('Server yangilanmoqda. Tez orada qaytamiz.'), findsOneWidget);
    expect(find.text('Taxminiy tugash vaqti: 6-dekabr, 14:30 (Toshkent vaqti)'), findsOneWidget);
    expect(find.text('Telegram orqali yozish'), findsOneWidget);
    expect(find.text('Email orqali yozish'), findsOneWidget);
    expect(find.text('Qayta tekshirish'), findsOneWidget);
    expect(h.backend.calls(_version), 1);
    // The session is untouched: still signed in, tokens kept.
    expect(h.session.state, isA<Authenticated>());
    expect(h.kv.stored, isNotNull);
  });

  testWidgets('no message and no end from the owner: the standard text, no end line', (tester) async {
    await pumpDuringMaintenance(tester, versions: [_on(message: null, endsAt: null)]);
    expect(find.text('Ilovada texnik ishlar olib borilmoqda. Birozdan so‘ng qayta urinib ko‘ring.'), findsOneWidget);
    expect(find.byKey(const Key('maintenance.end')), findsNothing);
  });

  testWidgets('no contacts set: no contact line', (tester) async {
    await pumpDuringMaintenance(tester, support: JsonReply(200, {'email': null, 'telegram': null, 'faqUrl': null}));
    expect(find.text('Savollaringiz bo‘lsa, biz bilan bog‘laning:'), findsNothing);
  });

  testWidgets('"Qayta tekshirish" while it lasts: says so and stays; once over: back to Home, still signed in', (
    tester,
  ) async {
    final (h, c) = await pumpDuringMaintenance(tester, versions: [_on(), _on(), _off]);
    await tapCheck(tester);
    expect(path(c), AtlasRoutes.maintenance);
    expect(find.text('Texnik ishlar hali davom etmoqda. Ilova ular tugashi bilan o‘zi ochiladi.'), findsOneWidget);
    await tapCheck(tester);
    expect(path(c), AtlasRoutes.home);
    expect(find.text('Texnik tanaffus'), findsNothing);
    expect(h.session.state, isA<Authenticated>());
    expect(h.kv.stored, isNotNull);
    expect(h.backend.calls(P.wardrobe), 2, reason: 'Home loads again');
  });

  testWidgets('a mode that starts after Home loaded: everything is read again after it, today\'s outfit is kept', (
    tester,
  ) async {
    final (h, c) = await pumpHome(
      tester,
      city: 'tashkent',
      before: (h) => h.backend.script(_support, [_contacts]),
      overrides: [featureSwitchesProvider.overrideWith(ColorProfileOnSwitches.new)],
    );
    expect(path(c), AtlasRoutes.home);
    // The profile and the colour profile, as when their screens were opened.
    c.read(profileProvider);
    c.read(colorProfileProvider);
    await settle(tester);
    final before = {for (final p in _reloaded) p: h.backend.calls(p)};
    expect(before.values, everyElement(1), reason: '$before');
    expect(h.backend.calls(homeGenerate), 1);
    h.backend.script(_version, [_on(), _offColorProfileOn]);
    h.maintenanceRefusals.report(); // e.g. a later request met the mode
    await settle(tester);
    expect(path(c), AtlasRoutes.maintenance);
    await tapCheck(tester);
    expect(path(c), AtlasRoutes.home);
    // Their screens open again (they are read when nothing shows them).
    c.read(profileProvider);
    c.read(colorProfileProvider);
    await settle(tester);
    // The wardrobe, the weather, the profile and the colour profile again...
    for (final p in _reloaded) {
      expect(h.backend.calls(p), 2, reason: '$p is read again');
    }
    // ...but no second request for an outfit the user already has.
    expect(h.backend.calls(homeGenerate), 1);
  });

  testWidgets('today\'s outfit met the mode: asked for once more after it ends', (tester) async {
    final (h, c) = await pumpHome(
      tester,
      before: (h) {
        h.backend.script(homeGenerate, [_maintenance(), JsonReply(200, generateJson())]);
        h.backend.script(_version, [_on(), _off]);
        h.backend.script(_support, [_contacts]);
      },
    );
    expect(path(c), AtlasRoutes.maintenance);
    expect(h.backend.calls(homeGenerate), 1);
    await tapCheck(tester);
    expect(path(c), AtlasRoutes.home);
    expect(h.backend.calls(homeGenerate), 2);
    expect(
      (jsonDecode(h.backend.to(homeGenerate).last.bodyText) as Map)['automatic'],
      isTrue,
      reason: 'still Home\'s own request: no AI choice, nothing of the day\'s limit',
    );
    await settle(tester);
    expect(h.backend.calls(homeGenerate), 2, reason: 'once, not again and again');
  });

  testWidgets('checked by itself every minute while it shows: the app goes on when the mode ends', (tester) async {
    final (h, c) = await pumpDuringMaintenance(tester, versions: [_on(), _off]);
    expect(path(c), AtlasRoutes.maintenance);
    expect(h.backend.calls(_version), 1);
    await tester.pump(const Duration(seconds: 50));
    await settle(tester);
    expect(h.backend.calls(_version), 1, reason: 'not before a minute');
    expect(path(c), AtlasRoutes.maintenance);
    await tester.pump(const Duration(seconds: 15));
    await settle(tester);
    expect(h.backend.calls(_version), 2);
    expect(path(c), AtlasRoutes.home);
    // Home does not check any more.
    await tester.pump(const Duration(minutes: 3));
    await settle(tester);
    expect(h.backend.calls(_version), 2);
  });

  testWidgets('the check fails (offline, a server error): the screen stays and says so', (tester) async {
    final (_, c) = await pumpDuringMaintenance(tester, versions: [_on(), JsonReply(500, errorBody('INTERNAL'))]);
    await tapCheck(tester);
    expect(path(c), AtlasRoutes.maintenance);
    expect(find.text('Tekshirib bo‘lmadi. Internet aloqasini tekshirib, qayta urinib ko‘ring.'), findsOneWidget);
    // What was known stays on screen.
    expect(find.text('Server yangilanmoqda. Tez orada qaytamiz.'), findsOneWidget);
  });

  testWidgets('an app the server no longer serves: the update screen wins over maintenance', (tester) async {
    final (h, c) = await pumpDuringMaintenance(tester);
    expect(path(c), AtlasRoutes.maintenance);
    h.updateRefusals.report();
    await settle(tester);
    expect(path(c), AtlasRoutes.update);
  });

  testWidgets('signed out: a sign-in during maintenance opens the screen too', (tester) async {
    final h = SessionHarness();
    h.backend.script(_version, [_on()]);
    h.backend.script(_support, [_contacts]);
    h.backend.script(P.login, [_maintenance()]);
    final (_, c) = await pumpSignedOut(tester, h);
    expect(path(c), AtlasRoutes.login);
    await tester.enterText(find.byKey(const Key('login.email')), 'ali@test.local');
    await tester.enterText(find.byKey(const Key('login.password')), 'right-pw-1');
    final submit = find.byKey(const Key('login.submit'));
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await settle(tester);
    expect(path(c), AtlasRoutes.maintenance);
    expect(h.session.state, isA<Unauthenticated>());
  });

  testWidgets('a small phone at the largest text size: everything fits and the button can be pressed', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final (h, c) = await pumpDuringMaintenance(tester, versions: [_on(), _off]);
    expect(path(c), AtlasRoutes.maintenance);
    expect(tester.takeException(), isNull); // no overflow
    await tapCheck(tester);
    expect(path(c), AtlasRoutes.home);
    expect(h.backend.calls(_version), 2);
  });
}
