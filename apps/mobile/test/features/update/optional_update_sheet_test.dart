import 'dart:async';

import 'package:atlas_mobile/app/app.dart';
import 'package:atlas_mobile/app/router.dart';
import 'package:atlas_mobile/core/links/link_launcher.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/features/update/data/update_later_store.dart';
import 'package:atlas_mobile/features/update/providers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show Offset, Size;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';

const _appVersion = '/api/v1/app/version';
const _playLink = 'https://play.google.com/store/apps/details?id=uz.lookly.app';
const _serverPlay = 'https://play.google.com/store/apps/details?id=uz.lookly.app&hl=uz';
const _appStore = 'https://apps.apple.com/app/lookly/id6700000000';
final _now = DateTime.utc(2026, 12, 6, 9);

const _title = Key('update.offer.title');

/// The real app on a fake backend, signed in as u1 unless [signedIn] is
/// false, with the start check (GET /api/v1/app/version) answered [version];
/// store links open through the returned list ([launches]: the store
/// opened); the clock reads [_now].
Future<(SessionHarness, ProviderContainer, List<Uri>)> pumpApp(
  WidgetTester tester, {
  required Map<String, Object?> version,
  bool launches = true,
  bool signedIn = true,
  String? putOff,
  void Function(SessionHarness h)? before,
}) async {
  final h = SessionHarness(stored: signedIn ? pair(1) : null);
  if (putOff != null) h.kv.values[UpdateLaterStore.storageKey] = putOff;
  h.backend.script(_appVersion, [JsonReply(200, version)]);
  before?.call(h);
  final launched = <Uri>[];
  final container = ProviderContainer(
    overrides: [
      ...appOverrides(h, realUpdateCheck: true),
      updateClockProvider.overrideWithValue(() => _now),
      linkLauncherProvider.overrideWithValue((uri) async {
        launched.add(uri);
        return launches;
      }),
    ],
  );
  addTearDown(container.dispose);
  unawaited(h.session.restore());
  await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const AtlasApp()));
  await settle(tester);
  return (h, container, launched);
}

String path(ProviderContainer c) => c.read(routerProvider).routerDelegate.currentConfiguration.uri.path;

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 25; i++) {
    await tester.pump(const Duration(milliseconds: 20));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2)));
  }
}

Future<void> tapKey(WidgetTester tester, String key) async {
  final button = find.byKey(Key(key));
  await tester.ensureVisible(button);
  await tester.pump();
  await tester.tap(button);
  await settle(tester);
}

