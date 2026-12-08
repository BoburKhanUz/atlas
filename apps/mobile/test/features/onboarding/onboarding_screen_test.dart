import 'dart:async';
import 'dart:convert';

import 'package:atlas_mobile/app/app.dart';
import 'package:atlas_mobile/app/router.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/profile/options.dart';
import 'package:atlas_mobile/core/widgets/lookly_choice_pill.dart';
import 'package:atlas_mobile/core/widgets/lookly_pill_button.dart';
import 'package:atlas_mobile/core/widgets/lookly_tab_bar.dart';
import 'package:atlas_mobile/core/widgets/round_icon_button.dart';
import 'package:atlas_mobile/features/onboarding/data/onboarding_marker_store.dart';
import 'package:atlas_mobile/features/onboarding/presentation/onboarding_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import 'onboarding_flow_test.dart' show patchOkJson, profileJson, profilePath;

/// The real app, signed in as u1 without onboarding done.
Future<(GoRouter, SessionHarness)> pumpOnboarding(WidgetTester tester, {FakeReply? patchReply}) async {
  final h = SessionHarness(stored: pair(1));
  h.backend.handlers[profilePath] = (r) =>
      r.method == 'GET' ? JsonReply(200, profileJson()) : (patchReply ?? JsonReply(200, patchOkJson()));
  final container = ProviderContainer(overrides: appOverrides(h, onboarded: false));
  addTearDown(container.dispose);
  unawaited(h.session.restore());
  await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const AtlasApp()));
  await tester.pumpAndSettle();
  return (container.read(routerProvider), h);
}

String location(GoRouter r) => r.routerDelegate.currentConfiguration.uri.toString();

List<Map<String, Object?>> patches(SessionHarness h) => h.backend
    .to(profilePath)
    .where((r) => r.method == 'PATCH')
    .map((r) => jsonDecode(r.bodyText) as Map<String, Object?>)
    .toList();

