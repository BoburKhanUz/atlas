import 'dart:async';

import 'package:atlas_mobile/app/app.dart';
import 'package:atlas_mobile/app/router.dart';
import 'package:atlas_mobile/features/intro/intro_gate.dart';
import 'package:flutter/widgets.dart' show Key, Offset, Size, SizedBox;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_session.dart';

/// The real app on a fake backend; [showIntro] leaves the intro unseen.
Future<(SessionHarness, ProviderContainer)> pumpApp(
  WidgetTester tester, {
  SessionHarness? harness,
  bool signedIn = false,
}) async {
  final h = harness ?? SessionHarness(stored: signedIn ? pair(1) : null);
  final container = ProviderContainer(overrides: appOverrides(h, showIntro: true));
  addTearDown(container.dispose);
  unawaited(h.session.restore());
  await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const AtlasApp()));
  await settle(tester);
  return (h, container);
}

String path(ProviderContainer c) => c.read(routerProvider).routerDelegate.currentConfiguration.uri.path;

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 25; i++) {
    await tester.pump(const Duration(milliseconds: 40));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2)));
  }
}

Future<void> tap(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(Key(key)));
  await settle(tester);
}

void main() {
  testWidgets('first launch: three slides, "Keyingisi" twice, "Boshlash" leads to sign-in; never shown again', (
    tester,
  ) async {
    final (h, c) = await pumpApp(tester);
    expect(path(c), AtlasRoutes.intro);
    expect(find.text('Kiyimlaringizni suratga oling'), findsOneWidget);
    expect(find.text('Lookly ularni o‘zi taniydi va garderobingizga qo‘shadi.'), findsOneWidget);
    expect(find.text('Keyingisi'), findsOneWidget);
    expect(find.byKey(const Key('intro.skip')), findsOneWidget);

    await tap(tester, 'intro.next');
    expect(find.text('Har kuni tayyor obraz'), findsOneWidget);
    expect(find.text('Ob-havo va vaziyatga qarab garderobingizdan obraz tanlaymiz.'), findsOneWidget);
    expect(find.text('+18°'), findsOneWidget); // drawn by the app over the picture

    await tap(tester, 'intro.next');
    expect(find.text('Stilistdan so‘rang'), findsOneWidget);
    expect(find.text('Shaxsiy AI stilist savollaringizga garderobingiz asosida javob beradi.'), findsOneWidget);
    expect(find.text('To‘yga nima kiyay?'), findsOneWidget);
    expect(find.text('Boshlash'), findsOneWidget);
    expect(find.byKey(const Key('intro.skip')), findsNothing, reason: 'the last slide has no skip');

    await tap(tester, 'intro.next');
    expect(path(c), AtlasRoutes.login);
    expect(h.kv.values[IntroGate.storageKey], 'seen');

    // The next launch on this phone goes straight to sign-in.
    await tester.pumpWidget(const SizedBox());
    final h2 = SessionHarness();
    h2.kv.values.addAll(h.kv.values);
    final (_, c2) = await pumpApp(tester, harness: h2);
    expect(path(c2), AtlasRoutes.login);
  });

  testWidgets('"O‘tkazib yuborish" leads to sign-in and counts as seen', (tester) async {
    final (h, c) = await pumpApp(tester);
    expect(path(c), AtlasRoutes.intro);
    await tap(tester, 'intro.skip');
    expect(path(c), AtlasRoutes.login);
    expect(h.kv.values[IntroGate.storageKey], 'seen');
  });

  testWidgets('swiping moves between the slides', (tester) async {
    final (_, _) = await pumpApp(tester);
    await tester.fling(find.text('Kiyimlaringizni suratga oling'), const Offset(-400, 0), 1000);
    await settle(tester);
    expect(find.text('Har kuni tayyor obraz'), findsOneWidget);
  });

  testWidgets('a signed-in user (an installed app updated to this version) never sees the slides', (tester) async {
    final (h, c) = await pumpApp(tester, signedIn: true);
    expect(path(c), AtlasRoutes.home);
    expect(h.kv.values[IntroGate.storageKey], 'seen', reason: 'not new: no slides after a later sign-out either');
  });

  testWidgets('a small phone at the largest text size: every slide fits and its button can be pressed', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final (_, c) = await pumpApp(tester);
    for (var i = 0; i < 3; i++) {
      expect(tester.takeException(), isNull, reason: 'slide ${i + 1}');
      await tap(tester, 'intro.next');
    }
    expect(path(c), AtlasRoutes.login);
  });
}
