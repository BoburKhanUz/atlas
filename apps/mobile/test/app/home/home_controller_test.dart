// Home's decisions: when today's outfit is asked for and when the weather
// is refreshed (HomeController).
import 'dart:async';

import 'package:atlas_mobile/app/home/presentation/home_screen.dart';
import 'package:atlas_mobile/app/home/providers.dart';
import 'package:atlas_mobile/app/router.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/weather/data/city_store.dart';
import 'package:atlas_mobile/core/weather/providers.dart';
import 'package:atlas_mobile/features/wardrobe/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../features/outfits/outfit_fixtures.dart';
import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import 'home_harness.dart' show homeItems, pumpHome, settle;

/// The fake backend with [items] clothes and weather fetched at 10:00 UTC.
SessionHarness _harness({int items = 3, String? city}) {
  final h = SessionHarness(stored: livePair(1));
  h.backend
    ..script(P.wardrobe, [JsonReply(200, homeItems(items))])
    ..script(P.generate, [JsonReply(200, generateJson())])
    ..script(P.weather, [JsonReply(200, weatherJson(fetchedAt: DateTime.utc(2026, 10, 5, 10)))]);
  if (city != null) h.kv.values[CityStore.keyFor('u1')] = city;
  return h;
}

Future<void> _settle() async {
  for (var i = 0; i < 20; i++) {
    await pumpEventQueue();
  }
}

void main() {
  group('today\'s outfit', () {
    Future<ProviderContainer> start(SessionHarness h) async {
      final c = ProviderContainer(overrides: appOverrides(h));
      addTearDown(c.dispose);
      await h.session.restore();
      c.listen(homeControllerProvider, (_, _) {});
      await _settle();
      return c;
    }

    test('with clothes: asked for once, without a location prompt', () async {
      final h = _harness();
      final c = await start(h);
      expect(h.backend.calls(P.generate), 1);
      expect(h.locator.requests, 0);
      // The wardrobe read again with the same clothes: not asked again.
      unawaited(c.read(wardrobeListProvider.notifier).refresh());
      await _settle();
      expect(h.backend.calls(P.wardrobe), 2);
      expect(h.backend.calls(P.generate), 1);
    });

    test('an empty wardrobe: not asked; asked once clothes arrive', () async {
      final h = _harness(items: 0);
      final c = await start(h);
      expect(h.backend.calls(P.generate), 0);
      h.backend.script(P.wardrobe, [JsonReply(200, homeItems(2))]);
      unawaited(c.read(wardrobeListProvider.notifier).refresh());
      await _settle();
      expect(h.backend.calls(P.generate), 1);
    });

    test('the wardrobe already known when Home opens: asked at once', () async {
      final h = _harness();
      final c = ProviderContainer(overrides: appOverrides(h));
      addTearDown(c.dispose);
      await h.session.restore();
      c.listen(wardrobeListProvider, (_, _) {});
      await _settle();
      expect(h.backend.calls(P.generate), 0, reason: 'Home is not open yet');
      c.listen(homeControllerProvider, (_, _) {});
      await _settle();
      expect(h.backend.calls(P.generate), 1);
    });

    test('Home closed: clothes arriving later do not ask', () async {
      final h = _harness(items: 0);
      final c = ProviderContainer(overrides: appOverrides(h));
      addTearDown(c.dispose);
      await h.session.restore();
      c.listen(wardrobeListProvider, (_, _) {}); // another tab keeps the wardrobe
      final home = c.listen(homeControllerProvider, (_, _) {});
      await _settle();
      home.close();
      await _settle();
      expect(c.exists(homeControllerProvider), isFalse);
      h.backend.script(P.wardrobe, [JsonReply(200, homeItems(2))]);
      unawaited(c.read(wardrobeListProvider.notifier).refresh());
      await _settle();
      expect(h.backend.calls(P.generate), 0);
    });
  });

  group('the weather', () {
    late DateTime clock;
    Future<(SessionHarness, ProviderContainer)> start({String? city = 'tashkent'}) async {
      clock = DateTime.utc(2026, 10, 5, 10, 1);
      final h = _harness(items: 0, city: city);
      final c = ProviderContainer(overrides: [...appOverrides(h), weatherClockProvider.overrideWithValue(() => clock)]);
      addTearDown(c.dispose);
      await h.session.restore();
      c.listen(homeControllerProvider, (_, _) {});
      await _settle();
      return (h, c);
    }

    test('Home opened: the stored city\'s weather once; opened again while fresh: nothing', () async {
      final (h, c) = await start();
      expect(h.backend.calls(P.weather), 0, reason: 'nothing until the screen is shown');
      c.read(homeControllerProvider.notifier).opened();
      await _settle();
      expect(h.backend.calls(P.weather), 1);
      clock = DateTime.utc(2026, 10, 5, 10, 29);
      c.read(homeControllerProvider.notifier).opened();
      await _settle();
      expect(h.backend.calls(P.weather), 1);
    });

    test('resumed with fresh weather: nothing; with stale weather: exactly one refresh', () async {
      final (h, c) = await start();
      final home = c.read(homeControllerProvider.notifier);
      home.opened();
      await _settle();
      clock = DateTime.utc(2026, 10, 5, 10, 29); // fetchedAt + 29 min
      home.resumed();
      await _settle();
      expect(h.backend.calls(P.weather), 1);
      clock = DateTime.utc(2026, 10, 5, 10, 31); // > 30 min
      h.backend.script(P.weather, [JsonReply(200, weatherJson(fetchedAt: DateTime.utc(2026, 10, 5, 10, 31)))]);
      home
        ..resumed()
        ..resumed(); // a second resume while the first refresh runs joins it
      await _settle();
      expect(h.backend.calls(P.weather), 2);
    });

    test('resumed without a city or permission: no prompt, no request', () async {
      final (h, c) = await start(city: null);
      c.read(homeControllerProvider.notifier)
        ..opened()
        ..resumed();
      await _settle();
      expect(h.backend.calls(P.weather), 0);
      expect(h.locator.requests, 0);
    });
  });

  testWidgets('Home on another tab (offstage) still asks once clothes arrive, as when it is on screen', (tester) async {
    final (h, c) = await pumpHome(tester, items: 0);
    expect(h.backend.calls(P.generate), 0);
    c.read(routerProvider).go(AtlasRoutes.wardrobe);
    await settle(tester);
    expect(find.byType(HomeScreen, skipOffstage: false), findsOneWidget, reason: 'kept offstage, not closed');
    h.backend.script(P.wardrobe, [JsonReply(200, homeItems(2))]);
    unawaited(c.read(wardrobeListProvider.notifier).refresh());
    await settle(tester);
    expect(h.backend.calls(P.generate), 1);
  });
}
