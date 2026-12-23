import 'dart:async';

import 'package:atlas_mobile/app/app.dart';
import 'package:atlas_mobile/app/router.dart';
import 'package:atlas_mobile/app/shell.dart';
import 'package:atlas_mobile/core/config/environment_config.dart';
import 'package:atlas_mobile/core/l10n/l10n.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/network/api_client.dart';
import 'package:atlas_mobile/core/network/connectivity.dart';
import 'package:atlas_mobile/core/network/providers.dart';
import 'package:atlas_mobile/core/session/providers.dart';
import 'package:atlas_mobile/core/session/session_interceptor.dart';
import 'package:atlas_mobile/core/weather/providers.dart';
import 'package:atlas_mobile/core/widgets/lookly_tab_bar.dart';
import 'package:atlas_mobile/core/widgets/lucide_icon.dart';
import 'package:flutter/semantics.dart' show SemanticsAction;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_http.dart';
import '../support/fake_location.dart';
import '../support/fake_session.dart';

Future<GoRouter> pumpApp(WidgetTester tester, {FakeDeviceNetwork? network}) async {
  final storage = MemorySecureStore()..put(livePair(1));
  markOnboarded(storage);
  final container = ProviderContainer(
    overrides: [
      environmentConfigProvider.overrideWithValue(
        AtlasEnvironmentConfig.fromValues(environment: 'development', apiBaseUrl: 'http://localhost:3000'),
      ),
      deviceNetworkProvider.overrideWithValue(network ?? FakeDeviceNetwork()),
      // Signed in: a valid session in (fake) secure storage.
      secureKeyValueStoreProvider.overrideWithValue(storage),
      deviceLocatorProvider.overrideWithValue(FakeLocator()),
      // The production HTTP stack, answered by a fake backend.
      dioProvider.overrideWith(
        (ref) => buildAtlasDio(
          config: ref.watch(environmentConfigProvider),
          tokens: ref.watch(accessTokenSourceProvider),
          reachability: ref.watch(apiReachabilityProvider),
          acceptLanguage: () => 'uz',
          adapter: FakeBackend()
            ..script(P.wardrobe, [
              JsonReply(200, {'items': <Object>[], 'nextCursor': null}),
            ])
            ..script(P.conversations, [
              JsonReply(200, {'conversations': <Object>[]}),
            ])
            ..script(P.profile, [JsonReply(200, defaultProfileJson())])
            ..script(P.colorProfile, [
              JsonReply(200, {'status': 'not_analyzed', 'colorProfile': null, 'message': 'm'}),
            ]),
          session: (dio) => AtlasSessionInterceptor(ref.watch(sessionControllerProvider), dio),
        ),
      ),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const AtlasApp()));
  await tester.pumpAndSettle();
  return container.read(routerProvider);
}

class FakeDeviceNetwork implements DeviceNetwork {
  FakeDeviceNetwork({this.online = true});
  bool online;
  final controller = StreamController<bool>.broadcast();
  @override
  Future<bool> hasNetwork() async => online;
  @override
  Stream<bool> get changes => controller.stream;
  void set(bool value) {
    online = value;
    controller.add(value);
  }
}

String location(GoRouter router) => router.routerDelegate.currentConfiguration.uri.toString();

void main() {
  testWidgets('starts on Home with five tabs in the agreed order', (tester) async {
    final router = await pumpApp(tester);
    expect(location(router), AtlasRoutes.home);
    final bar = tester.widget<LooklyTabBar>(find.byType(LooklyTabBar));
    expect(bar.items.length, 5);
    expect(atlasTabs(AppStrings.current).map((t) => t.label), [
      'Bosh sahifa',
      'Garderob',
      'Obrazlar',
      'Stilist',
      'Profil',
    ]);
    // The Lucide icons the owner chose (2026-12-02); Lucide has no hanger.
    expect(atlasTabs(AppStrings.current).map((t) => t.icon), [
      LucideGlyph.house,
      LucideGlyph.shirt,
      LucideGlyph.layers,
      LucideGlyph.sparkles,
      LucideGlyph.userRound,
    ]);
    expect(bar.selectedIndex, 0);
    expect(find.byKey(const Key('home.greeting')), findsOneWidget);
  });

  testWidgets('each tab opens its screen and route', (tester) async {
    final router = await pumpApp(tester);
    const expected = {
      'Garderob': (AtlasRoutes.wardrobe, 'Garderob bo‘sh'),
      'Obrazlar': (AtlasRoutes.outfits, 'Saqlangan'),
      'Stilist': (AtlasRoutes.stylist, 'Stilistingiz bilan gaplashing'),
      'Profil': (AtlasRoutes.profile, 'Garderob statistikasi'),
      'Bosh sahifa': (AtlasRoutes.home, 'Bugun nima kiyamiz?'),
    };
    for (final MapEntry(key: tab, value: (route, text)) in expected.entries) {
      await tester.tap(find.descendant(of: find.byType(LooklyTabBar), matching: find.text(tab)));
      await tester.pumpAndSettle();
      expect(location(router), route, reason: tab);
      expect(find.text(text), findsOneWidget, reason: tab);
    }
  });

  testWidgets('for screen readers each tab is a button with its name, selected state and a tap that opens it', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final router = await pumpApp(tester);
    final garderob = find.descendant(of: find.byType(LooklyTabBar), matching: find.text('Garderob'));
    expect(
      tester.getSemantics(garderob),
      isSemantics(label: 'Garderob', isButton: true, isSelected: false, hasTapAction: true),
    );
    // The screen reader's own tap (not a touch) opens the tab.
    tester.semantics.performAction(find.semantics.byLabel('Garderob'), SemanticsAction.tap);
    await tester.pumpAndSettle();
    expect(location(router), AtlasRoutes.wardrobe);
    expect(tester.getSemantics(garderob), isSemantics(label: 'Garderob', isSelected: true));
    semantics.dispose();
  });

  testWidgets('tabs keep their state (indexed stack): visited tabs stay mounted', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.descendant(of: find.byType(LooklyTabBar), matching: find.text('Garderob')));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(LooklyTabBar), matching: find.text('Bosh sahifa')));
    await tester.pumpAndSettle();
    // The wardrobe screen is still in the tree (offstage), not rebuilt from scratch.
    expect(find.text('Garderob bo‘sh', skipOffstage: false), findsOneWidget);
  });

  testWidgets('no overflow on a small phone with large text', (tester) async {
    tester.view.physicalSize = const Size(320 * 3, 568 * 3);
    tester.view.devicePixelRatio = 3;
    tester.platformDispatcher.textScaleFactorTestValue = 2.0; // capped to 1.6 by the app
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpApp(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('offline banner appears when the device loses network and disappears when it returns', (tester) async {
    final network = FakeDeviceNetwork();
    await pumpApp(tester, network: network);
    expect(find.text('Internet aloqasi yo‘q'), findsNothing);
    network.set(false);
    await tester.pumpAndSettle();
    expect(find.text('Internet aloqasi yo‘q'), findsOneWidget);
    network.set(true);
    await tester.pumpAndSettle();
    expect(find.text('Internet aloqasi yo‘q'), findsNothing);
  });
}