Future<void> tapKey(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a new user lands on onboarding; full flow sends one PATCH and opens Home', (tester) async {
    final (router, h) = await pumpOnboarding(tester);
    expect(location(router), AtlasRoutes.onboarding);
    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(find.byType(LooklyTabBar), findsNothing);

    await tapKey(tester, 'onboarding.next'); // welcome → style
    await tapKey(tester, 'style.like.5'); // minimal
    await tapKey(tester, 'style.dislike.2'); // formal
    await tapKey(tester, 'onboarding.next'); // → profile
    await tapKey(tester, 'profile.gender.0'); // female
    await tapKey(tester, 'profile.fit.1'); // regular
    await tapKey(tester, 'onboarding.next'); // → colours
    await tapKey(tester, 'color.like.4'); // navy
    await tapKey(tester, 'color.dislike.22'); // mustard
    await tapKey(tester, 'onboarding.next'); // → finish
    expect(patches(h), isEmpty, reason: 'nothing is sent before Finish');
    await tapKey(tester, 'onboarding.finish');

    expect(patches(h), [
      {
        'preferences': {
          'preferredStyles': ['minimal'],
          'dislikedStyles': ['formal'],
          'favoriteColors': ['navy'],
          'dislikedColors': ['mustard'],
        },
        'profile': {'gender': 'female', 'preferredFit': 'regular'},
      },
    ]);
    expect(location(router), AtlasRoutes.home);
    expect(find.byType(LooklyTabBar), findsOneWidget);
    expect(h.kv.values[OnboardingMarkerStore.keyFor('u1')], 'completed');
  });

  testWidgets('colours: 20 can be chosen, the 21st chip is disabled, PATCH carries exactly 20', (tester) async {
    final (_, h) = await pumpOnboarding(tester);
    await tapKey(tester, 'onboarding.next'); // → style
    await tapKey(tester, 'onboarding.next'); // → profile
    await tapKey(tester, 'onboarding.next'); // → colours
    LooklyChoicePill chip(int i) => tester.widget<LooklyChoicePill>(find.byKey(Key('color.like.$i')));

    for (var i = 0; i < 20; i++) {
      await tapKey(tester, 'color.like.$i');
    }
    for (var i = 0; i < 20; i++) {
      expect(chip(i).selected, isTrue, reason: '$i');
      expect(chip(i).onTap, isNotNull, reason: 'selected chips stay removable');
    }
    for (var i = 20; i < ColorOption.values.length; i++) {
      expect(chip(i).onTap, isNull, reason: 'chip $i must be disabled at the limit');
    }
    await tester.ensureVisible(find.byKey(const Key('color.like.21')));
    await tester.tap(find.byKey(const Key('color.like.21')), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(chip(21).selected, isFalse);
    // The dislike list is independent and not full.
    expect(tester.widget<LooklyChoicePill>(find.byKey(const Key('color.dislike.21'))).onTap, isNotNull);

    // Removing one re-enables the rest.
    await tapKey(tester, 'color.like.0');
    expect(chip(21).onTap, isNotNull);
    await tapKey(tester, 'color.like.0');

    await tapKey(tester, 'onboarding.next'); // → finish
    await tapKey(tester, 'onboarding.finish');
    final sent = (patches(h).single['preferences']! as Map)['favoriteColors']! as List;
    expect(sent, [for (final c in ColorOption.values.take(20)) c.wire]);
  });

  testWidgets('Skip all leaves at once, sends nothing', (tester) async {
    final (router, h) = await pumpOnboarding(tester);
    await tapKey(tester, 'onboarding.next');
    await tapKey(tester, 'style.like.0');
    await tapKey(tester, 'onboarding.skipAll');
    expect(location(router), AtlasRoutes.home);
    expect(patches(h), isEmpty);
    expect(h.kv.values[OnboardingMarkerStore.keyFor('u1')], 'skipped');
  });

  testWidgets('Skip step moves on without that step\'s answers', (tester) async {
    final (_, h) = await pumpOnboarding(tester);
    await tapKey(tester, 'onboarding.next');
    await tapKey(tester, 'style.like.0'); // casual
    await tapKey(tester, 'onboarding.skipStep'); // style skipped → profile
    await tapKey(tester, 'onboarding.skipStep'); // → colours
    await tapKey(tester, 'color.like.0'); // white
    await tapKey(tester, 'onboarding.next');
    await tapKey(tester, 'onboarding.finish');
    expect(patches(h), [
      {
        'preferences': {
          'favoriteColors': ['white'],
        },
      },
    ]);
  });

  testWidgets('save failure: message, answers kept, retry succeeds', (tester) async {
    var calls = 0;
    final (router, h) = await pumpOnboarding(tester);
    h.backend.handlers[profilePath] = (r) {
      if (r.method == 'GET') return JsonReply(200, profileJson());
      calls++;
      return calls == 1 ? JsonReply(500, errorBody('INTERNAL')) : JsonReply(200, patchOkJson());
    };
    await tapKey(tester, 'onboarding.next');
    await tapKey(tester, 'style.like.7'); // classic
    for (var i = 0; i < 3; i++) {
      await tapKey(tester, 'onboarding.next');
    }
    await tapKey(tester, 'onboarding.finish');
    expect(find.byKey(const Key('onboarding.error')), findsOneWidget);
    expect(find.text('Qayta urinish'), findsOneWidget);
    expect(location(router), AtlasRoutes.onboarding);

    await tapKey(tester, 'onboarding.finish');
    expect(location(router), AtlasRoutes.home);
    expect(patches(h).map(jsonEncode).toSet(), hasLength(1), reason: 'the retry sends the same answers');
    expect(patches(h), hasLength(2));
  });

  testWidgets('"Add your first item" finishes and opens Wardrobe', (tester) async {
    final (router, _) = await pumpOnboarding(tester);
    for (var i = 0; i < 4; i++) {
      await tapKey(tester, 'onboarding.next');
    }
    await tapKey(tester, 'onboarding.finishToWardrobe');
    expect(location(router), AtlasRoutes.wardrobe);
  });

  testWidgets('system back goes to the previous step (answers kept)', (tester) async {
    await pumpOnboarding(tester);
    await tapKey(tester, 'onboarding.next');
    await tapKey(tester, 'style.like.1');
    await tapKey(tester, 'onboarding.next'); // profile
    expect(find.text('Siz uchun'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Uslubingiz'), findsOneWidget);
    final chip = tester.widget<LooklyChoicePill>(find.byKey(const Key('style.like.1')));
    expect(chip.selected, isTrue);
  });

  testWidgets('the round back button goes to the previous step (answers kept); none on the welcome', (tester) async {
    await pumpOnboarding(tester);
    expect(find.byKey(const Key('onboarding.back')), findsNothing);
    await tapKey(tester, 'onboarding.next');
    await tapKey(tester, 'style.like.2');
    await tapKey(tester, 'onboarding.next'); // profile
    await tapKey(tester, 'onboarding.back');
    expect(find.text('Uslubingiz'), findsOneWidget);
    expect(tester.widget<LooklyChoicePill>(find.byKey(const Key('style.like.2'))).selected, isTrue);
    await tapKey(tester, 'onboarding.back');
    expect(find.text('Shaxsiy stilistingizga xush kelibsiz'), findsOneWidget);
    expect(find.byKey(const Key('onboarding.back')), findsNothing);
  });

  testWidgets('"O‘tkazib yuborish" is off on the last step', (tester) async {
    final (router, h) = await pumpOnboarding(tester);
    for (var i = 0; i < 4; i++) {
      await tapKey(tester, 'onboarding.next');
    }
    expect(tester.widget<TextButton>(find.byKey(const Key('onboarding.skipAll'))).onPressed, isNull);
    await tester.tap(find.byKey(const Key('onboarding.skipAll')), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(location(router), AtlasRoutes.onboarding);
    expect(h.kv.values[OnboardingMarkerStore.keyFor('u1')], isNull);
  });

  testWidgets('while saving: back, skip and "Birinchi kiyimni qo‘shish" wait; then Home opens', (tester) async {
    final (router, h) = await pumpOnboarding(tester);
    await tapKey(tester, 'onboarding.next');
    await tapKey(tester, 'style.like.0');
    for (var i = 0; i < 3; i++) {
      await tapKey(tester, 'onboarding.next');
    }
    final gate = Gate();
    h.backend.gates[profilePath] = gate;
    await tester.tap(find.byKey(const Key('onboarding.finish')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    // Shown disabled, so nobody waits on a tap that does nothing.
    expect(tester.widget<RoundIconButton>(find.byKey(const Key('onboarding.back'))).onPressed, isNull);
    expect(tester.widget<TextButton>(find.byKey(const Key('onboarding.skipAll'))).onPressed, isNull);
    expect(tester.widget<LooklyPillButton>(find.byKey(const Key('onboarding.finishToWardrobe'))).onPressed, isNull);
    expect(tester.widget<LooklyPillButton>(find.byKey(const Key('onboarding.finish'))).loading, isTrue);
    for (final key in ['onboarding.back', 'onboarding.skipAll', 'onboarding.finishToWardrobe']) {
      await tester.tap(find.byKey(Key(key)), warnIfMissed: false);
      await tester.pump();
    }
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.text('Hammasi tayyor'), findsOneWidget, reason: 'still on the last step');
    expect(location(router), AtlasRoutes.onboarding);
    expect(patches(h), hasLength(1), reason: 'one save, nothing else started');
    gate.open();
    await tester.pumpAndSettle();
    expect(location(router), AtlasRoutes.home);
    expect(h.kv.values[OnboardingMarkerStore.keyFor('u1')], 'completed');
  });

  for (final (name, size, scale) in [
    ('small phone', const Size(320, 568), 1.0),
    ('2× text', const Size(375, 667), 2.0),
  ]) {
    testWidgets('every step lays out without overflow ($name)', (tester) async {
      tester.view.physicalSize = size * 3;
      tester.view.devicePixelRatio = 3;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpOnboarding(tester);
      for (var i = 0; i < 4; i++) {
        expect(tester.takeException(), isNull);
        await tapKey(tester, 'onboarding.next');
      }
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('onboarding.finish')), findsOneWidget);
    });
  }

  testWidgets('chips meet the 48 px touch target', (tester) async {
    await pumpOnboarding(tester);
    await tapKey(tester, 'onboarding.next');
    final size = tester.getSize(find.byKey(const Key('style.like.0')));
    expect(size.height, greaterThanOrEqualTo(48));
  });
}
