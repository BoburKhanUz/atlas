import 'dart:async';

import 'package:atlas_mobile/app/app.dart';
import 'package:atlas_mobile/app/home/providers.dart';
import 'package:atlas_mobile/app/router.dart';
import 'package:atlas_mobile/core/weather/data/device_locator.dart';
import 'package:flutter/widgets.dart' show Scrollable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../core/network/fixtures.dart';
import '../../features/outfits/outfit_fixtures.dart';
import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import '../../support/jpeg_fixtures.dart';

const homeGenerate = '/api/v1/outfits/generate';
const homeWeather = '/api/v1/weather/current';

Map<String, Object?> homeItems(int n) => {
  'items': [for (var i = 1; i <= n; i++) wardrobeItemJson()..['id'] = 'item-$i'],
  'nextCursor': null,
};

/// The real app on a fake backend, signed in as u1 with [items] clothes.
Future<(SessionHarness, ProviderContainer)> pumpHome(
  WidgetTester tester, {
  int items = 3,
  String? city,
  bool deviceLocation = false,
  FakeReply? generate,
  List<FakeReply>? wardrobe,
  void Function(SessionHarness h)? before,
  DateTime Function()? clock,
  List<Override> overrides = const [],
  bool reminderCard = false,
  bool colorProfile = false,
}) async {
  final h = SessionHarness(stored: pair(1));
  if (deviceLocation) h.locator.current = LocationAccess.granted;
  h.backend.script(P.wardrobe, wardrobe ?? [JsonReply(200, homeItems(items))]);
  h.backend.script(homeGenerate, [generate ?? JsonReply(200, generateJson())]);
  h.backend.script(homeWeather, [JsonReply(200, weatherJson(temperature: 8))]);
  for (final id in ['a', 'top1', 'bottom1', 'shoes1']) {
    h.backend.script('/api/v1/media/users/u1/${id}_thumb.webp', [BytesReply(200, fixtureBytes('plain_landscape.jpg'))]);
  }
  if (city != null) h.kv.values['atlas.weather.city.u1'] = city;
  before?.call(h);
  final c = ProviderContainer(
    overrides: [
      ...appOverrides(h, reminderCard: reminderCard, colorProfile: colorProfile),
      if (clock != null) homeClockProvider.overrideWithValue(clock),
      ...overrides,
    ],
  );
  addTearDown(c.dispose);
  unawaited(h.session.restore());
  await tester.pumpWidget(UncontrolledProviderScope(container: c, child: const AtlasApp()));
  await settle(tester);
  return (h, c);
}

String path(ProviderContainer c) => c.read(routerProvider).routerDelegate.currentConfiguration.uri.path;

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 25; i++) {
    await tester.pump(const Duration(milliseconds: 40));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2)));
  }
}

/// Scrolls Home until [f] is built and visible.
Future<void> reveal(WidgetTester tester, Finder f) async {
  await tester.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).first);
  await tester.pump();
}

Future<void> tap(WidgetTester tester, Finder f) async {
  await reveal(tester, f);
  await tester.tap(f);
  await settle(tester);
  await tester.pump(const Duration(seconds: 1)); // a pushed page's transition
  await settle(tester);
}