/// The optional update (docs/plan/P0-app-policy.md, decision 4): a released
/// version newer than this app is offered in a sheet over the main tabs;
/// "Keyinroq" hides that version for 3 days; the app is never blocked.
void main() {
  testWidgets('a newer released version: a sheet over Home offers it with its notes', (tester) async {
    final (_, c, _) = await pumpApp(
      tester,
      version: {'minimumVersion': null, 'latestVersion': '1.2.0', 'releaseNotes': 'Yangi obraz tavsiyalari.'},
    );
    expect(path(c), AtlasRoutes.home);
    expect(find.byKey(_title), findsOneWidget);
    expect(find.text('Yangi versiya tayyor'), findsOneWidget);
    expect(find.text('Versiya 0.1.0 → 1.2.0'), findsOneWidget);
    expect(find.text('Yangi obraz tavsiyalari.'), findsOneWidget);
    expect(find.text('Yangilash'), findsOneWidget);
    expect(find.text('Keyinroq'), findsOneWidget);
  });

  testWidgets('no notes from the server: a short default text', (tester) async {
    await pumpApp(tester, version: {'minimumVersion': null, 'latestVersion': '1.2.0'});
    expect(find.text('Lookly’ning yangi versiyasi chiqdi. Yangilash bir daqiqa vaqt oladi.'), findsOneWidget);
  });

  testWidgets('"Keyinroq" closes the sheet, stays on Home and remembers the version and the time', (tester) async {
    final (h, c, launched) = await pumpApp(tester, version: {'minimumVersion': null, 'latestVersion': '1.2.0'});
    await tapKey(tester, 'update.offer.later');
    expect(find.byKey(_title), findsNothing);
    expect(path(c), AtlasRoutes.home);
    expect(launched, isEmpty);
    expect(h.kv.values[UpdateLaterStore.storageKey], '1.2.0|2026-12-06T09:00:00.000Z');
  });

  testWidgets('closing the sheet by tapping outside it counts as "Keyinroq"', (tester) async {
    final (h, _, _) = await pumpApp(tester, version: {'minimumVersion': null, 'latestVersion': '1.2.0'});
    await tester.tapAt(const Offset(20, 20));
    await settle(tester);
    expect(find.byKey(_title), findsNothing);
    expect(h.kv.values[UpdateLaterStore.storageKey], '1.2.0|2026-12-06T09:00:00.000Z');
  });

  testWidgets('put off a day ago: not offered', (tester) async {
    await pumpApp(
      tester,
      version: {'minimumVersion': null, 'latestVersion': '1.2.0'},
      putOff: '1.2.0|2026-12-05T09:00:00.000Z',
    );
    expect(find.byKey(_title), findsNothing);
  });

  testWidgets('put off 3 days ago: offered again', (tester) async {
    await pumpApp(
      tester,
      version: {'minimumVersion': null, 'latestVersion': '1.2.0'},
      putOff: '1.2.0|2026-12-03T09:00:00.000Z',
    );
    expect(find.byKey(_title), findsOneWidget);
  });

  testWidgets('an older version was put off: the new one is offered', (tester) async {
    await pumpApp(
      tester,
      version: {'minimumVersion': null, 'latestVersion': '1.2.0'},
      putOff: '1.1.5|2026-12-06T08:00:00.000Z',
    );
    expect(find.byKey(_title), findsOneWidget);
  });

  testWidgets('"Yangilash" opens the server\'s store link and closes the sheet; nothing is stored', (tester) async {
    final (h, c, launched) = await pumpApp(
      tester,
      version: {'minimumVersion': null, 'latestVersion': '1.2.0', 'storeUrl': _serverPlay},
    );
    await tapKey(tester, 'update.offer.update');
    expect(launched, [Uri.parse(_serverPlay)]);
    expect(find.byKey(_title), findsNothing);
    expect(path(c), AtlasRoutes.home);
    expect(h.kv.values.containsKey(UpdateLaterStore.storageKey), isFalse);
  });

  testWidgets('without a server link Android opens the built-in Google Play link', (tester) async {
    final (_, _, launched) = await pumpApp(tester, version: {'minimumVersion': null, 'latestVersion': '1.2.0'});
    await tapKey(tester, 'update.offer.update');
    expect(launched, [Uri.parse(_playLink)]);
  });

  testWidgets('the store does not open: the sheet stays and says what to do', (tester) async {
    final (h, _, launched) = await pumpApp(
      tester,
      version: {'minimumVersion': null, 'latestVersion': '1.2.0'},
      launches: false,
    );
    await tapKey(tester, 'update.offer.update');
    expect(launched, hasLength(1));
    expect(find.byKey(_title), findsOneWidget);
    expect(find.text('Google Play ochilmadi. Uni o‘zingiz oching va Lookly’ni yangilang.'), findsOneWidget);
    expect(h.kv.values.containsKey(UpdateLaterStore.storageKey), isFalse);
    // "Keyinroq" still closes it.
    await tapKey(tester, 'update.offer.later');
    expect(find.byKey(_title), findsNothing);
  });

  testWidgets('an iPhone without a store link from the server: nothing to send the user to, so nothing is offered', (
    tester,
  ) async {
    await pumpApp(tester, version: {'minimumVersion': null, 'latestVersion': '1.2.0'});
    expect(find.byKey(_title), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('an iPhone with the App Store link from the server: offered; "Yangilash" opens the App Store', (
    tester,
  ) async {
    final (_, _, launched) = await pumpApp(
      tester,
      version: {'minimumVersion': null, 'latestVersion': '1.2.0', 'storeUrl': _appStore},
    );
    expect(find.byKey(_title), findsOneWidget);
    await tapKey(tester, 'update.offer.update');
    expect(launched, [Uri.parse(_appStore)]);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('nothing newer than this app: no sheet', (tester) async {
    await pumpApp(tester, version: {'minimumVersion': null, 'latestVersion': '0.1.0'});
    expect(find.byKey(_title), findsNothing);
  });

  testWidgets('below the minimum: the update screen, not the optional sheet', (tester) async {
    final (_, c, _) = await pumpApp(tester, version: {'minimumVersion': '1.2.0', 'latestVersion': '1.3.0'});
    expect(path(c), AtlasRoutes.update);
    expect(find.byKey(_title), findsNothing);
  });

  testWidgets('signed out: the sign-in screen is not covered by the offer', (tester) async {
    final (_, c, _) = await pumpApp(
      tester,
      version: {'minimumVersion': null, 'latestVersion': '1.2.0'},
      signedIn: false,
    );
    expect(path(c), isNot(AtlasRoutes.home));
    expect(find.byKey(_title), findsNothing);
  });

  testWidgets(
    'the maintenance mode starts while the sheet shows: the sheet goes, nothing is stored; offered again after',
    (tester) async {
      Map<String, Object?> version({required bool maintenance}) => {
        'minimumVersion': null,
        'latestVersion': '1.2.0',
        'maintenance': {'active': maintenance, 'message': null, 'startsAt': null, 'endsAt': null},
      };
      final (h, c, launched) = await pumpApp(tester, version: version(maintenance: true));
      expect(find.byKey(_title), findsOneWidget);
      h.maintenanceRefusals.report();
      await settle(tester);
      expect(path(c), AtlasRoutes.maintenance);
      expect(find.byKey(_title), findsNothing, reason: 'nothing covers the maintenance screen');
      expect(find.text('Texnik tanaffus'), findsOneWidget);
      expect(
        h.kv.values.containsKey(UpdateLaterStore.storageKey),
        isFalse,
        reason: 'the user did not choose "Keyinroq"',
      );
      expect(launched, isEmpty);
      h.backend.script(_appVersion, [JsonReply(200, version(maintenance: false))]);
      await tapKey(tester, 'maintenance.check');
      expect(path(c), AtlasRoutes.home);
      expect(find.byKey(_title), findsOneWidget);
    },
  );

  testWidgets('the app opens during the maintenance mode: only the maintenance screen, the sheet after it ends', (
    tester,
  ) async {
    Map<String, Object?> version({required bool maintenance}) => {
      'minimumVersion': null,
      'latestVersion': '1.2.0',
      'maintenance': {'active': maintenance, 'message': null, 'startsAt': null, 'endsAt': null},
    };
    final (h, c, _) = await pumpApp(
      tester,
      version: version(maintenance: true),
      before: (h) => h.backend.script(P.wardrobe, [
        JsonReply(503, errorBody('MAINTENANCE'), headers: {'retry-after': '300'}),
        JsonReply(200, {'items': <Object?>[], 'nextCursor': null}),
      ]),
    );
    expect(path(c), AtlasRoutes.maintenance);
    expect(find.byKey(_title), findsNothing, reason: 'nothing covers the maintenance screen');
    expect(h.kv.values.containsKey(UpdateLaterStore.storageKey), isFalse);
    h.backend.script(_appVersion, [JsonReply(200, version(maintenance: false))]);
    await tapKey(tester, 'maintenance.check');
    expect(path(c), AtlasRoutes.home);
    expect(find.byKey(_title), findsOneWidget);
  });

  testWidgets('the server stops serving this app while the sheet shows: the update screen, without the sheet', (
    tester,
  ) async {
    final (h, c, _) = await pumpApp(tester, version: {'minimumVersion': null, 'latestVersion': '1.2.0'});
    expect(find.byKey(_title), findsOneWidget);
    h.updateRefusals.report();
    await settle(tester);
    expect(path(c), AtlasRoutes.update);
    expect(find.byKey(_title), findsNothing);
    expect(h.kv.values.containsKey(UpdateLaterStore.storageKey), isFalse);
  });

  testWidgets('a small phone at the largest text size: the sheet fits and both buttons can be pressed', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final (h, _, launched) = await pumpApp(
      tester,
      version: {
        'minimumVersion': null,
        'latestVersion': '1.2.0',
        'releaseNotes': 'Yangi obraz tavsiyalari, tezroq garderob va stilist bilan qulayroq suhbat.',
      },
      launches: false,
    );
    expect(tester.takeException(), isNull); // no overflow
    await tapKey(tester, 'update.offer.update');
    expect(launched, hasLength(1));
    expect(tester.takeException(), isNull);
    await tapKey(tester, 'update.offer.later');
    expect(find.byKey(_title), findsNothing);
    expect(h.kv.values[UpdateLaterStore.storageKey], startsWith('1.2.0|'));
  });
}
